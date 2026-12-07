require "test_helper"
require "open3"

module EasyFlow
  class MoveEasyFlowVersionsOntoLineageTest < ActiveSupport::TestCase
    MIGRATE_A_FLOW_WITH_VERSIONS = <<~RUBY
      require "bundler/setup"
      require "tmpdir"
      ENV["RAILS_ENV"] = "test"
      require "./test/dummy/config/environment"

      Dir.mktmpdir do |dir|
        ActiveRecord::Base.establish_connection(adapter: "sqlite3", database: File.join(dir, "moved.sqlite3"))
        ActiveRecord::Migration.verbose = false
        connection = ActiveRecord::Base.connection
        migrations = ActiveRecord::MigrationContext.new([ "db/migrate", Lineage::Engine.root.join("db/migrate").to_s ])
        migrations.migrate(20261203224123)
        connection.execute("INSERT INTO easy_flow_definitions (host, public_code, created_at, updated_at) VALUES ('dummy', 'flow', '2026-11-04', '2026-11-04')")
        connection.execute(%q(INSERT INTO easy_flow_versions (flow_id, number, definition, changes_captured, status, public_code, created_at) SELECT id, 1, '{"slug":"demo"}', '[{"action":"added"}]', 'superseded', 'one', '2026-11-04' FROM easy_flow_definitions))
        connection.execute(%q(INSERT INTO easy_flow_versions (flow_id, number, definition, changes_captured, status, public_code, created_at) SELECT id, 2, '{"slug":"demo"}', '[]', 'live', 'two', '2026-11-05' FROM easy_flow_definitions))
        migrations.migrate
        puts connection.select_rows("SELECT number, status, document, public_code FROM lineage_versions ORDER BY number").to_json
      end
    RUBY

    MIGRATE_A_RUN_ON_AN_OLD_VERSION = <<~RUBY
      require "bundler/setup"
      require "tmpdir"
      ENV["RAILS_ENV"] = "test"
      require "./test/dummy/config/environment"

      Dir.mktmpdir do |dir|
        ActiveRecord::Base.establish_connection(adapter: "sqlite3", database: File.join(dir, "moved.sqlite3"))
        ActiveRecord::Migration.verbose = false
        connection = ActiveRecord::Base.connection
        migrations = ActiveRecord::MigrationContext.new([ "db/migrate", Lineage::Engine.root.join("db/migrate").to_s ])
        migrations.migrate(20261203224123)
        connection.execute("INSERT INTO easy_flow_definitions (host, public_code, created_at, updated_at) VALUES ('dummy', 'flow', '2026-11-04', '2026-11-04')")
        connection.execute(%q(INSERT INTO easy_flow_versions (flow_id, number, definition, changes_captured, status, public_code, created_at) SELECT id, 1, '{"slug":"demo"}', '[{"action":"added"}]', 'superseded', 'one', '2026-11-04' FROM easy_flow_definitions))
        connection.execute(%q(INSERT INTO easy_flow_versions (flow_id, number, definition, changes_captured, status, public_code, created_at) SELECT id, 2, '{"slug":"demo"}', '[]', 'live', 'two', '2026-11-05' FROM easy_flow_definitions))
        connection.execute("INSERT INTO easy_flow_runs (flow_id, definition_version_id, public_code, created_at, updated_at) SELECT flow_id, id, 'run', '2026-11-05', '2026-11-05' FROM easy_flow_versions WHERE number = 1")
        connection.execute("INSERT INTO lineage_versions (record_type, record_id, public_code, number, document, shape, status, created_at, updated_at) VALUES ('Article', 1, 'taken', 1, '{}', 1, 'live', '2026-11-01', '2026-11-01')")
        migrations.migrate
        puts connection.select_value("SELECT lineage_versions.public_code FROM easy_flow_runs JOIN lineage_versions ON lineage_versions.id = easy_flow_runs.definition_version_id")
      end
    RUBY

    test "a flow's versions are still there after the upgrade, with their numbers, statuses, changes and codes" do
      output, = Open3.capture2e(RbConfig.ruby, "-e", MIGRATE_A_FLOW_WITH_VERSIONS, chdir: Engine.root.to_s)

      assert_equal [ [ 1, "superseded", { "definition" => { "slug" => "demo" }, "changes" => [ { "action" => "added" } ] }, "one" ],
        [ 2, "live", { "definition" => { "slug" => "demo" }, "changes" => [] }, "two" ] ],
        JSON.parse(output.strip).map { |number, status, document, code| [ number, status, JSON.parse(document), code ] }
    end

    test "a run started on an older version of a flow stays on that version after the upgrade" do
      output, = Open3.capture2e(RbConfig.ruby, "-e", MIGRATE_A_RUN_ON_AN_OLD_VERSION, chdir: Engine.root.to_s)

      assert_equal "one", output.strip
    end
  end
end
