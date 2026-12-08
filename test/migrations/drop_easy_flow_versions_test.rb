require "test_helper"
require "open3"

module EasyFlow
  class DropEasyFlowVersionsTest < ActiveSupport::TestCase
    UPGRADE = <<~RUBY
      require "bundler/setup"
      require "tmpdir"
      ENV["RAILS_ENV"] = "test"
      require "./test/dummy/config/environment"

      Dir.mktmpdir do |dir|
        ActiveRecord::Base.establish_connection(adapter: "sqlite3", database: File.join(dir, "upgraded.sqlite3"))
        ActiveRecord::Migration.verbose = false
        connection = ActiveRecord::Base.connection
        migrations = ActiveRecord::MigrationContext.new([ "db/migrate", Lineage::Engine.root.join("db/migrate").to_s ])
        migrations.migrate(20261203224123)
        connection.execute("INSERT INTO easy_flow_definitions (host, public_code, created_at, updated_at) VALUES ('dummy', 'flow', '2026-11-04', '2026-11-04')")
        connection.execute(%q(INSERT INTO easy_flow_versions (flow_id, number, definition, changes_captured, status, public_code, created_at) SELECT id, 1, '{"slug":"demo"}', '[]', 'live', 'one', '2026-11-04' FROM easy_flow_definitions))
        migrations.migrate
        puts connection.table_exists?(:easy_flow_versions)
      end
    RUBY

    LEFT_BEHIND = <<~RUBY
      require "bundler/setup"
      require "tmpdir"
      ENV["RAILS_ENV"] = "test"
      require "./test/dummy/config/environment"

      Dir.mktmpdir do |dir|
        ActiveRecord::Base.establish_connection(adapter: "sqlite3", database: File.join(dir, "left.sqlite3"))
        ActiveRecord::Migration.verbose = false
        connection = ActiveRecord::Base.connection
        migrations = ActiveRecord::MigrationContext.new([ "db/migrate", Lineage::Engine.root.join("db/migrate").to_s ])
        migrations.migrate(20261207190144)
        connection.execute("INSERT INTO easy_flow_definitions (host, public_code, created_at, updated_at) VALUES ('dummy', 'flow', '2026-11-04', '2026-11-04')")
        connection.execute(%q(INSERT INTO easy_flow_versions (flow_id, number, definition, changes_captured, status, public_code, created_at) SELECT id, 1, '{"slug":"demo"}', '[]', 'live', 'one', '2026-11-04' FROM easy_flow_definitions))
        begin
          migrations.migrate
        rescue StandardError
          nil
        end
        puts connection.table_exists?(:easy_flow_versions)
      end
    RUBY

    test "after a host app upgrades and runs its migrations, the old flow versions table is gone" do
      output, = Open3.capture2e(RbConfig.ruby, "-e", UPGRADE, chdir: Engine.root.to_s)

      assert_equal "false", output.strip.lines.last.strip
    end

    test "a flow version not yet in lineage's versions table keeps the old table in place" do
      output, = Open3.capture2e(RbConfig.ruby, "-e", LEFT_BEHIND, chdir: Engine.root.to_s)

      assert_equal "true", output.strip.lines.last.strip
    end
  end
end
