class CreateSessions < ActiveRecord::Migration[8.0]
  def change
    create_table :sessions do |t|
      t.string :session_id, null: false
      t.string :repository, null: false
      t.string :branch
      t.decimal :cost_usd, precision: 10, scale: 6, default: 0
      t.integer :input_tokens, default: 0
      t.integer :output_tokens, default: 0
      t.integer :cache_read_tokens, default: 0
      t.integer :cache_creation_tokens, default: 0
      t.string :model
      t.integer :duration_seconds
      t.datetime :started_at

      t.timestamps
    end

    add_index :sessions, :session_id, unique: true
    add_index :sessions, :repository
    add_index :sessions, [:repository, :started_at]
  end
end
