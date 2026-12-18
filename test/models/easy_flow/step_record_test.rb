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

    class Shelf
      def reads
        %w[stock]
      end

      def carry_out(_name, _values)
        { "title" => "Boots" }
      end
    end

    def reading_run
      flow = Definition.create!(host: "dummy", slug: "reading-steps")
      flow.publish_version(flow.definition_versions.create!(number: 1, definition: flowing({ "slug" => "reading-steps", "entry" => "pick",
        "nodes" => [ { "id" => "pick", "type" => "question", "text" => "Which?", "options" => [ "good" ] },
                     { "id" => "lookup", "type" => "read_data", "data" => "stock", "inputs" => [ { "name" => "sku", "step" => "pick", "output" => "answer" } ] } ],
        "edges" => [ { "from" => "pick", "to" => "lookup" } ] })))
      Run.start(flow)
    end

    test "a saved step that reads one output of an earlier step records a pointer to that step's visit and the output" do
      EasyFlow.data_source = Shelf.new
      run = reading_run
      run.record("pick", "good")

      run.advance

      assert_equal [ { "visit" => "pick", "output" => "answer" } ], run.step_records.find_by!(key: "lookup").inputs
    ensure
      EasyFlow.data_source = nil
    end
  end
end
