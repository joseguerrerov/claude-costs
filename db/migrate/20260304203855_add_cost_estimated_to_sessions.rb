class AddCostEstimatedToSessions < ActiveRecord::Migration[8.0]
  def change
    add_column :sessions, :cost_estimated, :boolean, default: true
  end
end
