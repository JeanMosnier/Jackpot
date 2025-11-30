class RenameLast15mChangePercentageInCryptocurrencies < ActiveRecord::Migration[7.1]
  def change
    rename_column :cryptocurrencies, :last_15m_change_percentage, :last_price_change_percentage
  end
end
