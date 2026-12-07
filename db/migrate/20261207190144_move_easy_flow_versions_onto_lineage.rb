class MoveEasyFlowVersionsOntoLineage < ActiveRecord::Migration[8.1]
  class OldVersion < ActiveRecord::Base
    self.table_name = "easy_flow_versions"
  end

  class NewVersion < ActiveRecord::Base
    self.table_name = "lineage_versions"
  end

  class Run < ActiveRecord::Base
    self.table_name = "easy_flow_runs"
  end

  def up
    remove_foreign_key :easy_flow_runs, :easy_flow_versions, column: :definition_version_id
    [ OldVersion, NewVersion, Run ].each(&:reset_column_information)
    moved = OldVersion.order(:id).to_h { |old| [ old.id, move(old).id ] }
    Run.where.not(definition_version_id: nil).pluck(:id, :definition_version_id).each do |run_id, old_id|
      Run.where(id: run_id).update_all(definition_version_id: moved.fetch(old_id))
    end
    add_foreign_key :easy_flow_runs, :lineage_versions, column: :definition_version_id
    add_index :lineage_versions, :record_id, unique: true, where: "status = 'live' AND record_type = 'EasyFlow::Definition'", name: "index_lineage_versions_on_one_live_easy_flow_definition"
  end

  def down
    raise ActiveRecord::IrreversibleMigration
  end

  private

  def move(old)
    NewVersion.create!(record_type: "EasyFlow::Definition", record_id: old.flow_id, public_code: old.public_code, number: old.number,
      document: { "definition" => old.definition, "changes" => old.changes_captured.to_a }, shape: 1, status: old.status,
      created_at: old.created_at, updated_at: old.created_at)
  end
end
