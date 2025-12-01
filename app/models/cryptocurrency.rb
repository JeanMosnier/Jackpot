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
      if pct < 1.0 && pct >= 0.5
        price * (1 - 0.03)
      elsif pct >= 1.0 && pct < 3.0
        price * (1 - 0.05)
      else
        nil
      end
    elsif pct > -1.0 && pct <= -0.5
      # évolution négative
      price * (1 + 0.02)
    elsif pct <= -1.0 && pct > -3.0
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
      if pct < 1.0 && pct >= 0.5
        price * (1 + 0.03)
      elsif pct >= 1.0 && pct < 3.0
        price * (1 + 0.05)
      else
        nil
      end
    elsif pct > -1.0 && pct <= -0.5
      # évolution négative
      price * (1 - 0.02)
    elsif pct <= -1.0 && pct > -3.0
      price * (1 - 0.03)
    else
      nil
    end
  end

  # Interface attendue par Position#set_sl_tp
  # Usage: Cryptocurrency.calculate_sl_tp_from(price: <Numeric>, pct: <Numeric>)
  # Retourne nil ou { stop_loss: BigDecimal, take_profit: BigDecimal }
  def self.calculate_sl_tp_from(price:, pct:)
    return nil if price.nil? || pct.nil?

    pct = pct.to_f
    price = price.to_f
    return nil if price.zero?

    stop_loss = nil
    take_profit = nil

    if pct >= 0
      # évolution positive
      if pct < 1.0 && pct >= 0.5
        stop_loss  = price * (1 - 0.03)
        take_profit = price * (1 + 0.03)
      elsif pct >= 1.0 && pct < 3.0
        stop_loss  = price * (1 - 0.05)
        take_profit = price * (1 + 0.05)
      else
        return nil
      end
    elsif pct > -1.0 && pct <= -0.5
      # évolution négative (modérée)
      stop_loss  = price * (1 + 0.02)
      take_profit = price * (1 - 0.02)
    elsif pct <= -1.0 && pct > -3.0
      stop_loss  = price * (1 + 0.03)
      take_profit = price * (1 - 0.03)
    else
      return nil
    end

    # Renvoie en BigDecimal pour précision monétaire
    {
      stop_loss: BigDecimal(stop_loss.to_s),
      take_profit: BigDecimal(take_profit.to_s)
    }
  end
end
