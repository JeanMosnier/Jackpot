class CreateCryptocurrenciesExchanges < ActiveRecord::Migration[7.1]
  def change
    create_table :cryptocurrencies_exchanges do |t|
      t.bigint :cryptocurrency_id, null: false
      t.bigint :exchange_id, null: false
      t.string :market_pair # optionnel : "BTC/USDT"
      t.timestamps
    end

    add_index :cryptocurrencies_exchanges, [:cryptocurrency_id, :exchange_id], unique: true, name: "idx_crypto_exchange_unique"
    add_foreign_key :cryptocurrencies_exchanges, :cryptocurrencies
    add_foreign_key :cryptocurrencies_exchanges, :exchanges
  end
end
