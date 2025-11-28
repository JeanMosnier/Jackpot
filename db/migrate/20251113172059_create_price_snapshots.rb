# frozen_string_literal: true

class CreatePriceSnapshots < ActiveRecord::Migration[7.1]
  def change
    create_table :price_snapshots do |t|
      t.references :cryptocurrency, null: false, foreign_key: true
      t.decimal :price, precision: 20, scale: 10, null: false
      t.string :currency
      t.datetime :fetched_at
      t.boolean :initial

      t.timestamps
    end
  end
end
