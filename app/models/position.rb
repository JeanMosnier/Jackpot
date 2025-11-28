# app/models/position.rb
class Position < ApplicationRecord
  belongs_to :player
  belongs_to :cryptocurrency

  validates :entry_price, :amount_usd, presence: true

  # --- Helpers direction ---
  def short?
    return read_attribute("is_short") if has_attribute?("is_short") && !read_attribute("is_short").nil?
    false
  end

  def long?
    !short?
  end

  # --- SL / TP logic ---
  # pct_change en pourcentage (ex: 1.5)
  def set_sl_tp(entry_price, pct_change)
    pct = pct_change.to_f
    price = entry_price.to_f
    return if price.zero?

    abs_pct = pct.abs

    return if abs_pct < 1.5

    if abs_pct >= 4.0
      sl_delta = 0.03
      tp_delta = 0.05
    elsif abs_pct >= 2.0
      sl_delta = 0.02
      tp_delta = 0.03
    else
      # 1.5 <= abs_pct < 2.0
      if pct >= 0
        sl_delta = 0.015
        tp_delta = 0.02
      else
        sl_delta = 0.01
        tp_delta = 0.015
      end
    end

    if long?
      self.stop_loss_price   = price * (1 - sl_delta)
      self.take_profit_price = price * (1 + tp_delta)
    else
      self.stop_loss_price   = price * (1 + sl_delta)
      self.take_profit_price = price * (1 - tp_delta)
    end
  end

  # --- Check exit ---
  # Maintenant on passe une raison symbolique à close! pour permettre le capping si stop_loss
  def check_exit(current_price)
    return if closed_at.present?
    current = current_price.to_f

    if stop_loss_price.present?
      if long?
        if current <= stop_loss_price
          close!(current, reason: :stop_loss)
          return :stop_loss
        end
      else
        if current >= stop_loss_price
          close!(current, reason: :stop_loss)
          return :stop_loss
        end
      end
    end

    if take_profit_price.present?
      if long?
        if current >= take_profit_price
          close!(current, reason: :take_profit)
          return :take_profit
        end
      else
        if current <= take_profit_price
          close!(current, reason: :take_profit)
          return :take_profit
        end
      end
    end

    if opened_at <= 1.hour.ago
      close!(current, reason: :time_expired)
      return :time_expired
    end

    nil
  end

  # --- Close & PnL ---
  # close!(exit_price, reason: nil)
  # reason: :stop_loss, :take_profit, :time_expired, nil
  # app/models/position.rb

# app/models/position.rb
def close!(exit_price, reason: nil)
  exit = exit_price.to_d
  entry = entry_price.to_d
  amt   = amount_usd.to_d

  # enregistrer exit price & time (audit) avant l'opération atomique
  update!(exit_price: exit, closed_at: Time.current)

  # calcule raw_pnl et applied_pnl (toujours calculer les caps comme précédemment)
  raw_pnl = realized_pnl(exit)

  # compute caps (max_loss / max_gain) - copie de ta logique de capping
  max_loss = nil
  max_gain = nil

  if stop_loss_price.present? && entry > 0
    stop = stop_loss_price.to_d
    sl_delta = long? ? ((entry - stop) / entry).abs : ((stop - entry) / entry).abs
    sl_delta = [[sl_delta, 0.to_d].max, 1.to_d].min
    max_loss = amt * sl_delta
  end

  if take_profit_price.present? && entry > 0
    tp = take_profit_price.to_d
    tp_delta = long? ? ((tp - entry) / entry).abs : ((entry - tp) / entry).abs
    tp_delta = [[tp_delta, 0.to_d].max, 1.to_d].min
    max_gain = amt * tp_delta
  end

  applied_pnl = raw_pnl
  capped = false
  capped_amount = 0.to_d

  if raw_pnl < 0 && max_loss
    capped_loss = -max_loss
    if raw_pnl < capped_loss
      applied_pnl = capped_loss
      capped = true
      capped_amount = (raw_pnl - applied_pnl).abs
    end
  end

  if raw_pnl > 0 && max_gain
    if raw_pnl > max_gain
      applied_pnl = max_gain
      capped = true
      capped_amount = (raw_pnl - applied_pnl).abs
    end
  end

  # write audit fields if present (non-breaking)
  if has_attribute?("realized_pnl_usd")
    write_attribute(:realized_pnl_usd, applied_pnl)
  end
  if has_attribute?("pnl_was_capped")
    write_attribute(:pnl_was_capped, capped)
  end
  if has_attribute?("pnl_capped_amount") && capped_amount > 0
    write_attribute(:pnl_capped_amount, capped_amount)
  end
  save! if has_attribute?("realized_pnl_usd") || has_attribute?("pnl_was_capped") || has_attribute?("pnl_capped_amount")

  # --- Mise à jour atomique au niveau SQL pour éviter races/rollback partiels ---
  # On applique: balance = balance + applied_pnl, invested = invested - amt
  # Utilise update_all pour exécuter une seule requête SQL atomique.
 # atomically apply pnl and decrement invested but don't let invested go below 0 (SQLite-safe)
  Player.where(id: player.id).update_all([
    "balance = balance + ? + ?, invested = CASE WHEN invested - ? < 0 THEN 0 ELSE invested - ? END, updated_at = ?",
    applied_pnl, amt, amt, amt, Time.current
  ])
  player.reload

  Rails.logger.info("Position##{id} closed: applied_pnl=#{applied_pnl.to_f}, amt=#{amt.to_f}, player_id=#{player.id}, new_balance=#{player.balance}, new_invested=#{player.invested}")

  applied_pnl
end


  # realize pnl based on exit price (USD)
  def realized_pnl(exit_price)
    exit = exit_price.to_d
    entry = entry_price.to_d
    amt   = amount_usd.to_d
    return 0.to_d if entry.zero?

    if long?
      ((exit - entry) / entry) * amt
    else
      ((entry - exit) / entry) * amt
    end
  end
end
