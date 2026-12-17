# This file is auto-generated from the current state of the database. Instead
# of editing this file, please use the migrations feature of Active Record to
# incrementally modify your database, and then regenerate this schema definition.
#
# This file is the source Rails uses to define your schema when running `bin/rails
# db:schema:load`. When creating a new database, `bin/rails db:schema:load` tends to
# be faster and is potentially less error prone than running all of your
# migrations from scratch. Old migrations may fail to apply correctly if those
# migrations use external dependencies or application code.
#
# It's strongly recommended that you check this file into your version control system.

ActiveRecord::Schema[8.1].define(version: 2026_12_17_183410) do
  create_table "customers", force: :cascade do |t|
    t.string "name"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
  end

  create_table "easy_flow_definitions", force: :cascade do |t|
    t.string "slug"
    t.string "title"
    t.string "start_label"
    t.string "status", default: "active", null: false
    t.string "persists", default: "unsaved", null: false
    t.json "document"
    t.integer "definition_cursor"
    t.json "changes_since_version"
    t.json "undo_history"
    t.json "undone_changes"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "host", null: false
    t.string "owner_type"
    t.integer "owner_id"
    t.string "public_code", null: false
    t.index ["host", "owner_type", "owner_id", "slug"], name: "index_easy_flow_definitions_on_host_owner_and_slug", unique: true, where: "owner_id IS NOT NULL"
    t.index ["host", "slug"], name: "index_easy_flow_definitions_on_host_and_slug", unique: true, where: "owner_id IS NULL"
    t.index ["public_code"], name: "index_easy_flow_definitions_on_public_code", unique: true
  end

  create_table "easy_flow_runs", force: :cascade do |t|
    t.integer "flow_id", null: false
    t.integer "definition_version_id", null: false
    t.string "owner_type"
    t.integer "owner_id"
    t.json "recorded"
    t.string "label"
    t.string "status"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.integer "parent_run_id"
    t.string "parent_step"
    t.string "public_code", null: false
    t.boolean "steps_kept", default: false, null: false
    t.json "step_summary"
    t.string "next_step_key"
    t.json "ready_step_keys"
    t.boolean "ended_at_end", default: false, null: false
    t.string "loop_stopped_at"
    t.json "ending_output"
    t.json "ending_mark"
    t.index ["definition_version_id"], name: "index_easy_flow_runs_on_definition_version_id"
    t.index ["flow_id"], name: "index_easy_flow_runs_on_flow_id"
    t.index ["owner_type", "owner_id"], name: "index_easy_flow_runs_on_owner"
    t.index ["parent_run_id"], name: "index_easy_flow_runs_on_parent_run_id"
    t.index ["public_code"], name: "index_easy_flow_runs_on_public_code", unique: true
  end

  create_table "easy_flow_step_records", force: :cascade do |t|
    t.integer "run_id", null: false
    t.string "key", null: false
    t.string "step", null: false
    t.integer "position", null: false
    t.json "outputs"
    t.json "inputs"
    t.integer "run_count", default: 0, null: false
    t.integer "visit_run_count"
    t.boolean "ahead", default: false, null: false
    t.datetime "completed_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["run_id", "key"], name: "index_easy_flow_step_records_on_run_id_and_key", unique: true
    t.index ["run_id", "position"], name: "index_easy_flow_step_records_on_run_id_and_position"
    t.index ["run_id", "step"], name: "index_easy_flow_step_records_on_run_id_and_step"
  end

  create_table "lineage_versions", force: :cascade do |t|
    t.string "record_type", null: false
    t.integer "record_id", null: false
    t.string "account_type"
    t.integer "account_id"
    t.string "public_code", null: false
    t.integer "number", null: false
    t.integer "started_from_number"
    t.json "document", default: {}, null: false
    t.integer "shape", default: 1, null: false
    t.string "status", default: "draft", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_type", "account_id"], name: "index_lineage_versions_on_account"
    t.index ["public_code"], name: "index_lineage_versions_on_public_code", unique: true
    t.index ["record_id"], name: "index_lineage_versions_on_one_live_easy_flow_definition", unique: true, where: "status = 'live' AND record_type = 'EasyFlow::Definition'"
    t.index ["record_type", "record_id", "number"], name: "index_lineage_versions_on_record_type_and_record_id_and_number", unique: true
    t.index ["record_type", "record_id"], name: "index_lineage_versions_on_record"
  end

  add_foreign_key "easy_flow_runs", "easy_flow_definitions", column: "flow_id"
  add_foreign_key "easy_flow_runs", "easy_flow_runs", column: "parent_run_id"
  add_foreign_key "easy_flow_runs", "lineage_versions", column: "definition_version_id"
  add_foreign_key "easy_flow_step_records", "easy_flow_runs", column: "run_id"
end
