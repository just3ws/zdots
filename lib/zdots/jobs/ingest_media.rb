# frozen_string_literal: true

require_relative "base"
require_relative "../models/media_source"
require_relative "../models/pipeline_run"
require_relative "../models/job"
require_relative "../ai/phi_scrubber"
require_relative "../bounded_run"
require_relative "../panoramic_events"
require "open3"
require "digest"
require "fileutils"
require "json"

module Zdots
  module Jobs
    # Runs the pipeline stages for an ingested source, recording each in
    # pipeline_runs. raw = whisper transcription (--json-full for the doubt
    # loop); cleaned = apply confirmed known_terms corrections to the raw text.
    # Later slices add distilled/landed/promoted. Stages chain through #stage.
    class IngestMedia < Base
      Jobs.register "ingest_media", self

      RETENTION_ROOT = File.expand_path(
        ENV["ZDOTS_INGEST_SOURCES_DIR"] || "~/.local/state/zdots/ingest-sources"
      )

      # Z-169 chunking knobs (env-overridable). Sources longer than the threshold
      # fan out into overlapping windows transcribed as separate queue jobs.
      CHUNK_THRESHOLD_SEC = (ENV["ZDOTS_CHUNK_THRESHOLD_SEC"] || 1800).to_i
      CHUNK_WINDOW_SEC    = (ENV["ZDOTS_CHUNK_WINDOW_SEC"]    || 600).to_i
      CHUNK_OVERLAP_SEC   = (ENV["ZDOTS_CHUNK_OVERLAP_SEC"]   || 15).to_i

      # Wall-clock ceiling on the media recipes (yt-dlp download + whisper) and
      # diarization. Bounds a wedged download/ffmpeg/torch so the stage fails
      # instead of hanging the worker; run_bounded group-kills, so no yt-dlp or
      # whisper grandchild leaks. Generous + env-overridable — a long source
      # legitimately runs many minutes (first diarize also fetches torch weights).
      RECIPE_TIMEOUT = (ENV["ZDOTS_RECIPE_TIMEOUT"] || 3600).to_i

      TIMELINE_JSON_SCHEMA = {
        type: "object",
        additionalProperties: false,
        required: ["timeline"],
        properties: {
          timeline: {
            type: "array",
            minItems: 1,
            maxItems: 10,
            items: {
              type: "object",
              additionalProperties: false,
              required: %w[start_sec end_sec kind title reason quote],
              properties: {
                start_sec: { type: "integer", minimum: 0 },
                end_sec: { type: "integer", minimum: 1 },
                kind: { type: "string", enum: %w[clip chapter highlight] },
                title: { type: "string", minLength: 1, maxLength: 120 },
                reason: { type: "string", minLength: 1, maxLength: 240 },
                quote: { type: "string", maxLength: 280 }
              }
            }
          }
        }
      }.freeze

      # ── Declared pipeline (Z-188) ────────────────────────────────────────────
      # Single source of truth for the ingest process SHAPE. #run walks this list;
      # docs/generated/ingest-pipeline.mmd is a Mermaid projection of it, kept
      # honest by tests/ingest_pipeline_diagram.bats (drift fails the build). This
      # is "BPMN as description, code as execution": the code is authoritative, the
      # diagram is generated FROM it — never the reverse (no designer, no XML
      # runtime). Add a stage here → the executor (#run_stage) and the diagram both
      # follow; P2/P3 hooks (hint capture, diarization) attach as new stages/events
      # HERE, not as ad-hoc code in #run.
      PIPELINE = [
        { stage: "primed",    desc: "primer_text from title+description (local LLM filter)" },
        { stage: "raw",       desc: "transcribe audio (whisper; chunk fan-out if long)" },
        { stage: "cleaned",   desc: "apply known_terms corrections" },
        { stage: "boundaries", desc: "mark theme-song intro/outro + interview start/end (timestamped ASR)" },
        { stage: "distilled", desc: "LLM knowledge briefing (local, or scoped cloud)" },
        { stage: "timeline",  desc: "extract curated timeline of moments (LLM)" },
        { stage: "diarized",  desc: "acoustic speaker turns (pyannote; opt-in ZDOTS_DIARIZE)" },
        { stage: "embedded",  desc: "slice transcript into knowledge_chunks and embed (pgvector)" },
        { stage: "published", desc: "auto-publish timeline clips to social APIs (FFmpeg)" }
      ].freeze

      def run
        @mid      = payload.fetch("media_source_id")
        @profile  = payload["profile"] || "standard"
        @panoramic_context = payload.slice(
          "panoramic_journey_id", "panoramic_run_id", "panoramic_correlation_id",
          "panoramic_workflow_id", "panoramic_flow_id", "panoramic_run_class",
          "traceparent", "trace_id", "parent_span_id"
        ).compact
        @src      = Models::MediaSource[@mid] or raise "media_source not found: #{@mid}"
        @out_base = File.join(RETENTION_ROOT, @mid.to_s)
        FileUtils.mkdir_p(@out_base)

        @src.update(ingest_status: "running")
        # Thin executor: walk the declared graph. The raw stage may fan out into
        # chunk jobs and defer (:pending) — stop; the fan-in re-enqueues this job
        # to finish the remaining stages.
        PIPELINE.each { |step| return true if run_stage(step[:stage]) == :pending }
        @src.update(ingest_status: "done")
        true
      rescue StandardError => e
        @src&.update(ingest_status: "failed")
        raise e
      end

      # Bind each declared stage to its implementation. A PIPELINE stage with no
      # binding here (or an orphan binding not in PIPELINE) is a bug — the former
      # raises loudly, the latter simply never runs.
      def run_stage(name)
        return nil if @skip_stages&.include?(name)

        case name
        when "primed"    then run_primed
        when "raw"       then @raw_txt = ensure_raw
        when "cleaned"   then stage("cleaned") { clean_transcript(@raw_txt) }
        when "boundaries" then run_boundaries
        when "distilled" then stage("distilled") { distill(@raw_txt) }
        when "timeline"  then stage("timeline")  { extract_timeline(@raw_txt) }
        when "diarized"  then run_diarized
        when "embedded"  then stage("embedded")  { embed_chunks(@raw_txt) }
        when "published" then stage("published") { publish_clips }
        else raise "unknown pipeline stage: #{name.inspect}"
        end
      end

      # Diarized is opt-in (ZDOTS_DIARIZE=1) and best-effort. It depends on an
      # unverified external toolchain (uv-resolved pyannote+torch, gated model), so
      # keeping it off by default AND rescuing here stops a dep/env failure from
      # dead-lettering the whole ingest — raw/cleaned/distilled already produced
      # their value, and this is the LAST stage. Off → returns nil (pipeline
      # continues). Failures remain isolated to this pipeline stage.
      def run_diarized
        return nil unless ENV["ZDOTS_DIARIZE"] == "1"

        stage("diarized") { diarize_audio }
      rescue StandardError => e
        warn "ingest_media: diarize stage failed (#{e.message}); continuing"
        nil
      end

      PRIMER_TASK =
        "From this video title and description, write a 2-4 sentence context primer: " \
        "the topic, speakers, and any proper nouns or technical terms likely to be " \
        "spoken aloud. Ignore sponsorships, links, hashtags, chapter lists, and " \
        "self-promotion. Output only the primer."

      # Primed: build primer_text from the captured title + description, filtered
      # through the local model (distill_call → ai-query, PHI pipeline included).
      # Runs FIRST so whisper vocab priming (raw) and the distill prompts see it.
      # Best-effort and idempotent: an existing primer (operator-set or a prior
      # run) is never overwritten; no description → plain title; a model failure
      # falls back to the title rather than failing the ingest.
      def run_primed
        return nil unless @src.primer_text.to_s.strip.empty?

        title = @src.title.to_s.strip
        desc  = (@src.source_snapshot || {})["description"].to_s.strip
        return nil if title.empty? && desc.empty?

        primer =
          if desc.empty?
            title
          else
            begin
              distill_call(PRIMER_TASK, "Title: #{title}\n\nDescription: #{desc}")
            rescue StandardError => e
              warn "ingest_media: primer filter failed (#{e.message}); using title"
              title
            end
          end
        unless primer.to_s.strip.empty?
          @src.update(primer_text: primer)
        end
        nil
      end

      # Boundaries: mark theme-song intro/outro and the real interview span from
      # the timestamped whisper JSON (the --json-full sibling of the raw txt).
      # Best-effort text analysis — no audio, no external toolchain; skips quietly
      # when the whole-file JSON is absent (chunked long sources) or a jingle
      # config is unavailable. Non-destructive: annotates, never edits the transcript.
      def run_boundaries
        json = @raw_txt&.sub(/\.txt\z/, ".json")
        return nil unless json && File.exist?(json)

        stage("boundaries") { detect_boundaries(json) }
      rescue StandardError => e
        warn "ingest_media: boundaries stage failed (#{e.message}); continuing"
        nil
      end

      def detect_boundaries(json)
        require_relative "../transcript_boundaries"
        segs    = TranscriptBoundaries.segments_from_whisper(json)
        jingles = TranscriptBoundaries.load_jingles
        rec     = TranscriptBoundaries.detect(segs, @src.duration_sec, jingles)
        out     = json.sub(/\.json\z/, ".boundaries.json")
        File.write(out, JSON.pretty_generate(rec))
        { path: out, params: rec }
      end

      # Mermaid projection of PIPELINE — the process description, generated FROM
      # the executable. Regenerate the committed copy with:
      #   zdots-ruby -e 'require "./lib/zdots"; require "./lib/zdots/jobs/ingest_media"; \
      #     print Zdots::Jobs::IngestMedia.to_mermaid' > docs/generated/ingest-pipeline.mmd
      def self.to_mermaid
        lines = ["flowchart TD", "  queued([queued]) --> #{PIPELINE.first[:stage]}"]
        PIPELINE.each_with_index do |s, i|
          lines << %(  #{s[:stage]}["#{s[:stage]} — #{s[:desc]}"])
          nxt = PIPELINE[i + 1]
          lines << "  #{s[:stage]} --> #{nxt[:stage]}" if nxt
        end
        lines << "  #{PIPELINE.last[:stage]} --> done([done])"
        "#{lines.join("\n")}\n"
      end

      # The known-vocabulary priming prompt (the doubt loop's proactive half).
      # Class method so the per-chunk transcriber (Z-169) reuses it. Capped to
      # whisper's prompt budget.
      def self.known_vocabulary(source_tags = nil, primer_text = nil)
        source_tags = Array(source_tags).compact.reject(&:empty?)
        terms = []

        if source_tags.any?
          tagged = Zdots.db[:known_terms]
                        .where(Sequel.pg_array_op(:tags).overlaps(Sequel.pg_array(source_tags, :text)))
                        .order(:canonical)
                        .limit(100)
                        .select_map(:canonical)
          terms += tagged
        end

        if terms.size < 100
          global = Zdots.db[:known_terms]
                        .where(Sequel.lit("COALESCE(array_length(tags, 1), 0) = 0"))
                        .order(:canonical)
          global = global.exclude(canonical: terms) unless terms.empty?
          global = global.limit(100 - terms.size).select_map(:canonical)
          terms += global
        end

        vocab = terms.empty? ? "" : "Vocabulary: #{terms.join(', ')}."
        primer_text.to_s.strip.empty? ? vocab : "#{vocab} Context: #{primer_text.strip}".strip
      end

      private

      # Raw stage, chunk-aware + resumable. A done whole-stage summary row
      # short-circuits (resume). Short sources transcribe inline; long sources
      # (> CHUNK_THRESHOLD_SEC) fan out and return :pending — TranscribeChunk
      # stitches and re-enqueues this job to finish cleaned/distilled.
      def ensure_raw
        pan_id = @panoramic_context&.fetch("panoramic_run_id", nil)
        summary = Models::PipelineRun.first(
          media_source_id: @mid, stage: "raw", chunk_index: nil,
          panoramic_run_id: pan_id
        )
        if summary&.status == "done" && summary.artifact_path && File.file?(summary.artifact_path)
          return summary.artifact_path
        end

        summary&.delete

        dur = @src.duration_sec.to_i
        return plan_chunks(dur) if dur > CHUNK_THRESHOLD_SEC

        stage("raw") { { path: transcribe_raw, params: { "profile" => @profile } } }
      end

      # Plan overlapping windows and enqueue a transcribe_chunk job per window
      # that isn't already done (idempotent → resume re-enqueues only the gaps).
      def plan_chunks(dur)
        wav  = prep_audio
        step = CHUNK_WINDOW_SEC - CHUNK_OVERLAP_SEC
        n    = [((dur - CHUNK_OVERLAP_SEC).to_f / step).ceil, 1].max
        pending = 0
        pan_id = @panoramic_context&.fetch("panoramic_run_id", nil)
        (0...n).each do |i|
          chunk_pr = upsert_run(@mid, "raw", chunk_index: i, panoramic_run_id: pan_id)
          if chunk_pr.status == "done" && chunk_pr.artifact_path && File.file?(chunk_pr.artifact_path)
            next
          end

          chunk_pr.update(status: "pending", error_message: nil) unless chunk_pr.status == "pending"
          enqueue_chunk(i, offset: i * step, n: n, wav: wav)
          pending += 1
        end
        puts "  --> #{n} chunks planned, #{pending} enqueued (window=#{CHUNK_WINDOW_SEC}s overlap=#{CHUNK_OVERLAP_SEC}s)"
        if pending.zero?
          # All chunks already done but no summary — drive the reduce directly
          # (covers a planning retry that lands after the last chunk finished).
          require_relative "transcribe_chunk"
          TranscribeChunk.reduce_if_complete(@mid, n, @profile, @panoramic_context || {})
        end
        :pending
      end

      # Download + convert to a 16k wav once, kept for the chunk jobs. Idempotent:
      # a prior run's wav is reused, so resume never re-downloads.
      def prep_audio
        require_fetchable!
        wav = Dir.glob(File.join(@out_base, "*", "*_16k.wav")).max_by { |f| File.size(f) }
        return wav if wav && File.file?(wav)

        recipe = File.join(Zdots::ZDOTDIR, "recipes", "yt-transcribe")
        out, status = Zdots.run_bounded(recipe, source_input, "--prep-only", "--out-dir", @out_base,
                                        timeout: RECIPE_TIMEOUT, merge_err: true)
        raise "prep-only failed: #{out}" unless status.success?

        (out[/^WAV=(.+)$/, 1] || raise("prep-only did not report WAV path")).strip
      end

      def enqueue_chunk(i, offset:, n:, wav:)
        payload = { "media_source_id" => @mid, "chunk_index" => i, "offset_sec" => offset,
                    "window_sec" => CHUNK_WINDOW_SEC, "n" => n, "wav" => wav, "profile" => @profile }
        payload.merge!(@panoramic_context || {})
        pg_payload = Sequel.pg_jsonb(payload)
        Models::Job.dataset.insert_conflict(
          target: :fingerprint,
          update: { status: "pending", payload: pg_payload, attempts: 0, error_message: nil, updated_at: Sequel::CURRENT_TIMESTAMP }
        ).insert(
          type: "transcribe_chunk", payload: pg_payload, priority: 10,
          fingerprint: Digest::MD5.hexdigest("transcribe_chunk-#{@mid}-#{i}")
        )
      end

      # Generic stage runner: marks pipeline_runs running → done|failed and
      # records the artifact, its content hash, and run params. The block
      # returns { path:, params: }. Content-hashed → re-runs are idempotent.
      def stage(name)
        pr = upsert_run(@mid, name, panoramic_run_id: @panoramic_context&.fetch("panoramic_run_id", nil))
        pr.update(status: "running", started_at: Sequel::CURRENT_TIMESTAMP, error_message: nil)
        started_mono = Process.clock_gettime(Process::CLOCK_MONOTONIC)
        tracer = OpenTelemetry.tracer_provider.tracer("zdots-ingest")
        span_attrs = {
          "ingest.stage" => name,
          "media_source.id" => @mid.to_s,
          "pv.run_id" => @panoramic_context&.fetch("panoramic_run_id", nil)
        }.compact
        tracer.in_span("ingest_media.stage.#{name}", attributes: span_attrs) do |span|
          result = yield
          elapsed_ms = (Process.clock_gettime(Process::CLOCK_MONOTONIC) - started_mono) * 1000.0
          trace_fields = {}
          if span&.context&.valid?
            trace_fields["trace_id"] = span.context.hex_trace_id
            trace_fields["span_id"] = span.context.hex_span_id
          elsif @panoramic_context && @panoramic_context["trace_id"]
            trace_fields["trace_id"] = @panoramic_context["trace_id"]
          end
          pr.update(status: "done", finished_at: Sequel::CURRENT_TIMESTAMP,
                    artifact_path: result[:path],
                    content_hash: result[:path] ? Digest::SHA256.hexdigest(File.read(result[:path])) : nil,
                    run_params: Sequel.pg_jsonb((result[:params] || {}).merge(@panoramic_context || {}).merge(trace_fields)))
          Zdots::PanoramicEvents.emit_for_stage(
            media_source_id: @mid,
            stage: name,
            outcome: "ok",
            panoramic_context: @panoramic_context,
            job_id: respond_to?(:job) ? job&.id : nil,
            duration_ms: elapsed_ms,
            trace_id: trace_fields["trace_id"],
            span_id: trace_fields["span_id"],
            profile: @profile
          )
          result[:path]
        end
      rescue Sequel::NoExistingObject => e
        warn "pipeline_run was deleted, assuming restart/cancel"
        raise e
      rescue StandardError => e
        elapsed_ms = started_mono ? (Process.clock_gettime(Process::CLOCK_MONOTONIC) - started_mono) * 1000.0 : nil
        Zdots::PanoramicEvents.emit_for_stage(
          media_source_id: @mid,
          stage: name,
          outcome: "error",
          panoramic_context: @panoramic_context,
          job_id: respond_to?(:job) ? job&.id : nil,
          duration_ms: elapsed_ms,
          error_class: e.class.name,
          profile: @profile
        )
        if defined?(pr) && pr
          begin
            pr.update(status: "failed", error_message: e.message, finished_at: Sequel::CURRENT_TIMESTAMP)
          rescue StandardError
            nil
          end
        end
        raise e
      end

      def upsert_run(mid, stage, chunk_index: nil, panoramic_run_id: nil)
        Models::PipelineRun.first(
          media_source_id: mid, stage: stage, chunk_index: chunk_index,
          panoramic_run_id: panoramic_run_id
        ) || Models::PipelineRun.create(
          media_source_id: mid, stage: stage, chunk_index: chunk_index,
          panoramic_run_id: panoramic_run_id, status: "pending"
        )
      end

      # Decouple downloader from processor: the recipe (yt-dlp) IS the fetcher and
      # handles any URL source it supports — youtube, vimeo, twitter, … — so the
      # processor doesn't gatekeep by platform. The one real exception is a
      # 'local' source, whose path isn't stored (PHI policy Z-163: source_uri is a
      # local:sha256 pseudo-URI, not re-fetchable); that still needs an
      # ingest-time retention copy — not yet implemented.
      def require_fetchable!
        return unless @src.source_type == "local"

        source_input # raises with a clear message if the retention copy is gone
      end

      # Z-238: what the recipe transcribes — a re-fetchable URL for remote sources,
      # or the on-box, sha-keyed retention copy for a local:sha256 source (PHI policy
      # Z-163: local paths aren't stored, so the file is stashed at ingest time).
      def source_input
        return @src.source_uri unless @src.source_type == "local"

        retained_local or raise(
          "local retention copy missing for #{@src.source_id} — the sha-keyed file under " \
          "#{RETENTION_ROOT}/_local was not found; re-run zdots-ingest-media on the original"
        )
      end

      def retained_local
        Dir.glob(File.join(RETENTION_ROOT, "_local", "#{@src.source_id}.*"))
           .find { |f| File.file?(f) }
      end

      # Re-fetch + whisper into the retention store.
      def transcribe_raw
        require_fetchable!
        recipe = File.join(Zdots::ZDOTDIR, "recipes", "yt-transcribe")
        cmd = [recipe, source_input, "--profile", @profile, "--json-full", "--out-dir", @out_base]
        vocab = self.class.known_vocabulary(@src.tags, @src.primer_text)
        cmd += ["--prompt", vocab] unless vocab.empty?
        puts "  --> #{cmd.join(' ')}"
        # ponytail: bounded capture instead of live streaming — progress prints
        # at the end, not line-by-line. Worth it to get the wall-clock ceiling
        # (a wedged download/whisper can't hang the worker) without a second
        # subprocess path. Restore streaming only if progress visibility matters.
        out, status = Zdots.run_bounded(*cmd, timeout: RECIPE_TIMEOUT, merge_err: true)
        begin
          File.open(File.join(Dir.home, ".local/state/zsh/zdots-worker.log"), "a") { |f| f.puts out }
        rescue StandardError
          nil
        end
        raise "yt-transcribe failed (exit #{status.exitstatus})" unless status.success?

        # raw whisper text — exclude the cleaned sibling we may have written before
        txt = Dir.glob(File.join(@out_base, "*", "*.txt")).reject { |f| f.end_with?(".cleaned.txt") }.max_by { |f| File.size(f) }
        raise "no transcript produced in #{@out_base}" unless txt

        txt
      end

      # Whole-file acoustic diarization over the retained 16k wav → a self-contained
      # diarization.json (pyannote turns; the site's TASK-247 binds M1/S1/S2 →
      # SPEAKER_xx from it). Independent of the text stages — consumes the audio,
      # not the transcript. prep_audio returns the retained wav (long/chunked path)
      # or re-preps it (short path deletes its wav after whisper). num_speakers is a
      # caller-passed hint (site: interviewees + 1) — tenant data, never computed here.
      def diarize_audio
        wav = prep_audio
        out = File.join(File.dirname(wav), "diarization.json")
        diarize = File.join(Zdots::ZDOTDIR, "libexec", "diarize")
        cmd = [diarize, wav, "--sidecar", out]
        hint = payload["num_speakers"]
        cmd += ["--num-speakers", hint.to_s] if hint
        stdout_err, status = Zdots.run_bounded(*cmd, timeout: RECIPE_TIMEOUT, merge_err: true)
        raise "diarize failed: #{stdout_err}" unless status.success?

        { path: out, params: { "engine" => "pyannote-3.1", "num_speakers" => hint } }
      end

      # Cleaned stage: deterministically apply confirmed known_terms corrections
      # (mis-hearing alias → canonical) to the raw transcript. The doubt loop's
      # payoff — your corrections actually fix the text. Records what changed.
      def clean_transcript(raw_path)
        text, corrections = apply_corrections(File.read(raw_path))
        out = raw_path.sub(/\.txt\z/, ".cleaned.txt")
        File.write(out, text)
        { path: out, params: { "corrections" => corrections } }
      end

      # Apply confirmed known_terms aliases (mis-hearing → canonical) to text.
      # Returns [corrected_text, corrections_list]. Shared by cleaned + distilled.
      def apply_corrections(text)
        corrections = []
        # Words we can ignore if they appear between parts of a multi-word alias
        filler_words = %w[uh um ah like you know i mean so well person okay yes no yeah]
        filler_re = "(?:\\W|(?:\\b(?:#{filler_words.join('|')})\\b))+"

        terms = Zdots.db[:known_terms]
        source_tags = Array(@src&.tags).compact.reject(&:empty?)
        terms = if source_tags.any?
                  terms.where(
                    Sequel.|(
                      Sequel.lit("COALESCE(array_length(tags, 1), 0) = 0"),
                      Sequel.pg_array_op(:tags).overlaps(Sequel.pg_array(source_tags, :text))
                    )
                  )
                else
                  terms.where(Sequel.lit("COALESCE(array_length(tags, 1), 0) = 0"))
                end

        terms.select(:canonical, :aliases, :category).each do |t|
          Array(t[:aliases]).each do |al|
            al = al.to_s.strip
            next if al.empty?

            parts = al.split(/\s+/)
            regex = if parts.size > 1
                      # Allow filler words and punctuation between multi-word parts (e.g. "Firstname uh Lastname")
                      # This ensures common words that are only names when paired together don't get individually replaced.
                      pattern = "\\b" + parts.map { |p| Regexp.escape(p) }.join(filler_re) + "\\b"
                      Regexp.new(pattern, Regexp::IGNORECASE)
                    else
                      Regexp.new("\\b#{Regexp.escape(al)}\\b", Regexp::IGNORECASE)
                    end

            n = text.scan(regex).size
            next if n.zero?

            text = text.gsub(regex, t[:canonical])
            corrections << { "from" => al, "to" => t[:canonical], "count" => n }
          end
        end
        [text, corrections]
      end

      # Distilled stage: the LLM step. Feed a [mm:ss]-tagged, corrected transcript
      # to the local model (ai-query, which PHI-scrubs first — Z-163) and persist
      # grounded insights. Output is editable in the UI (the Landed-Thoughts gate).
      def distill(raw_path)
        source = timestamped_transcript(raw_path)
        out = raw_path.sub(/\.txt\z/, ".distilled.md")
        briefing, model = distill_briefing(source)
        validate_distilled_briefing!(briefing, source)
        File.write(out, briefing)
        { path: out, params: { "model" => model, "input_chars" => source.length } }
      end

      def validate_distilled_briefing!(briefing, source)
        text = briefing.to_s.strip
        raise "distill produced empty output" if text.empty?

        max_bytes = [source.bytesize, 16_384].max
        if text.bytesize > max_bytes
          raise "distill output runaway (#{text.bytesize}B > #{max_bytes}B cap)"
        end

        counts = Hash.new(0)
        text.each_line do |line|
          norm = line.sub(/\A[\s\d.*•\-:\[\]]+/, "").strip.downcase
          next if norm.length < 25

          counts[norm] += 1
          raise "distill output repetition loop (#{counts[norm]}x #{norm[0, 60]})" if counts[norm] >= 3
        end
      end

      # Local distill runs one transcript window through bin/ai-query. Tighter
      # than RECIPE_TIMEOUT: a wedged llama/embed server should fail the window
      # fast, not hang the whole map/reduce. Env-overridable.
      DISTILL_LOCAL_TIMEOUT = (ENV["ZDOTS_DISTILL_LOCAL_TIMEOUT"] || 900).to_i

      # Timeline stage: asks the LLM to extract a curated timeline of moments in JSON
      # under strict schema decoding and binary invariant checks before persisting.
      def extract_timeline(raw_path)
        source = timestamped_transcript(raw_path)
        out = raw_path.sub(/\.txt\z/, ".timeline.json")
        result, model = timeline_llm(source)
        validated = validate_timeline!(result)

        File.write(out, "#{JSON.pretty_generate(validated)}\n")
        { path: out, params: { "model" => model, "input_chars" => source.length, "clips" => validated.fetch("timeline").size } }
      end

      def validate_timeline!(raw_text)
        cleaned = raw_text.to_s.force_encoding(Encoding::UTF_8).gsub(/\A```(?:json)?\s*|\s*```\z/, "").strip
        raise "timeline output is empty" if cleaned.empty?

        parsed = JSON.parse(cleaned)
        entries = parsed.is_a?(Hash) ? parsed["timeline"] : nil
        raise "timeline output missing non-empty timeline array" unless entries.is_a?(Array) && !entries.empty?

        max_sec = @src&.duration_sec.to_i
        seen_spans = {}
        seen_moments = {}

        entries.each_with_index do |entry, idx|
          raise "timeline entry #{idx} must be an object" unless entry.is_a?(Hash)

          start_sec = entry["start_sec"]
          end_sec = entry["end_sec"]
          unless start_sec.is_a?(Numeric) && end_sec.is_a?(Numeric) && start_sec >= 0 && end_sec > start_sec
            raise "timeline entry #{idx} has invalid bounds (#{start_sec.inspect}..#{end_sec.inspect})"
          end
          if max_sec.positive? && end_sec > max_sec + 5
            raise "timeline entry #{idx} exceeds duration (#{end_sec}s > #{max_sec}s)"
          end

          title = entry["title"].to_s.strip
          raise "timeline entry #{idx} missing title" if title.empty?

          span_key = [start_sec.to_i, end_sec.to_i]
          raise "timeline output contains duplicate span #{span_key.inspect}" if seen_spans[span_key]

          seen_spans[span_key] = true

          moment_sig = "#{title} #{entry['quote']}".downcase.gsub(/\s+/, " ").strip
          next if moment_sig.length < 12

          raise "timeline output contains duplicate moment (#{title})" if seen_moments[moment_sig]

          seen_moments[moment_sig] = true
        end

        parsed
      rescue JSON::ParserError => e
        raise "timeline output invalid JSON: #{e.message}"
      end

      # Embedded stage: slice the cleaned transcript into paragraphs and queue for
      # vectorization. Idempotent: clears existing chunks before re-inserting.
      def embed_chunks(raw_path)
        cleaned = raw_path.sub(/\.txt\z/, ".cleaned.txt")
        text = File.read(File.exist?(cleaned) ? cleaned : raw_path)
        paragraphs = text.split(/\n\n+/).map(&:strip).reject(&:empty?)
        if paragraphs.size <= 1 && text.bytesize > 4000
          paragraphs = chunk_prose_paragraphs(text, target_chars: 1400)
        end

        # Idempotency: remove stale chunks so reprocess doesn't duplicate
        deleted = Zdots.db[:knowledge_chunks].where(media_source_id: @mid).delete
        warn "embed_chunks: cleared #{deleted} existing chunks for source #{@mid}" if deleted.positive?

        paragraphs.each do |para|
          row = Zdots.db[:knowledge_chunks].returning(:id).insert(
            media_source_id: @mid,
            content: para
          ).first
          id = row[:id]

          Zdots::Models::Job.dataset.insert_conflict(target: :fingerprint, update: {
                                                       status: "pending", attempts: 0, error_message: nil,
                                                       updated_at: Sequel::CURRENT_TIMESTAMP
                                                     }).insert(
                                                       type: "embed",
                                                       payload: Sequel.pg_jsonb({ "table" => "knowledge_chunks", "id" => id, "text" => para }),
                                                       priority: 10,
                                                       fingerprint: Digest::MD5.hexdigest("embed-knowledge_chunk-#{id}")
                                                     )
        end
        { path: cleaned, params: { "chunks" => paragraphs.size } }
      end

      def timeline_llm(source)
        extra_env = {
          "AIQ_JSON_SCHEMA" => JSON.generate(TIMELINE_JSON_SCHEMA),
          "AIQ_MAX_TOKENS" => ENV.fetch("ZDOTS_TIMELINE_MAX_TOKENS", "2048")
        }
        [ai_distill(source, TIMELINE_TASK, TIMELINE_MAP_TASK, TIMELINE_REDUCE_TASK, extra_env: extra_env), "local"]
      end

      TIMELINE_TASK =
        "Extract a curated timeline of up to 8 key moments from this transcript. " \
        "Keep title, reason, and quote concise. Output MUST be strict JSON in this exact format: " \
        '{ "timeline": [ { "start_sec": 12, "end_sec": 45, "kind": "clip", "title": "...", "reason": "...", "quote": "..." } ] }'

      TIMELINE_MAP_TASK =
        "Extract a curated timeline of up to 5 key moments from this transcript SEGMENT. " \
        "Keep title, reason, and quote concise. Output MUST be strict JSON in this exact format: " \
        '{ "timeline": [ { "start_sec": 12, "end_sec": 45, "kind": "clip", "title": "...", "reason": "...", "quote": "..." } ] }'

      TIMELINE_REDUCE_TASK =
        "Below are timeline JSON snippets extracted from consecutive segments of ONE transcript. " \
        "Merge them into a single curated timeline JSON of up to 8 moments in chronological order. " \
        "Keep title, reason, and quote concise. Output MUST be strict JSON in this exact format: " \
        '{ "timeline": [ { "start_sec": 12, "end_sec": 45, "kind": "clip", "title": "...", "reason": "...", "quote": "..." } ] }'

      def distill_briefing(source)
        [ai_distill(source), "local"]
      end

      DISTILL_TASK =
        "Distill this transcript into a knowledge briefing. Each line is prefixed " \
        "with its [mm:ss] timestamp. Output markdown: a one-line summary, then 5-12 " \
        "key insights as bullets. Begin every bullet with the [mm:ss] of the moment " \
        "it draws from. Be faithful — invent nothing not in the transcript."

      DISTILL_MAP_TASK =
        "Distill this transcript SEGMENT into 3-8 key insight bullets. Lines may be " \
        "prefixed with an [mm:ss] timestamp; when present, begin the bullet with it. " \
        "Be faithful — invent nothing not in the segment."

      DISTILL_REDUCE_TASK =
        "Below are insight bullets distilled from consecutive segments of ONE " \
        "transcript. Merge them into a single knowledge briefing: a one-line summary, " \
        "then 5-12 deduplicated key insights as bullets in chronological order, each " \
        "beginning with its [mm:ss] when available. Invent nothing beyond the bullets."

      # ai-query enforces a hard input ceiling (AIQ_MAX_BYTES, ~32KB) sized to the
      # local model's context; a long transcript (a 3.5h video ≈ 220KB) blows past
      # it → exit 3. So distill map-reduces: distill each sub-ceiling window, then
      # synthesize the partials into one briefing (folding in rounds if the joined
      # partials themselves overflow — terminates because each round shrinks).
      DISTILL_CEILING = (ENV["AIQ_MAX_BYTES"] || "32768").to_i
      DISTILL_WINDOW  = (DISTILL_CEILING * 0.85).to_i # headroom for normalization

      def ai_distill(transcript, task_str = DISTILL_TASK, map_task_str = DISTILL_MAP_TASK, reduce_task_str = DISTILL_REDUCE_TASK, extra_env: {})
        windows = split_for_distill(transcript)
        task = task_str.dup
        task += "\n\nAdditional Context for this video: #{@src.primer_text}" if @src && @src.primer_text.to_s.strip != ""
        return distill_call(task, transcript, extra_env: extra_env) if windows.size <= 1

        map_task = map_task_str.dup
        map_task += "\n\nAdditional Context for this video: #{@src.primer_text}" if @src && @src.primer_text.to_s.strip != ""
        partials = windows.map { |w| distill_call(map_task, w, extra_env: extra_env) }
        reduce_task = reduce_task_str.dup
        reduce_task += "\n\nAdditional Context for this video: #{@src.primer_text}" if @src && @src.primer_text.to_s.strip != ""
        reduce_partials(partials.join("\n\n"), reduce_task, extra_env: extra_env)
      end

      def reduce_partials(text, reduce_task_str = DISTILL_REDUCE_TASK, extra_env: {})
        windows = split_for_distill(text)
        return distill_call(reduce_task_str, text, extra_env: extra_env) if windows.size <= 1

        folded = windows.map { |w| distill_call(reduce_task_str, w, extra_env: extra_env) }
        reduce_partials(folded.join("\n\n"), reduce_task_str, extra_env: extra_env)
      end

      # Split into <DISTILL_WINDOW-byte windows on whole units — lines when the text
      # has them, else whitespace-delimited words (a stitched transcript is often one
      # giant line). Unit-wise concat keeps UTF-8 intact (no mid-char byteslicing).
      def split_for_distill(text)
        return [text] if text.bytesize <= DISTILL_WINDOW

        units = text.include?("\n") ? text.each_line.to_a : text.scan(/\S+\s*/)
        windows = []
        cur = +""
        units.each do |u|
          if !cur.empty? && cur.bytesize + u.bytesize > DISTILL_WINDOW
            windows << cur
            cur = +""
          end
          cur << u
        end
        windows << cur unless cur.empty?
        windows
      end

      def chunk_prose_paragraphs(text, target_chars: 1400)
        chunks = []
        cur = +""
        text.split(/(?<=[.!?])\s+/).each do |sentence|
          s = sentence.strip
          next if s.empty?

          if !cur.empty? && cur.length + s.length + 1 > target_chars
            chunks << cur.strip
            cur = s.dup
          else
            cur = cur.empty? ? s.dup : "#{cur} #{s}"
          end
        end
        chunks << cur.strip unless cur.empty?
        chunks
      end

      def distill_call(task, input, extra_env: {})
        ai_query = File.join(Zdots::ZDOTDIR, "bin", "ai-query")
        env = { "AIQ_MAX_TOKENS" => ENV.fetch("ZDOTS_DISTILL_MAX_TOKENS", "1024") }.merge(extra_env)
        out, status = Zdots.run_bounded(env, ai_query, "--timeout", DISTILL_LOCAL_TIMEOUT.to_s, task, stdin_data: input, timeout: DISTILL_LOCAL_TIMEOUT)
        raise "ai-query failed (exit #{status.exitstatus})" unless status.success?

        # Open3 tags subprocess output with the process default_external, which is
        # US-ASCII under launchd (no LANG); the model emits UTF-8 (em-dashes, smart
        # quotes) → strip/scan blow up. The bytes are UTF-8, so retag them.
        out.force_encoding(Encoding::UTF_8).strip
      end

      # Build a [mm:ss]-tagged transcript from the whisper .vtt sibling, with
      # known_terms corrections applied. Grounds the LLM's insights to moments.
      # ponytail: whole transcript in one prompt; chunk long videos in Z-169.
      def timestamped_transcript(raw_path)
        vtt = raw_path.sub(/\.txt\z/, ".vtt")
        return apply_corrections(File.read(raw_path)).first unless File.file?(vtt)

        lines = []
        ts = nil
        File.foreach(vtt) do |ln|
          ln = ln.chomp
          if (m = ln.match(/\A(\d\d):(\d\d):(\d\d)\.\d+\s*-->/))
            ts = format("%02d:%02d", (m[1].to_i * 60) + m[2].to_i, m[3].to_i)
          elsif ts && !ln.strip.empty?
            lines << "[#{ts}] #{ln.strip}"
            ts = nil # one tag per cue, on its first text line
          end
        end
        apply_corrections(lines.join("\n")).first
      end

      def publish_clips
        publisher_cmd = File.join(Zdots::ZDOTDIR, "libexec", "zdots-publish")
        out, status = Zdots.run_bounded(publisher_cmd, @mid, timeout: RECIPE_TIMEOUT)
        warn out unless out.strip.empty?
        raise "zdots-publish failed (exit #{status.exitstatus})" unless status.success?

        { path: nil, params: { "published" => true } }
      rescue StandardError => e
        File.write("/tmp/publish_crash.log", "#{e.class}: #{e.message}\n" + e.backtrace.join("\n"))
        raise e
      end
    end
  end
end
