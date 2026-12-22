require "test_helper"

module EasyFlow
  class RunEndedRecordTest < ActiveSupport::TestCase
    test "a run that keeps its steps and reaches its end holds the same visits in the same order in its whole record as in its step rows" do
      flow = Definition.create!(host: "dummy", slug: "ended-record")
      flow.publish_version(flow.definition_versions.create!(number: 1, definition: flowing({ "slug" => "ended-record", "entry" => "s1",
        "nodes" => [ { "id" => "s1", "type" => "question", "text" => "s1", "options" => [ "x" ] },
                     { "id" => "s2", "type" => "question", "text" => "s2", "options" => [ "x" ] },
                     { "id" => "done", "type" => "terminal", "output" => "answered" } ],
        "edges" => [ { "from" => "s1", "to" => "s2" }, { "from" => "s2", "to" => "done" } ] })))
      run = Run.start(flow)
      run.record("s1", { "answer" => "one" })
      run.record("s2", { "answer" => "two" })

      rows = run.step_records.order(:position).map { |row| [ row.key, row.outputs ] }

      assert_equal rows, Run.find(run.id).read_attribute(:recorded).to_h.map { |key, visit| [ key, visit["value"] ] }
    end
  end
end
