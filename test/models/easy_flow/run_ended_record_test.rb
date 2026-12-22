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

    test "an ended run whose last step is undone gives the visits as they are after the undo when its whole record is read" do
      flow = Definition.create!(host: "dummy", slug: "ended-undo")
      flow.publish_version(flow.definition_versions.create!(number: 1, definition: flowing({ "slug" => "ended-undo", "entry" => "s1",
        "nodes" => [ { "id" => "s1", "type" => "question", "text" => "s1", "options" => [ "x" ] },
                     { "id" => "s2", "type" => "question", "text" => "s2", "options" => [ "x" ] },
                     { "id" => "done", "type" => "terminal", "output" => "answered" } ],
        "edges" => [ { "from" => "s1", "to" => "s2" }, { "from" => "s2", "to" => "done" } ] })))
      run = Run.start(flow)
      run.record("s1", { "answer" => "one" })
      run.record("s2", { "answer" => "two" })

      run.discard_last

      assert_equal({ "s1" => { "answer" => "one" } }, Run.find(run.id).recorded.transform_values { |visit| visit.is_a?(Hash) && visit.key?("value") ? visit["value"] : visit })
    end

    test "an ended run moved onto another version gives the visits as they are after the move when its whole record is read" do
      steps = ->(ids) { ids.map { |id| { "id" => id, "type" => "question", "text" => id, "options" => [ "x" ] } } + [ { "id" => "done", "type" => "terminal", "output" => "answered" } ] }
      joined = ->(ids) { (ids + [ "done" ]).each_cons(2).map { |from, to| { "from" => from, "to" => to } } }
      flow = Definition.create!(host: "dummy", slug: "ended-move")
      flow.publish_version(flow.definition_versions.create!(number: 1, definition: flowing({ "slug" => "ended-move", "entry" => "a", "nodes" => steps.call(%w[a c]), "edges" => joined.call(%w[a c]) })))
      run = Run.start(flow)
      run.record("a", "x")
      run.record("c", "x")
      newer = flow.definition_versions.create!(number: 2, definition: flowing({ "slug" => "ended-move", "entry" => "a", "nodes" => steps.call(%w[a b c]), "edges" => joined.call(%w[a b c]) }))
      flow.publish_version(newer)

      run.move_to(newer)

      assert_equal({ a: "x", c: "x" }, Run.find(run.id).recorded)
    end
  end
end
