# frozen_string_literal: true

class CreateCryptocurrencies < ActiveRecord::Migration[7.1]
  def change
    create_table :cryptocurrencies do |t|
      t.string :cg_id
      t.string :symbol
      t.string :name

      t.timestamps
    end
  end
end
