# frozen_string_literal: true

require_relative "../../zdots" # boot Zdots.db (idempotent; lets the self-check run standalone)
require_relative "base"
require_relative "ingest_media"
require_relative "../models/media_source"
require_relative "../models/pipeline_run"
require_relative "../models/job"
require "open3"
require "digest"
require "fileutils"
require "json"

module Zdots
  module Jobs
    # Z-169: transcribe one audio window of a long source. Each window is its own
    # queue job, so the queue's attempts/fail machinery gives checkpoint + resume
    # for free — a killed worker only re-runs the un-done windows. The window that
    # finishes last wins the unique-index race for the whole-stage summary row,
    # stitches the windows (overlap-deduped), and re-enqueues ingest_media to run
    # cleaned/distilled.
    class TranscribeChunk < Base
      Jobs.register "transcribe_chunk", self

      def run
        @mid = payload.fetch("media_source_id")
        i    = payload.fetch("chunk_index")
        n    = payload.fetch("n")
        panoramic_context = payload.slice(
          "panoramic_journey_id", "panoramic_run_id", "panoramic_correlation_id",
          "panoramic_workflow_id", "panoramic_flow_id", "panoramic_run_class"
        ).compact
        @panoramic_run_id = panoramic_context["panoramic_run_id"]
        @src = Models::MediaSource[@mid] or raise "media_source not found: #{@mid}"

        pr = chunk_run(i)
        return true if pr.status == "done" # idempotent re-delivery

        pr.update(status: "running", started_at: Sequel::CURRENT_TIMESTAMP)
        out = transcribe_window(i, payload)
        pr.update(status: "done", artifact_path: out,
                  content_hash: Digest::SHA256.hexdigest(File.read(out)),
                  run_params: Sequel.pg_jsonb(panoramic_context),
                  finished_at: Sequel::CURRENT_TIMESTAMP)

        self.class.reduce_if_complete(@mid, n, payload["profile"], panoramic_context)
        true
      rescue Sequel::NoExistingObject => e
        warn "pipeline_run was deleted, assuming restart/cancel"
        raise e
      rescue StandardError => e
        if defined?(pr)
          begin
            pr&.update(status: "failed", error_message: e.message, finished_at: Sequel::CURRENT_TIMESTAMP)
          rescue StandardError
            nil
          end
        end
        raise e
      end

      # Fan-in: once every window is done, atomically claim the reduce by
      # creating the whole-stage summary row (unique index → exactly one winner),
      # stitch, then re-enqueue ingest_media to finish the pipeline.
      # ponytail: a crash after claiming strands the summary in "running"; rare
      # and stitch is cheap+deterministic — re-run the source if it happens.
      # upgrade: add a stale-"running" reaper if strands stop being rare.
      def self.reduce_if_complete(mid, n, profile, panoramic_context = {})
        panoramic_run_id = panoramic_context["panoramic_run_id"]
        runs = Models::PipelineRun.where(media_source_id: mid, stage: "raw", panoramic_run_id: panoramic_run_id)
        done = runs
               .exclude(chunk_index: nil).where(status: "done").count
        return if done < n

        begin
          summary = Models::PipelineRun.create(
            media_source_id: mid, stage: "raw", chunk_index: nil,
            status: "running", started_at: Sequel::CURRENT_TIMESTAMP,
            panoramic_run_id: panoramic_run_id,
            run_params: Sequel.pg_jsonb(panoramic_context)
          )
        rescue Sequel::UniqueConstraintViolation
          return # another window already claimed the reduce
        end

        raw_path = stitch(mid, panoramic_run_id: panoramic_run_id)
        summary.update(status: "done", artifact_path: raw_path,
                       content_hash: Digest::SHA256.hexdigest(File.read(raw_path)),
                       finished_at: Sequel::CURRENT_TIMESTAMP)

        Models::Job.dataset.insert_conflict(target: :fingerprint, update: { status: "pending", attempts: 0, error_message: nil, updated_at: Sequel::CURRENT_TIMESTAMP }).insert(
          type: "ingest_media",
          payload: Sequel.pg_jsonb({ "media_source_id" => mid, "profile" => profile }.merge(panoramic_context)),
          priority: 10, fingerprint: Digest::MD5.hexdigest("ingest_media-resume-#{mid}")
        )
      end

      # Stitch the window transcripts in order, overlap-deduped, into paragraph-broken
      # text AND a matching shifted .stitched.vtt when chunk JSON cues are present.
      def self.stitch(mid, panoramic_run_id: nil)
        src  = Models::MediaSource[mid]
        rows = Models::PipelineRun.where(media_source_id: mid, stage: "raw", panoramic_run_id: panoramic_run_id)
                                  .exclude(chunk_index: nil).order(:chunk_index).all
        merged = rows.map { |r| File.read(r.artifact_path).strip }
                     .reduce("") { |acc, t| acc.empty? ? t : splice(acc, t) }
        formatted = paragraphize_transcript(merged)
        out = File.join(IngestMedia::RETENTION_ROOT, mid.to_s, "#{src.source_id}.stitched.txt")
        FileUtils.mkdir_p(File.dirname(out))
        File.write(out, formatted)
        write_stitched_vtt(rows, out.sub(/\.txt\z/, ".vtt"))
        out
      end

      def self.paragraphize_transcript(text, target_chars: 900)
        return text if text.include?("\n\n")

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
        chunks.join("\n\n")
      end

      def self.write_stitched_vtt(rows, vtt_path)
        step = IngestMedia::CHUNK_WINDOW_SEC - IngestMedia::CHUNK_OVERLAP_SEC
        overlap = IngestMedia::CHUNK_OVERLAP_SEC
        cues = ["WEBVTT", ""]
        any_cue = false

        rows.each do |r|
          next unless r.artifact_path

          json_path = r.artifact_path.sub(/\.txt\z/, ".json")
          next unless File.file?(json_path)

          data = JSON.parse(File.read(json_path))
          offset = r.chunk_index.to_i * step
          parsed_segs = Array(data["transcription"]).filter_map do |seg|
            ts_from = parse_whisper_ts(seg.dig("timestamps", "from"))
            ts_to = parse_whisper_ts(seg.dig("timestamps", "to"))
            text = seg["text"].to_s.strip
            next unless ts_from && ts_to && !text.empty?

            [ts_from, ts_to, text]
          end
          next if parsed_segs.empty?

          # whisper-cli --offset-t already emits absolute timestamps (>= offset), whereas
          # pre-sliced audio emits chunk-relative timestamps starting near 0.
          already_offset = r.chunk_index.to_i.positive? && parsed_segs.all? { |from, _, _| from >= offset - 1.0 }
          shift = already_offset ? 0.0 : offset

          parsed_segs.each do |ts_from, ts_to, text|
            rel_from = already_offset ? (ts_from - offset) : ts_from
            next if r.chunk_index.to_i.positive? && rel_from < overlap

            any_cue = true
            cues << "#{format_vtt_ts(shift + ts_from)} --> #{format_vtt_ts(shift + ts_to)}"
            cues << text
            cues << ""
          end
        end

        File.write(vtt_path, cues.join("\n")) if any_cue
      rescue StandardError
        nil
      end

      def self.parse_whisper_ts(raw)
        return nil unless raw.is_a?(String) && (m = raw.match(/\A(\d+):(\d+):(\d+)[,.](\d+)\z/))

        (m[1].to_i * 3600) + (m[2].to_i * 60) + m[3].to_i + (m[4].to_i / 1000.0)
      end

      def self.format_vtt_ts(total_sec)
        ms = ((total_sec % 1.0) * 1000).round
        secs = total_sec.to_i
        format("%02d:%02d:%02d.%03d", secs / 3600, (secs % 3600) / 60, secs % 60, ms)
      end

      # Normalize a word for seam comparison: casing and surrounding punctuation
      # diverge between independently-decoded windows, so strip both.
      def self.norm(w)
        w.downcase.gsub(/[^a-z0-9']/, "")
      end

      def self.levenshtein(a, b)
        m = a.length
        n = b.length
        return n if m.zero?
        return m if n.zero?

        prev = (0..n).to_a
        curr = Array.new(n + 1, 0)
        (1..m).each do |i|
          curr[0] = i
          (1..n).each do |j|
            cost = a[i - 1] == b[j - 1] && !a[i - 1].empty? ? 0 : 1
            curr[j] = [curr[j - 1] + 1, prev[j] + 1, prev[j - 1] + cost].min
          end
          prev = curr.dup
        end
        curr[n]
      end

      # Fuzzy word-overlap splice: drop B's leading words that duplicate A's
      # trailing words at the window seam, so it reads once. Windows now decode
      # independently (--max-context 0), so the shared ~15s overlap can diverge on
      # punctuation/casing/filler — compare NORMALIZED tokens and accept the
      # largest overlap using edit distance to tolerate insertions/deletions.
      def self.splice(a, b, max_words: 64)
        aw = a.split
        bw = b.split
        an = aw.map { |w| norm(w) }
        bn = bw.map { |w| norm(w) }
        a_prime = an.last(max_words)
        b_prime = bn.first(max_words)
        m = a_prime.size

        best_match = nil

        m.downto(1) do |k|
          a_sub = a_prime.last(k)
          min_j = [k - (k / 5), 1].max
          max_j = [k + (k / 5), b_prime.length].min

          best_j_for_k = nil
          best_dist_for_k = 9999

          (min_j..max_j).each do |j|
            b_sub = b_prime[0...j]
            dist = levenshtein(a_sub, b_sub)
            if dist < best_dist_for_k
              best_dist_for_k = dist
              best_j_for_k = j
            end
          end

          if best_j_for_k && best_dist_for_k <= (k / 10)
            best_match = best_j_for_k
            break
          end
        end

        warn "splice: no overlap found at a long #{aw.size}+#{bw.size}-word seam" if best_match.nil? && aw.size > max_words && bw.size > max_words
        (aw + bw.drop(best_match || 0)).join(" ")
      end

      private

      def chunk_run(i)
        Models::PipelineRun.first(
          media_source_id: @mid, stage: "raw", chunk_index: i, panoramic_run_id: @panoramic_run_id
        ) || Models::PipelineRun.create(
          media_source_id: @mid, stage: "raw", chunk_index: i,
          panoramic_run_id: @panoramic_run_id, status: "pending"
        )
      end

      def transcribe_window(i, p)
        base   = File.join(IngestMedia::RETENTION_ROOT, @mid.to_s, "chunks", format("chunk_%03d", i))
        recipe = File.join(Zdots::ZDOTDIR, "recipes", "yt-transcribe")
        cmd = [recipe, "--from-wav", p.fetch("wav"),
               "--offset-sec", p.fetch("offset_sec").to_s,
               "--window-sec", p.fetch("window_sec").to_s,
               "--output-base", base, "--profile", p["profile"] || "standard"]
        vocab = IngestMedia.known_vocabulary(@src.tags, @src.primer_text)
        cmd += ["--prompt", vocab] unless vocab.empty?
        puts "  --> chunk #{i}: #{cmd.join(' ')}"
        out, status = Zdots.run_bounded(*cmd, timeout: IngestMedia::RECIPE_TIMEOUT, merge_err: true)
        raise "chunk #{i} failed: #{out}" unless status.success?

        txt = "#{base}.txt"
        raise "chunk #{i} produced no transcript at #{txt}" unless File.file?(txt)

        txt
      end
    end
  end
end

# ponytail: self-check the overlap-dedup seam — the one branch that drops or
# duplicates words if wrong. Run: ruby lib/zdots/jobs/transcribe_chunk.rb
if __FILE__ == $PROGRAM_NAME
  s = Zdots::Jobs::TranscribeChunk
  raise "overlap"     unless s.splice("a b c d", "c d e f") == "a b c d e f"
  raise "no overlap"  unless s.splice("a b c", "d e f")     == "a b c d e f"
  raise "full dup"    unless s.splice("a b c", "a b c")     == "a b c"
  raise "case-insens" unless s.splice("Foo Bar", "bar Baz") == "Foo Bar Baz"
  # punctuation diverges across the seam but the word is the same -> still merges
  raise "punct"       unless s.splice("keep a b c,", "c d e") == "keep a b c, d e"
  # one divergent word inside a long overlap (fife vs five) -> one seam, keep A's
  raise "fuzzy-long"  unless s.splice(
    "intro one two three four five six seven eight nine ten eleven",
    "one two three four fife six seven eight nine ten eleven post"
  ) == "intro one two three four five six seven eight nine ten eleven post"
  # unrelated windows must NOT over-merge (no words dropped)
  raise "no-merge"    unless s.splice("the quick brown fox", "lazy dog runs fast") == "the quick brown fox lazy dog runs fast"

  puts "transcribe_chunk splice: OK"
end
