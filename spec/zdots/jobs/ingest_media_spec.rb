# frozen_string_literal: true

require "spec_helper"
require "zdots"
require "zdots/jobs/ingest_media"

RSpec.describe Zdots::Jobs::IngestMedia do
  describe "#publish_clips" do
    it "invokes the publisher from libexec" do
      job = described_class.new(nil)
      job.instance_variable_set(:@mid, "0019f17a-a5be-41ac-b67b-7bd75350e454")
      success = instance_double(Process::Status, success?: true)
      allow(Zdots).to receive(:run_bounded).and_return(["", success])

      job.send(:publish_clips)

      expect(Zdots).to have_received(:run_bounded).with(
        File.join(Zdots::ZDOTDIR, "libexec", "zdots-publish"),
        "0019f17a-a5be-41ac-b67b-7bd75350e454",
        timeout: described_class::RECIPE_TIMEOUT
      )
    end
  end
end
