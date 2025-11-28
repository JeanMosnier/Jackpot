# frozen_string_literal: true

class CreatePositions < ActiveRecord::Migration[7.1]
  def change
    create_table :positions do |t|
      t.references :player, null: false, foreign_key: true
      t.references :cryptocurrency, null: false, foreign_key: true
      t.decimal :entry_price, precision: 20, scale: 10, null: false
      t.datetime :opened_at, null: false
      t.decimal :amount_usd, precision: 20, scale: 2, null: false
      t.decimal :stop_loss_price, precision: 20, scale: 10
      t.decimal :take_profit_price, precision: 20, scale: 10
      t.datetime :closed_at
      t.decimal :exit_price, precision: 20, scale: 10

      t.timestamps
    end
  end
end
