require "test_helper"

module EasyFlow
  class RunFailedRecordTest < ActiveSupport::TestCase
    def stored_flow
      Definition.create!(host: "dummy", slug: "failed-record", persists: :each_step).tap do |flow|
        flow.publish_version(flow.definition_versions.create!(number: 1, definition: flowing({ "slug" => "failed-record", "entry" => "s1",
          "nodes" => %w[s1 s2].map { |id| { "id" => id, "type" => "question", "text" => id, "options" => [ "x" ] } } + [ { "id" => "done", "type" => "terminal", "output" => "answered" } ],
          "edges" => [ { "from" => "s1", "to" => "s2" }, { "from" => "s2", "to" => "done" } ] })))
      end
    end

    test "when recording a visit fails after its row is written the run's step summary is unchanged and does not count that visit" do
      run = Run.find(Run.start(stored_flow).id)
      run.record("s1", "x")
      summary_before = Run.find(run.id).step_summary

      run = Run.find(run.id)
      run.define_singleton_method(:keep_answers) { raise "next step failed" }
      assert_raises(RuntimeError) { run.record("s2", "x") }

      assert_equal summary_before, Run.find(run.id).step_summary
    end
  end
end
