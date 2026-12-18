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
  end
end
