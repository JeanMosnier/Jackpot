# frozen_string_literal: true

class CreatePlayers < ActiveRecord::Migration[7.1]
  def change
    create_table :players do |t|
      t.decimal :balance, precision: 20, scale: 2, null: false, default: 10_500
      t.decimal :invested, precision: 20, scale: 2, null: false, default: 0

      t.timestamps
    end
  end
end
