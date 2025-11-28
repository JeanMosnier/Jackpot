class AddIsShirtToPositions < ActiveRecord::Migration[7.1]
  def change
    add_column :positions, :is_short, :boolean, null: false, default: false
    add_index  :positions, :is_short
  end
end
