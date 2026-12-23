# frozen_string_literal: true

require "fileutils"
require "json"
require "open3"
require "securerandom"
require "time"

module Zdots
  # Emits non-PHI, schema-validated `panoramic.event.v1` JSONL evidence for
  # ingest-media lifecycle stages and seams. Delegates to `panoramic emit --stdin`
  # when available on PATH, with a pure Ruby stdlib fallback.
  module PanoramicEvents
    SCHEMA_VERSION = "panoramic.event.v1"
    COHORTS = %w[operational control].freeze
    REQUIRED_FIELDS = %w[schema_version observation_id observed_at journey_id run_id workflow_id flow_id cohort checkpoint_id outcome].freeze
    STAGE_ROLES = { "queued" => "ingress", "published" => "egress" }.freeze
    OUTCOME_ROLES = { "error" => "error", "failed" => "error", "held" => "interrupt", "canceled" => "interrupt", "interrupted" => "interrupt" }.freeze
    OPTIONAL_SECTIONS = {
      boundary: { req: :role, keys: %i[pair_id role uri] },
      interrupt: { req: :kind, keys: %i[kind signal reason] },
      exception: { req: :type, keys: %i[type signature category] }
    }.freeze

    module_function

    def sink_path
      ENV["PANORAMIC_SINK"].to_s.strip.then { |s| s.empty? ? File.join(ENV.fetch("XDG_STATE_HOME", File.expand_path("~/.local/state")), "zdots", "panoramic-events.jsonl") : s }
    end

    def panoramic_bin
      [ENV["PANORAMIC_BIN"].to_s.strip,
       *ENV.fetch("PATH", "").split(File::PATH_SEPARATOR).map { |d| File.join(d, "panoramic") },
       ENV["PANORAMIC_NO_CLI_FALLBACK"] == "1" ? nil : File.expand_path("~/.local/bin/panoramic")]
        .compact.find { |p| !p.empty? && File.executable?(p) }
    end

    def build_event(opts)
      cohort = COHORTS.include?(opts[:cohort].to_s.strip) ? opts[:cohort].to_s.strip : "operational"
      event = {
        "schema_version" => SCHEMA_VERSION, "observation_id" => SecureRandom.uuid,
        "observed_at" => Time.now.utc.iso8601(6), "journey_id" => opts.fetch(:journey_id).to_s,
        "run_id" => opts.fetch(:run_id).to_s, "correlation_id" => compact_str(opts[:correlation_id]),
        "workflow_id" => compact_str(opts[:workflow_id]) || "zdots.ingest_media",
        "flow_id" => compact_str(opts[:flow_id]) || "zdots.ingest_media.v1",
        "cohort" => cohort, "checkpoint_id" => opts.fetch(:checkpoint_id).to_s, "stage" => compact_str(opts[:stage]),
        "component" => compact_str(opts[:component] || "zdots"), "surface" => compact_str(opts[:surface]),
        "attempt" => [opts.fetch(:attempt, 1).to_i, 1].max, "outcome" => opts.fetch(:outcome).to_s,
        "error_code" => compact_str(opts[:error_code]), "service" => { "name" => "zdots", "namespace" => "platform" }
      }
      attach_optional_sections!(event, opts)
      event.compact
    end

    def attach_optional_sections!(event, opts)
      OPTIONAL_SECTIONS.each do |sec, spec|
        val = opts[sec]
        next unless val.is_a?(Hash) && val[spec[:req]]

        event[sec.to_s] = spec[:keys].each_with_object({}) do |k, h|
          v = compact_str(val[k])
          h[k.to_s] = v if v
        end
      end
      d = opts[:duration_ms]&.then { |v| v.to_f.round(3) }
      event["timing"] = { "duration_ms" => d } if d && d >= 0
      tr = { "trace_id" => compact_str(opts[:trace_id]), "span_id" => compact_str(opts[:span_id]) }.compact
      event["otel"] = tr unless tr.empty?
      return unless opts[:attributes].is_a?(Hash)

      cleaned = opts[:attributes].each_with_object({}) { |(k, v), acc| acc[k.to_s] = v unless v.nil? }
      event["extensions"] = cleaned unless cleaned.empty?
    end

    def emit(opts = {})
      event = build_event(opts)
      validate_required!(event)
      out = sink_path.tap { |p| FileUtils.mkdir_p(File.dirname(p)) }
      return true if (bin = panoramic_bin) && emit_via_cli(bin, out, event)

      File.open(out, "a") { |f| f.write(JSON.generate(event) << "\n") }
      true
    rescue StandardError => e
      warn "zdots: panoramic-event emit failed (#{e.class}): #{e.message}"
      false
    end

    def emit_for_stage(media_source_id:, stage:, outcome:, panoramic_context: {}, **meta)
      ctx = panoramic_context || {}
      mid_s = media_source_id.to_s
      jid = compact_str(ctx["panoramic_journey_id"]) || mid_s
      rid = compact_str(ctx["panoramic_run_id"]) || compact_str(meta[:job_id]) || mid_s
      attrs = { "media_source.id" => mid_s, "ingest.stage" => stage.to_s }
      attrs["ingest.profile"] = meta[:profile].to_s unless meta[:profile].to_s.empty?
      attrs.merge!(meta[:extra_attributes]) if meta[:extra_attributes].is_a?(Hash)
      role = OUTCOME_ROLES.fetch(outcome.to_s, STAGE_ROLES.fetch(stage.to_s, "checkpoint"))
      err_cls = compact_str(meta[:error_class])
      exc = err_cls ? { type: err_cls, signature: "IngestMedia##{stage}:#{err_cls}", category: "unexpected_exception" } : nil
      emit(
        checkpoint_id: "ingest.stage.#{stage}", outcome: outcome, journey_id: jid, run_id: rid,
        correlation_id: ctx["panoramic_correlation_id"], workflow_id: ctx["panoramic_workflow_id"],
        flow_id: ctx["panoramic_flow_id"], cohort: ctx["panoramic_run_class"], stage: stage,
        component: "Zdots::Jobs::IngestMedia", surface: "worker", error_code: err_cls,
        boundary: { pair_id: "#{jid}:#{rid}", role: role, uri: "zdots://ingest_media/#{stage}" },
        exception: exc, duration_ms: meta[:duration_ms],
        trace_id: meta[:trace_id] || ctx["trace_id"], span_id: meta[:span_id], attributes: attrs
      )
    end

    def validate_required!(event)
      REQUIRED_FIELDS.each { |k| raise ArgumentError, "missing #{k}" if event[k].to_s.strip.empty? }
      raise ArgumentError, "invalid cohort" unless COHORTS.include?(event["cohort"])
    end

    def emit_via_cli(bin, out, event)
      _, _, st = Open3.capture3(bin, "emit", "--stdin", "--sink", out, stdin_data: JSON.generate(event))
      st.success?
    rescue StandardError
      false
    end

    def compact_str(val)
      (s = val.to_s.strip).empty? ? nil : s
    end
  end
end
