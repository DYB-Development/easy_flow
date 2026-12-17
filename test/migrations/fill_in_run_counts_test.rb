require "test_helper"

module EasyFlow
  class FillInRunCountsTest < ActiveSupport::TestCase
    LAST_MIGRATION_BEFORE_THE_CHANGE = 20261208211332
    FIRST_MIGRATION_AFTER_THE_CHANGE = 20261217183410

    def stored_run(recorded)
      flow = Definition.create!(host: "dummy", slug: "counted")
      flow.definition_versions.create!(number: 1, definition: flowing({ "slug" => "counted", "entry" => "a", "nodes" => [ { "id" => "a", "type" => "question", "text" => "A", "options" => [ "x" ] } ] }))
      flow.publish_version(flow.definition_versions.first)
      Run.start(flow).tap { |run| run.update_columns(recorded: recorded, steps_kept: false) }
    end

    def install_the_change
      migrations = ActiveRecord::MigrationContext.new([ EasyFlow::Engine.root.join("db/migrate").to_s ]).migrations
      ActiveRecord::Migration.suppress_messages do
        migrations.select { |migration| migration.version > LAST_MIGRATION_BEFORE_THE_CHANGE && migration.version < FIRST_MIGRATION_AFTER_THE_CHANGE }.each { |migration| migration.migrate(:up) }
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

    test "a run saved before the change and waiting on a step gets the same next step after the change is installed, without replaying the run" do
      routed = []
      EasyFlow.step(:traced_saved_question) { awaits_input; route { |node, _state| routed << node.id; "again" if node.id == "s5" } }
      ids = (1..5).map { |number| "s#{number}" }
      flow = Definition.create!(host: "dummy", slug: "saved-loop")
      flow.definition_versions.create!(number: 1, definition: flowing({ "slug" => "saved-loop", "entry" => "s1",
        "nodes" => ids.map { |id| { "id" => id, "type" => "traced_saved_question" } },
        "edges" => ids.each_cons(2).map { |from, to| { "from" => from, "to" => to } } + [ { "from" => "s5", "to" => "s1", "on" => "again" } ] }))
      flow.publish_version(flow.definition_versions.first)
      run = Run.start(flow)
      run.update_columns(recorded: (ids + ids.map { |id| "#{id}@2" }).to_h { |visit| [ visit, { "value" => "x" } ] }, steps_kept: false)

      install_the_change
      loaded = Run.find(run.id)
      routed.clear
      following = loaded.next_step(loaded.recorded)

      assert_equal [ "s1@3", [ "s5" ] ], [ following&.id, routed.uniq ]
    end
  end
end
