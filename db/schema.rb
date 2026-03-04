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

ActiveRecord::Schema[8.0].define(version: 2026_03_04_203855) do
  create_table "sessions", force: :cascade do |t|
    t.string "session_id", null: false
    t.string "repository", null: false
    t.string "branch"
    t.decimal "cost_usd", precision: 10, scale: 6, default: "0.0"
    t.integer "input_tokens", default: 0
    t.integer "output_tokens", default: 0
    t.integer "cache_read_tokens", default: 0
    t.integer "cache_creation_tokens", default: 0
    t.string "model"
    t.integer "duration_seconds"
    t.datetime "started_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "billing_type", default: "unknown"
    t.boolean "cost_estimated", default: true
    t.index ["repository", "started_at"], name: "index_sessions_on_repository_and_started_at"
    t.index ["repository"], name: "index_sessions_on_repository"
    t.index ["session_id"], name: "index_sessions_on_session_id", unique: true
  end
end
