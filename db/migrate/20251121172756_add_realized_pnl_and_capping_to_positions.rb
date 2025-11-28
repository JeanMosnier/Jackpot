class AddRealizedPnlAndCappingToPositions < ActiveRecord::Migration[6.1]
  def change
    add_column :positions, :realized_pnl_usd, :decimal, precision: 20, scale: 2
    add_column :positions, :pnl_was_capped, :boolean, null: false, default: false
    add_column :positions, :pnl_capped_amount, :decimal, precision: 20, scale: 2

    add_index :positions, :pnl_was_capped
  end
end
