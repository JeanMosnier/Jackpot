class CreateExchanges < ActiveRecord::Migration[7.1]
  def change
    create_table :exchanges do |t|
      t.string :name, null: false
      t.string :slug # optionnel, identifiant normalisé (ex: "binance")
      t.string :source, null: false, default: "coingecko" # facultatif
      t.timestamps
    end

    add_index :exchanges, :name, unique: true
    add_index :exchanges, :slug, unique: true
  end
end
