require "test_helper"

module EasyFlow
  class MoveRunsIntoStepRecordsTest < ActiveSupport::TestCase
    STEP_RECORDS_LAYOUT = 20261217183410

    def run_the_migration
      migrations = ActiveRecord::MigrationContext.new([ EasyFlow::Engine.root.join("db/migrate").to_s ]).migrations
      ActiveRecord::Migration.suppress_messages do
        migrations.select { |migration| migration.version > STEP_RECORDS_LAYOUT }.each { |migration| migration.migrate(:up) }
      end
    end

    test "a run saved before the change is held as step records with the same recorded values in the same order once the host runs the migration" do
      flow = Definition.create!(host: "dummy", slug: "saved-before")
      flow.publish_version(flow.definition_versions.create!(number: 1, definition: flowing({ "slug" => "saved-before", "entry" => "second",
        "nodes" => %w[second first].map { |id| { "id" => id, "type" => "question", "text" => id, "options" => [ "x", "y" ] } } + [ { "id" => "done", "type" => "terminal" } ],
        "edges" => [ { "from" => "second", "to" => "first" }, { "from" => "first", "to" => "done" } ] })))
      run = Run.start(flow)
      run.update_columns(steps_kept: false, step_summary: nil, recorded: {
        "second" => { "value" => "y", "completed_at" => "2026-12-01T09:30:00Z" },
        "first" => { "value" => "x", "completed_at" => "2026-12-01T09:31:00Z" } })

      run_the_migration
      moved = Run.find(run.id)

      saved = [ [ "second", "y" ], [ "first", "x" ] ]
      assert_equal({ step_records: saved, read_back: saved },
        { step_records: moved.step_records.order(:position).pluck(:key, :outputs), read_back: moved.recorded.map { |key, value| [ key.to_s, value ] } })
    end

    test "a moved run reads back the same completion time for each step as before the move" do
      flow = Definition.create!(host: "dummy", slug: "timed-before")
      flow.publish_version(flow.definition_versions.create!(number: 1, definition: flowing({ "slug" => "timed-before", "entry" => "a",
        "nodes" => %w[a b].map { |id| { "id" => id, "type" => "question", "text" => id, "options" => [ "x" ] } } + [ { "id" => "done", "type" => "terminal" } ],
        "edges" => [ { "from" => "a", "to" => "b" }, { "from" => "b", "to" => "done" } ] })))
      run = Run.start(flow)
      run.update_columns(steps_kept: false, step_summary: nil, recorded: {
        "a" => { "value" => "x", "completed_at" => "2026-12-01T09:30:00Z" },
        "b" => { "value" => "x", "completed_at" => "2026-12-02T17:45:12Z" } })
      before_the_move = Run.find(run.id).completed_at

      run_the_migration

      assert_equal before_the_move, Run.find(run.id).completed_at
    end

    test "a moved run whose stored run count says a repeating step has used all its passes continues to the step after it" do
      publish = lambda do |slug, nodes, edges|
        Definition.create!(host: "dummy", slug: slug).tap do |flow|
          flow.publish_version(flow.definition_versions.create!(number: 1, definition: flowing({ "slug" => slug, "entry" => nodes.first["id"], "nodes" => nodes, "edges" => edges })))
        end
      end
      quizzes = %w[history-before science-before].map { |slug| publish.call(slug, [ { "id" => "done", "type" => "terminal" } ], []) }
      event = publish.call("played-before",
        [ { "id" => "play", "type" => "play_flows", "flows" => quizzes.map { |quiz| quiz.id.to_s } },
          { "id" => "after", "type" => "question", "text" => "Again?", "options" => [ "no" ] } ],
        [ { "from" => "play", "to" => "after" } ])
      run = Run.start(event)
      run.update_columns(steps_kept: false, step_summary: nil, next_step_key: nil, ready_step_keys: nil, recorded: {
        "play" => { "value" => "ended", "completed_at" => "2026-12-01T09:30:00Z", "run_count" => 2 } })

      run_the_migration
      moved = Run.find(run.id)
      moved.advance

      assert_equal "after", moved.next_step&.id
    end

    test "a moved run with a later step recorded ahead of an unanswered earlier one waits at the earlier step and ends only once it is answered" do
      flow = Definition.create!(host: "dummy", slug: "ahead-before")
      flow.publish_version(flow.definition_versions.create!(number: 1, definition: flowing({ "slug" => "ahead-before", "entry" => "a",
        "nodes" => %w[a b].map { |id| { "id" => id, "type" => "question", "text" => id, "options" => [ "x" ] } } + [ { "id" => "done", "type" => "terminal" } ],
        "edges" => [ { "from" => "a", "to" => "b" }, { "from" => "b", "to" => "done" } ] })))
      run = Run.start(flow)
      run.update_columns(steps_kept: false, step_summary: nil, next_step_key: nil, ready_step_keys: nil, recorded: {
        "b" => { "value" => "x", "completed_at" => "2026-12-01T09:30:00Z", "ahead" => true } })

      run_the_migration
      moved = Run.find(run.id)
      before_the_answer = [ moved.next_step&.id, moved.ended_at_end? ]
      moved.record("a", "x")

      assert_equal [ [ "a", false ], true ], [ before_the_answer, moved.ended_at_end? ]
    end

    test "a run already held as step records reads back the same values and completion times once the host runs the migration" do
      flow = Definition.create!(host: "dummy", slug: "held-as-records")
      flow.publish_version(flow.definition_versions.create!(number: 1, definition: flowing({ "slug" => "held-as-records", "entry" => "a",
        "nodes" => [ { "id" => "a", "type" => "question", "text" => "a", "options" => [ "x" ] }, { "id" => "done", "type" => "terminal" } ],
        "edges" => [ { "from" => "a", "to" => "done" } ] })))
      run = Run.start(flow)
      travel_to(Time.utc(2026, 12, 1, 9, 30)) { run.record("a", "x") }

      run_the_migration
      loaded = Run.find(run.id)

      assert_equal({ recorded: { "a" => "x" }, completed_at: { "a" => Time.utc(2026, 12, 1, 9, 30) } },
        { recorded: loaded.recorded.stringify_keys, completed_at: loaded.completed_at.stringify_keys })
    end
  end
end
