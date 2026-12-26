#!/usr/bin/env bats
# tests/ingest_distill_and_resume.bats — regression checks for ghost resume, distill loop guard, and stitched VTT/paragraphs

setup() {
  load "setup.bash"
  setup_environment
}

@test "IngestMedia#ensure_raw invalidates done summary whose artifact_path is missing from disk" {
  run ruby -I "$REPO_ROOT/lib" -e '
    require "zdots"
    require "zdots/jobs/ingest_media"

    deleted = false
    fallback_called = false

    FakeRow = Struct.new(:status, :artifact_path) do
      define_method(:delete) { deleted = true }
    end
    missing = FakeRow.new("done", "/tmp/does-not-exist-raw-artifact.txt")
    src = Struct.new(:duration_sec).new(120)

    job = Zdots::Jobs::IngestMedia.allocate
    job.instance_variable_set(:@mid, "aaaaaaaa-bbbb-4ccc-8ddd-eeeeeeeeeeee")
    job.instance_variable_set(:@profile, "standard")
    job.instance_variable_set(:@src, src)
    job.instance_variable_set(:@panoramic_context, {})

    Zdots::Models::PipelineRun.define_singleton_method(:first) { |**_| missing }
    job.define_singleton_method(:stage) { |name, &_| fallback_called = (name == "raw"); "/tmp/re-transcribed.txt" }

    res = job.send(:ensure_raw)
    raise "expected deleted=true" unless deleted
    raise "expected fallback_called=true" unless fallback_called
    raise "unexpected res=#{res}" unless res == "/tmp/re-transcribed.txt"
    puts "ghost-resume-fixed"
  '
  [ "$status" -eq 0 ]
  [[ "$output" == *"ghost-resume-fixed"* ]]
}

@test "IngestMedia#validate_distilled_briefing! rejects repeated loop lines and runaway size" {
  run ruby -I "$REPO_ROOT/lib" -e '
    require "zdots"
    require "zdots/jobs/ingest_media"

    job = Zdots::Jobs::IngestMedia.allocate
    src = "short sample transcript text"

    good = "Summary: concise insight.\n- [00:10] Point one\n- [00:25] Point two\n"
    job.send(:validate_distilled_briefing!, good, src)

    looped = "1. **Same heading**: This exact insight sentence keeps repeating verbatim forever.\n" * 4
    failed_loop = false
    begin
      job.send(:validate_distilled_briefing!, looped, src * 20)
    rescue RuntimeError => e
      failed_loop = e.message.include?("repetition loop")
    end
    raise "expected repetition loop rejection" unless failed_loop

    failed_size = false
    begin
      job.send(:validate_distilled_briefing!, "x" * 20_000, src)
    rescue RuntimeError => e
      failed_size = e.message.include?("runaway")
    end
    raise "expected runaway size rejection" unless failed_size
    puts "distill-guard-ok"
  '
  [ "$status" -eq 0 ]
  [[ "$output" == *"distill-guard-ok"* ]]
}

@test "TranscribeChunk formats stitched paragraphs and offset-shifted .vtt cues" {
  local tmp_dir="$BATS_TEST_TMPDIR/chunks"
  mkdir -p "$tmp_dir"
  cat >"$tmp_dir/chunk_000.txt" <<'TXT'
First sentence ends here. Second sentence follows cleanly.
TXT
  cat >"$tmp_dir/chunk_000.json" <<'JSON'
{"transcription":[{"timestamps":{"from":"00:00:02,000","to":"00:00:05,500"},"text":"First line cue."}]}
JSON
  cat >"$tmp_dir/chunk_001.txt" <<'TXT'
Second sentence follows cleanly. Third sentence starts later chunk.
TXT
  cat >"$tmp_dir/chunk_001.json" <<'JSON'
{"transcription":[
  {"timestamps":{"from":"00:00:04,000","to":"00:00:08,000"},"text":"Overlap cue skipped."},
  {"timestamps":{"from":"00:00:20,000","to":"00:00:25,000"},"text":"Shifted chunk two cue."}
]}
JSON

  run ruby -I "$REPO_ROOT/lib" -e '
    require "zdots"
    require "zdots/jobs/transcribe_chunk"

    Row = Struct.new(:chunk_index, :artifact_path)
    rows = [
      Row.new(0, "'"$tmp_dir"'/chunk_000.txt"),
      Row.new(1, "'"$tmp_dir"'/chunk_001.txt")
    ]
    vtt_out = "'"$tmp_dir"'/stitched.vtt"
    Zdots::Jobs::TranscribeChunk.write_stitched_vtt(rows, vtt_out)
    vtt = File.read(vtt_out)
    raise "missing 00:00:02.000" unless vtt.include?("00:00:02.000 --> 00:00:05.500")
    raise "should skip overlap cue" if vtt.include?("Overlap cue skipped.")
    raise "expected shifted 585+20=605s = 00:10:05.000" unless vtt.include?("00:10:05.000 --> 00:10:10.000")

    long_text = ("One sentence here. Two sentences there. " * 40).strip
    para = Zdots::Jobs::TranscribeChunk.paragraphize_transcript(long_text, target_chars: 200)
    raise "expected multi-paragraph output" unless para.split("\n\n").size > 3

    cat_abs = File.join("'"$tmp_dir"'", "abs")
    FileUtils.mkdir_p(cat_abs)
    File.write("#{cat_abs}/c0.txt", "Start.")
    File.write("#{cat_abs}/c0.json", { transcription: [{ timestamps: { from: "00:00:02,000", to: "00:00:05,000" }, text: "First window." }] }.to_json)
    File.write("#{cat_abs}/c1.txt", "Second.")
    File.write("#{cat_abs}/c1.json", { transcription: [
      { timestamps: { from: "00:09:49,000", to: "00:09:53,000" }, text: "Already offset overlap skipped." },
      { timestamps: { from: "00:10:05,000", to: "00:10:10,000" }, text: "Already offset kept." }
    ] }.to_json)
    abs_vtt = "#{cat_abs}/stitched_abs.vtt"
    Zdots::Jobs::TranscribeChunk.write_stitched_vtt([Row.new(0, "#{cat_abs}/c0.txt"), Row.new(1, "#{cat_abs}/c1.txt")], abs_vtt)
    av = File.read(abs_vtt)
    raise "should skip already-offset overlap" if av.include?("Already offset overlap skipped.")
    raise "should preserve 00:10:05.000 without double shift" unless av.include?("00:10:05.000 --> 00:10:10.000")
    puts "stitched-vtt-ok"
  '
  [ "$status" -eq 0 ]
  [[ "$output" == *"stitched-vtt-ok"* ]]
}

@test "IngestMedia#enqueue_chunk updates payload on fingerprint conflict" {
  run ruby -I "$REPO_ROOT/lib" -e '
    require "zdots"
    require "zdots/jobs/ingest_media"

    captured_conflict_opts = nil
    captured_insert_row = nil

    fake_ds = Object.new
    fake_ds.define_singleton_method(:insert_conflict) do |**opts|
      captured_conflict_opts = opts
      inserter = Object.new
      inserter.define_singleton_method(:insert) { |**row| captured_insert_row = row }
      inserter
    end

    Zdots::Models::Job.define_singleton_method(:dataset) { fake_ds }
    Sequel.define_singleton_method(:pg_jsonb) { |h| { wrapped: h } } unless Sequel.respond_to?(:pg_jsonb)

    job = Zdots::Jobs::IngestMedia.allocate
    job.instance_variable_set(:@mid, "11111111-2222-4333-8444-555555555555")
    job.instance_variable_set(:@profile, "standard")
    job.instance_variable_set(:@panoramic_context, {
      "panoramic_workflow_id" => "wf-fresh-999",
      "panoramic_flow_id" => "flow-fresh-123"
    })

    job.send(:enqueue_chunk, 0, offset: 0, n: 2, wav: "/tmp/test.wav")

    upd = captured_conflict_opts.fetch(:update)
    raise "expected :payload in insert_conflict update hash" unless upd.key?(:payload)
    raise "expected identical payload object in update and insert" unless upd[:payload] == captured_insert_row[:payload]
    unwrapped = upd[:payload].respond_to?(:to_h) ? upd[:payload].to_h : upd[:payload]
    body = unwrapped[:wrapped] || unwrapped
    raise "missing refreshed panoramic_workflow_id" unless body["panoramic_workflow_id"] == "wf-fresh-999"
    raise "missing refreshed panoramic_flow_id" unless body["panoramic_flow_id"] == "flow-fresh-123"
    puts "enqueue-chunk-conflict-payload-ok"
  '
  [ "$status" -eq 0 ]
  [[ "$output" == *"enqueue-chunk-conflict-payload-ok"* ]]
}

@test "IngestMedia#validate_timeline! enforces schema, valid bounds, and rejects duplicates" {
  run ruby -I "$REPO_ROOT/lib" -e '
    require "zdots"
    require "zdots/jobs/ingest_media"

    job = Zdots::Jobs::IngestMedia.allocate
    job.instance_variable_set(:@src, Struct.new(:duration_sec).new(740))

    good_json = JSON.generate({
      "timeline" => [
        { "start_sec" => 0, "end_sec" => 36, "kind" => "clip", "title" => "Hook & Ambition", "reason" => "Opens with 10x standard.", "quote" => "Ask for 10x better." },
        { "start_sec" => 211, "end_sec" => 245, "kind" => "clip", "title" => "Rival Verification", "reason" => "Hostile judge across families.", "quote" => "Never let a model grade itself." }
      ]
    })
    parsed = job.send(:validate_timeline!, good_json)
    raise "expected 2 clips" unless parsed.fetch("timeline").size == 2

    cases = {
      "malformed json" => "{not valid json",
      "empty array" => JSON.generate({ "timeline" => [] }),
      "bad bounds" => JSON.generate({ "timeline" => [{ "start_sec" => 45, "end_sec" => 12, "kind" => "clip", "title" => "Backwards" }] }),
      "duplicate insight" => JSON.generate({ "timeline" => [
        { "start_sec" => 0, "end_sec" => 12, "kind" => "clip", "title" => "Lauren Workflow", "reason" => "Same", "quote" => "Your prompts should feel a little delusional." },
        { "start_sec" => 12, "end_sec" => 45, "kind" => "clip", "title" => "Lauren Workflow", "reason" => "Same", "quote" => "Your prompts should feel a little delusional." }
      ] }),
      "exceeds duration" => JSON.generate({ "timeline" => [{ "start_sec" => 700, "end_sec" => 999, "kind" => "clip", "title" => "Past end" }] })
    }
    cases.each do |label, payload|
      failed = false
      begin
        job.send(:validate_timeline!, payload)
      rescue RuntimeError
        failed = true
      end
      raise "expected rejection for #{label}" unless failed
    end
    puts "timeline-validator-ok"
  '
  [ "$status" -eq 0 ]
  [[ "$output" == *"timeline-validator-ok"* ]]
}

@test "IngestMedia#extract_timeline passes AIQ_JSON_SCHEMA and writes canonical validated JSON" {
  local tmp_dir="$BATS_TEST_TMPDIR/timeline"
  mkdir -p "$tmp_dir"
  local raw="$tmp_dir/sample.txt"
  printf 'Line one\nLine two\n' >"$raw"

  run ruby -I "$REPO_ROOT/lib" -e '
    require "zdots"
    require "zdots/jobs/ingest_media"

    seen_env = nil
    job = Zdots::Jobs::IngestMedia.allocate
    job.instance_variable_set(:@src, Struct.new(:duration_sec, :primer_text, :tags).new(120, "", []))
    job.define_singleton_method(:apply_corrections) { |text| [text, []] }

    job.define_singleton_method(:distill_call) do |_task, _input, extra_env: {}|
      seen_env = extra_env
      "```json\n{\"timeline\":[{\"start_sec\":5,\"end_sec\":40,\"kind\":\"clip\",\"title\":\"Core Thesis\",\"reason\":\"Clear claim\",\"quote\":\"Pair start and end.\"}]}\n```"
    end

    res = job.send(:extract_timeline, "'"$raw"'")
    raise "missing AIQ_JSON_SCHEMA" unless seen_env && seen_env["AIQ_JSON_SCHEMA"].to_s.include?("timeline")
    schema = JSON.parse(seen_env["AIQ_JSON_SCHEMA"])
    raise "expected array type on timeline" unless schema.dig("properties", "timeline", "type") == "array"

    written = JSON.parse(File.read(res[:path], encoding: "UTF-8"))
    raise "expected parsed timeline" unless written["timeline"].size == 1
    puts "extract-timeline-guarded-ok"
  '
  [ "$status" -eq 0 ]
  [[ "$output" == *"extract-timeline-guarded-ok"* ]]
}
