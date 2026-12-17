class CreateEasyFlowStepRecords < ActiveRecord::Migration[8.1]
  def change
    create_table :easy_flow_step_records do |t|
      t.references :run, null: false, index: false, foreign_key: { to_table: :easy_flow_runs }
      t.string :key, null: false
      t.string :step, null: false
      t.integer :position, null: false
      t.json :outputs
      t.json :inputs
      t.integer :run_count, null: false, default: 0
      t.integer :visit_run_count
      t.boolean :ahead, null: false, default: false
      t.datetime :completed_at
      t.timestamps
      t.index [ :run_id, :key ], unique: true
      t.index [ :run_id, :position ]
      t.index [ :run_id, :step ]
    end

    change_table :easy_flow_runs, bulk: true do |t|
      t.boolean :steps_kept, null: false, default: false
      t.json :step_summary
      t.string :next_step_key
      t.json :ready_step_keys
      t.boolean :ended_at_end, null: false, default: false
      t.string :loop_stopped_at
      t.json :ending_output
      t.json :ending_mark
    end
  end
end
