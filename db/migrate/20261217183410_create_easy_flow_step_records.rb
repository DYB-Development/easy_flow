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

    checked do
      add_column :easy_flow_runs, :steps_kept, :boolean, null: false, default: false
      add_column :easy_flow_runs, :step_summary, :json
      add_column :easy_flow_runs, :next_step_key, :string
      add_column :easy_flow_runs, :ready_step_keys, :json
      add_column :easy_flow_runs, :ended_at_end, :boolean, null: false, default: false
      add_column :easy_flow_runs, :loop_stopped_at, :string
      add_column :easy_flow_runs, :ending_output, :json
      add_column :easy_flow_runs, :ending_mark, :json
    end
  end

  private

  def checked(&columns)
    respond_to?(:safety_assured) ? safety_assured(&columns) : columns.call
  end
end
