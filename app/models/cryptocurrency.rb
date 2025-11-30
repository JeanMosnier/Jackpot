# frozen_string_literal: true

class Cryptocurrency < ApplicationRecord
  has_many :price_snapshots, dependent: :destroy
  has_many :cryptocurrencies_exchanges, dependent: :destroy
  has_many :exchanges, through: :cryptocurrencies_exchanges
  validates :cg_id, presence: true
  validates :cg_id, uniqueness: true

  def percent_change_last_two(vs_currency: 'usd')
    last_two = price_snapshots
               .where(currency: vs_currency)
               .order(fetched_at: :desc)
               .limit(2)
    return nil unless last_two.size == 2

    new_price = last_two.first.price.to_f
    old_price = last_two.second.price.to_f
    ((new_price - old_price) / old_price) * 100.0
  end

  def self.percent_changes_for_all(vs_currency: 'usd', batch_size: 1000)
    results = {}
    find_in_batches(batch_size: batch_size) do |group|
      # Pré‐charger les snapshots pour éviter N+1
      group.each do |crypto|
        change = crypto.percent_change_last_two(vs_currency: vs_currency)
        results[crypto.cg_id] = change
      end
    end
    results
  end

  def last_snapshot(vs_currency: 'usd')
    price_snapshots.where(currency: vs_currency).order(fetched_at: :desc).first
  end

  def stop_loss_price
    snapshot = last_snapshot
    return nil unless snapshot && last_price_change_percentage

    pct = last_price_change_percentage.to_f
    price = snapshot.price.to_f

    if pct >= 0
      # évolution positive
      if pct < 2.0 && pct >= 1.5
        # entre 1.5% et < 2%
        price * (1 - 0.02)   # -2%
      elsif pct >= 2.0
        price * (1 - 0.03)   # -3%
      else
        # moins que 1.5%, pas de SL défini ?
        nil
      end
    elsif pct > -2.0 && pct <= -1.5
      # évolution négative
      price * (1 + 0.02)
    elsif pct <= -2.0
      price * (1 + 0.03) # +3%
    else
      nil
    end
  end

  # Calcul du take profit selon tes règles
  def take_profit_price
    snapshot = last_snapshot
    return nil unless snapshot && last_price_change_percentage

    pct = last_price_change_percentage.to_f
    price = snapshot.price.to_f

    if pct >= 0
      # évolution positive
      if pct < 2.0 && pct >= 1.5
        price * (1 + 0.03)  # +3%
      elsif pct >= 2.0
        price * (1 + 0.05)  # +5%
      else
        nil
      end
    elsif pct > -2.0 && pct <= -1.5
      # évolution négative
      price * (1 - 0.03)
    elsif pct <= -2.0
      price * (1 - 0.05) # -5%
    else
      nil
    end
  end
end
