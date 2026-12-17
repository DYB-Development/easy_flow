require "test_helper"

module EasyFlow
  class MarkStepsRecordedAheadTest < ActiveSupport::TestCase
    LAST_MIGRATION_BEFORE_THE_CHANGE = 20261216161628
    FIRST_MIGRATION_AFTER_THE_CHANGE = 20261217183410

    def install_the_change
      migrations = ActiveRecord::MigrationContext.new([ EasyFlow::Engine.root.join("db/migrate").to_s ]).migrations
      ActiveRecord::Migration.suppress_messages do
        migrations.select { |migration| migration.version > LAST_MIGRATION_BEFORE_THE_CHANGE && migration.version < FIRST_MIGRATION_AFTER_THE_CHANGE }.each { |migration| migration.migrate(:up) }
      end
    end

    test "a run saved before the change with a later step recorded before an earlier one waits at the earlier step once the change is installed" do
      flow = Definition.create!(host: "dummy", slug: "saved-ahead")
      flow.publish_version(flow.definition_versions.create!(number: 1, definition: flowing({ "slug" => "saved-ahead", "entry" => "a",
        "nodes" => %w[a b].map { |id| { "id" => id, "type" => "question", "text" => id, "options" => [ "x" ] } } + [ { "id" => "done", "type" => "terminal" } ],
        "edges" => [ { "from" => "a", "to" => "b" }, { "from" => "b", "to" => "done" } ] })))
      run = Run.start(flow)
      run.update_columns(recorded: { "b" => { "value" => "x", "completed_at" => "2026-12-01T09:30:00Z", "run_count" => 1 } }, steps_kept: false)

      install_the_change
      loaded = Run.find(run.id)

      assert_equal "a", loaded.next_step(loaded.recorded)&.id
    end
  end
end
