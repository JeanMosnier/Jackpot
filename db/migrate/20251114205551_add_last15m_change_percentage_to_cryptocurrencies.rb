# frozen_string_literal: true

class AddLast15mChangePercentageToCryptocurrencies < ActiveRecord::Migration[7.1]
  def change
    add_column :cryptocurrencies, :last_15m_change_percentage,
               :decimal, precision: 8, scale: 4, default: 0.0, null: false
  end
end
