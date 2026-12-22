require "test_helper"

module EasyFlow
  class RunRecordFailureTest < ActiveSupport::TestCase
    def stored_flow
      Definition.create!(host: "dummy", slug: "record-failure", persists: :each_step).tap do |flow|
        flow.publish_version(flow.definition_versions.create!(number: 1, definition: flowing({ "slug" => "record-failure", "entry" => "s1",
          "nodes" => [ { "id" => "s1", "type" => "question", "text" => "s1", "options" => [ "x" ] }, { "id" => "done", "type" => "terminal", "output" => "answered" } ],
          "edges" => [ { "from" => "s1", "to" => "done" } ] })))
      end
    end

    test "recording a visit on a run that keeps its steps, when it fails after the visit's row is written, leaves the run with no row for that visit" do
      run = Run.find(Run.start(stored_flow).id)
      run.define_singleton_method(:update_columns) { |*| raise ActiveRecord::StatementInvalid, "write failed" }

      assert_raises(ActiveRecord::StatementInvalid) { run.record("s1", { "answer" => "x" }) }

      assert_not StepRecord.where(run_id: run.id, key: "s1").exists?
    end

    test "recording a visit on a run that keeps its steps, when it fails after the visit's row is written, leaves the run's next step unchanged and not counting that visit" do
      run = Run.find(Run.start(stored_flow).id)
      before = run.next_step_key
      run.define_singleton_method(:update_columns) do |attributes|
        raise ActiveRecord::StatementInvalid, "write failed" if attributes.key?(:next_step_key)

        super(attributes)
      end

      assert_raises(ActiveRecord::StatementInvalid) { run.record("s1", { "answer" => "x" }) }

      assert_equal before, Run.find(run.id).next_step_key
    end
  end
end
