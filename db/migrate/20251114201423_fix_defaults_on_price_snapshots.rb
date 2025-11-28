# frozen_string_literal: true

class FixDefaultsOnPriceSnapshots < ActiveRecord::Migration[7.1]
  def change
    # Mettre à jour les valeurs existantes si nécessaire
    PriceSnapshot.where(currency: nil).update_all(currency: 'usd')
    PriceSnapshot.where(initial: nil).update_all(initial: false)

    # Modifier les colonnes pour les nouveaux enregistrements
    change_column_default :price_snapshots, :currency, from: nil, to: 'usd'
    change_column_null    :price_snapshots, :currency, false

    change_column_default :price_snapshots, :initial, from: nil, to: false
    change_column_null    :price_snapshots, :initial, false
  end
end
