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

    test "an ended run with 1000 visits of about 15 KB each reads its whole record in no more than twice the time of reading the same visits kept in one column" do
      flow = Definition.create!(host: "dummy", slug: "ended-speed")
      flow.publish_version(flow.definition_versions.create!(number: 1, definition: flowing({ "slug" => "ended-speed", "entry" => "q",
        "nodes" => [ { "id" => "q", "type" => "question", "text" => "q", "options" => [ "x" ] },
                     { "id" => "done", "type" => "terminal", "output" => "answered" } ],
        "edges" => [ { "from" => "q", "to" => "done" } ] })))
      run = Run.start(flow)
      visits = (1..1000).to_h { |number| [ "q@#{number}", { "value" => { "answer" => "x" * 15_000 }, "completed_at" => Time.current.utc.iso8601 } ] }
      run.store_visits(visits)
      run.update_columns(ended_at_end: true, recorded: run.stored_visits)
      timed = ->(&read) { 3.times.map { started = Process.clock_gettime(Process::CLOCK_MONOTONIC); read.call; Process.clock_gettime(Process::CLOCK_MONOTONIC) - started }.min }

      whole = timed.call { Run.find(run.id).recorded }
      one_column = timed.call { Run.find(run.id).read_attribute(:recorded).to_h }

      assert_operator whole, :<=, one_column * 2
    end
  end
end
