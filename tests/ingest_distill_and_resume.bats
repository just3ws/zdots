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
    puts "stitched-vtt-ok"
  '
  [ "$status" -eq 0 ]
  [[ "$output" == *"stitched-vtt-ok"* ]]
}
