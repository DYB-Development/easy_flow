# This migration comes from lineage_engine (originally 20261203224123)
class CreateLineageVersions < ActiveRecord::Migration[8.1]
  def change
    create_table :lineage_versions do |t|
      t.references :record, polymorphic: true, null: false
      t.references :account, polymorphic: true
      t.string :public_code, null: false
      t.integer :number, null: false
      t.integer :started_from_number
      t.json :document, null: false, default: {}
      t.integer :shape, null: false, default: 1
      t.string :status, null: false, default: "draft"
      t.timestamps
    end
    add_index :lineage_versions, [ :record_type, :record_id, :number ], unique: true
    add_index :lineage_versions, :public_code, unique: true
  end
end
