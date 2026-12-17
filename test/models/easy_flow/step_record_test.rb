require "test_helper"

module EasyFlow
  class StepRecordTest < ActiveSupport::TestCase
    def started_run
      flow = Definition.create!(host: "dummy", slug: "recorded-steps")
      flow.publish_version(flow.definition_versions.create!(number: 1, definition: flowing({ "slug" => "recorded-steps", "entry" => "a",
        "nodes" => [ { "id" => "a", "type" => "question", "text" => "A", "options" => [ "x" ] } ] })))
      Run.start(flow)
    end

    test "a step record reads back the outputs it was saved with" do
      record = StepRecord.create!(run: started_run, key: "a", step: "a", position: 1, outputs: { "result" => "passed", "coverage" => 91 })

      assert_equal({ "result" => "passed", "coverage" => 91 }, StepRecord.find(record.id).outputs)
    end
  end
end
