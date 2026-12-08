class DropEasyFlowVersions < ActiveRecord::Migration[8.1]
  class OldVersion < ActiveRecord::Base
    self.table_name = "easy_flow_versions"
  end

  class NewVersion < ActiveRecord::Base
    self.table_name = "lineage_versions"
  end

  def up
    return unless table_exists?(:easy_flow_versions)

    raise "#{left_behind.size} flow versions are not in lineage's versions table yet, so easy_flow_versions is kept" if left_behind.any?

    drop_table :easy_flow_versions
  end

  def down
    raise ActiveRecord::IrreversibleMigration
  end

  private

  def left_behind
    @left_behind ||= OldVersion.pluck(:flow_id, :number).reject do |flow_id, number|
      NewVersion.exists?(record_type: "EasyFlow::Definition", record_id: flow_id, number: number)
    end
  end
end
