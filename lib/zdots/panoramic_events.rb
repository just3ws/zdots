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
    DEFAULT_WORKFLOW_ID = "zdots.ingest_media"
    DEFAULT_FLOW_ID = "zdots.ingest_media.v1"
    REQUIRED_FIELDS = %w[
      schema_version observation_id observed_at journey_id run_id
      workflow_id flow_id cohort checkpoint_id outcome
    ].freeze

    module_function

    def sink_path
      ENV["PANORAMIC_SINK"].to_s.strip.then { |s| s.empty? ? File.join(ENV.fetch("XDG_STATE_HOME", File.expand_path("~/.local/state")), "zdots", "panoramic-events.jsonl") : s }
    end

    def panoramic_bin
      env_bin = ENV["PANORAMIC_BIN"].to_s.strip
      return env_bin if !env_bin.empty? && File.executable?(env_bin)

      path_bin = ENV.fetch("PATH", "").split(File::PATH_SEPARATOR)
                    .map { |d| File.join(d, "panoramic") }
                    .find { |p| File.executable?(p) }
      return path_bin if path_bin

      home_bin = File.expand_path("~/.local/bin/panoramic")
      return home_bin if ENV["PANORAMIC_NO_CLI_FALLBACK"] != "1" && File.executable?(home_bin)

      nil
    end

    def build_event(opts)
      cohort = opts[:cohort].to_s.strip
      cohort = "operational" unless COHORTS.include?(cohort)
      wf = compact_str(opts[:workflow_id]) || DEFAULT_WORKFLOW_ID
      fl = compact_str(opts[:flow_id]) || DEFAULT_FLOW_ID
      event = {
        "schema_version" => SCHEMA_VERSION, "observation_id" => SecureRandom.uuid,
        "observed_at" => Time.now.utc.iso8601(6), "journey_id" => opts.fetch(:journey_id).to_s,
        "run_id" => opts.fetch(:run_id).to_s, "correlation_id" => compact_str(opts[:correlation_id]),
        "workflow_id" => wf, "flow_id" => fl, "cohort" => cohort,
        "checkpoint_id" => opts.fetch(:checkpoint_id).to_s, "stage" => compact_str(opts[:stage]),
        "component" => compact_str(opts[:component] || "zdots"), "surface" => compact_str(opts[:surface]),
        "attempt" => [opts.fetch(:attempt, 1).to_i, 1].max,
        "outcome" => opts.fetch(:outcome).to_s, "error_code" => compact_str(opts[:error_code]),
        "service" => { "name" => "zdots", "namespace" => "platform" }
      }
      attach_optional_sections!(event, opts)
      event.compact
    end

    def attach_optional_sections!(event, opts)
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
      return true if (bin = panoramic_bin) && emit_via_cli(bin, event)

      write_jsonl(event)
      true
    rescue StandardError => e
      warn "zdots: panoramic-event emit failed (#{e.class}): #{e.message}"
      false
    end

    def emit_for_stage(media_source_id:, stage:, outcome:, panoramic_context: {}, **meta)
      ctx = panoramic_context || {}
      mid_s = media_source_id.to_s
      attrs = { "media_source.id" => mid_s, "ingest.stage" => stage.to_s }
      attrs["ingest.profile"] = meta[:profile].to_s unless meta[:profile].to_s.empty?
      attrs.merge!(meta[:extra_attributes]) if meta[:extra_attributes].is_a?(Hash)
      emit(
        checkpoint_id: "ingest.stage.#{stage}", outcome: outcome,
        journey_id: compact_str(ctx["panoramic_journey_id"]) || mid_s,
        run_id: compact_str(ctx["panoramic_run_id"]) || compact_str(meta[:job_id]) || mid_s,
        correlation_id: ctx["panoramic_correlation_id"], workflow_id: ctx["panoramic_workflow_id"],
        flow_id: ctx["panoramic_flow_id"], cohort: ctx["panoramic_run_class"],
        stage: stage, component: "Zdots::Jobs::IngestMedia", surface: "worker",
        error_code: meta[:error_class], duration_ms: meta[:duration_ms],
        trace_id: meta[:trace_id] || ctx["trace_id"], span_id: meta[:span_id], attributes: attrs
      )
    end

    def validate_required!(event)
      REQUIRED_FIELDS.each { |k| raise ArgumentError, "missing #{k}" if event[k].to_s.strip.empty? }
      raise ArgumentError, "invalid cohort" unless COHORTS.include?(event["cohort"])
    end

    def emit_via_cli(bin, event)
      out_path = prepare_sink
      _, _, status = Open3.capture3(bin, "emit", "--stdin", "--sink", out_path, stdin_data: JSON.generate(event))
      status.success?
    rescue StandardError
      false
    end

    def write_jsonl(event)
      File.open(prepare_sink, "a") { |f| f.write(JSON.generate(event) << "\n") }
    end

    def prepare_sink
      out_path = sink_path
      FileUtils.mkdir_p(File.dirname(out_path))
      out_path
    end

    def compact_str(val)
      (s = val.to_s.strip).empty? ? nil : s
    end
  end
end
