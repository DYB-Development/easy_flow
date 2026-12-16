require "test_helper"

module EasyFlow
  class FillInRunCountsTest < ActiveSupport::TestCase
    LAST_MIGRATION_BEFORE_THE_CHANGE = 20261208211332

    def stored_run(recorded)
      flow = Definition.create!(host: "dummy", slug: "counted")
      flow.definition_versions.create!(number: 1, definition: flowing({ "slug" => "counted", "entry" => "a", "nodes" => [ { "id" => "a", "type" => "question", "text" => "A", "options" => [ "x" ] } ] }))
      flow.publish_version(flow.definition_versions.first)
      Run.start(flow).tap { |run| run.update_columns(recorded: recorded) }
    end

    def install_the_change
      migrations = ActiveRecord::MigrationContext.new([ EasyFlow::Engine.root.join("db/migrate").to_s ]).migrations
      ActiveRecord::Migration.suppress_messages do
        migrations.select { |migration| migration.version > LAST_MIGRATION_BEFORE_THE_CHANGE }.each { |migration| migration.migrate(:up) }
      end
    end

    test "installing the change gives a step that a previously saved run ran 3 times a run count of 3" do
      run = stored_run({
        "a" => { "value" => "x", "completed_at" => "2026-12-01T09:30:00Z" },
        "a@2" => { "value" => "x", "completed_at" => "2026-12-01T09:31:00Z" },
        "a@3" => { "value" => "x", "completed_at" => "2026-12-01T09:32:00Z" }
      })

      install_the_change

      assert_equal 3, Run.find(run.id).run_count(:a)
    end
  end
end
