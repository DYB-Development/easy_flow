require "test_helper"

module EasyFlow
  class RunRecordConcurrentPositionsTest < ActiveSupport::TestCase
    def stored_flow
      Definition.create!(host: "dummy", slug: "record-concurrent", persists: :each_step).tap do |flow|
        flow.publish_version(flow.definition_versions.create!(number: 1, definition: flowing({ "slug" => "record-concurrent", "entry" => "s1",
          "nodes" => [ { "id" => "s1", "type" => "question", "text" => "s1", "options" => [ "x" ] },
                       { "id" => "s2", "type" => "question", "text" => "s2", "options" => [ "x" ] },
                       { "id" => "done", "type" => "terminal", "output" => "answered" } ],
          "edges" => [ { "from" => "s1", "to" => "s2" }, { "from" => "s2", "to" => "done" } ] })))
      end
    end

    test "when two visits of different steps of one run are recorded at the same moment, the two visits finish with different positions" do
      run = Run.start(stored_flow)
      first = Run.find(run.id)
      second = Run.find(run.id)
      first.step_summary
      second.step_summary

      first.record("s1", { "answer" => "x" })
      second.record("s2", { "answer" => "x" })

      positions = StepRecord.where(run_id: run.id, key: %w[s1 s2]).pluck(:position)
      assert_equal 2, positions.size
      assert_equal 2, positions.uniq.size
    end

    test "when two visits of different steps of one run are recorded at the same moment, the run's step summary counts both visits" do
      run = Run.start(stored_flow)
      first = Run.find(run.id)
      second = Run.find(run.id)
      first.step_summary
      second.step_summary

      first.record("s1", { "result" => "passed" })
      second.record("s2", { "result" => "passed" })

      steps = Run.find(run.id).step_summary.to_h["steps"]
      assert_equal 1, steps.dig("s1", "runs")
      assert_equal 1, steps.dig("s2", "runs")
    end
  end
end
