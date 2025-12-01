# frozen_string_literal: true
class Position < ApplicationRecord
  belongs_to :player
  belongs_to :cryptocurrency

  validates :entry_price, :amount_usd, presence: true

  # --- Direction helpers ---
  def short?
    return read_attribute("is_short") if has_attribute?("is_short") && !read_attribute("is_short").nil?
    false
  end

  def long?
    !short?
  end

  # --- SL / TP setup ---
  # Délègue la logique SL/TP au modèle Cryptocurrency pour éviter duplication.
  # entry_price: Numeric, pct_change: Numeric
  def set_sl_tp(entry_price, pct_change)
    pct = pct_change.to_f
    price = entry_price.to_f
    return if price.zero?

    abs_pct = pct.abs
    # bornes spécifiques de ton code d'origine
    return if abs_pct < 0.5
    return if abs_pct >= 3.0

    # Appel à la méthode centrale du modèle Cryptocurrency (single source of truth)
    # On s'attend à: { stop_loss: ..., take_profit: ... } ou nil
    result = cryptocurrency.class.calculate_sl_tp_from(price: price, pct: pct)
    return unless result && result[:stop_loss] && result[:take_profit]

    stop_long = result[:stop_loss].to_f
    tp_long   = result[:take_profit].to_f

    if long?
      # Pour long, on applique directement
      self.stop_loss_price   = stop_long
      self.take_profit_price = tp_long
    else
      # Pour short, on dérive les deltas à partir des valeurs long puis on applique le mirror
      sl_delta = derive_delta_from_long(price, stop_long)
      tp_delta = derive_delta_from_long(price, tp_long)

      # Mirror comportement short : SL = price * (1 + sl_delta), TP = price * (1 - tp_delta)
      self.stop_loss_price   = price * (1 + sl_delta)
      self.take_profit_price = price * (1 - tp_delta)
    end
  end

  # --- Check exit ---
  # Retourne la raison symbolique si on ferme (:stop_loss, :take_profit, :time_expired), sinon nil.
  def check_exit(current_price)
    return if closed_at.present?

    current = current_price.to_f

    # stop loss
    if stop_loss_price.present?
      if (long? && current <= stop_loss_price) || (!long? && current >= stop_loss_price)
        close!(current, reason: :stop_loss)
        return :stop_loss
      end
    end

    # take profit
    if take_profit_price.present?
      if (long? && current >= take_profit_price) || (!long? && current <= take_profit_price)
        close!(current, reason: :take_profit)
        return :take_profit
      end
    end

    # time expired (20 minutes)
    if opened_at <= 20.minutes.ago
      close!(current, reason: :time_expired)
      return :time_expired
    end

    nil
  end

  # --- Close & PnL ---
  # close!(exit_price, reason: nil)
  # reason: :stop_loss, :take_profit, :time_expired, nil
  def close!(exit_price, reason: nil)
    exit = exit_price.to_d
    entry = entry_price.to_d
    amt   = amount_usd.to_d

    # Enregistrer exit price & closed_at (audit) avant calculs/updates atomiques
    update!(exit_price: exit, closed_at: Time.current)

    # PnL brut
    raw_pnl = realized_pnl(exit)

    # Calcul des caps (max_loss / max_gain)
    max_loss = compute_max_loss(entry, amt)
    max_gain = compute_max_gain(entry, amt)

    # Appliquer caps
    applied_pnl, capped, capped_amount = apply_caps(raw_pnl, max_loss, max_gain)

    # Enregistrer champs d'audit si présents
    write_audit_fields(applied_pnl, capped, capped_amount)

    # Mise à jour atomique du Player (balance + applied_pnl, invested - amt, invested >= 0)
    Player.where(id: player.id).update_all([
      "balance = balance + ? + ?, invested = CASE WHEN invested - ? < 0 THEN 0 ELSE invested - ? END, updated_at = ?",
      applied_pnl, amt, amt, amt, Time.current
    ])
    player.reload

    Rails.logger.info(
      "Position##{id} closed (reason=#{reason}): raw_pnl=#{raw_pnl.to_f}, applied_pnl=#{applied_pnl.to_f}, " \
      "amt=#{amt.to_f}, player_id=#{player.id}, new_balance=#{player.balance}, new_invested=#{player.invested}"
    )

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

  private

  # Dérive un delta absolu (>=0) à partir d'une valeur "long" calculée :
  # delta = |(price - price_long) / price|
  def derive_delta_from_long(price, price_long)
    return 0.0 if price.to_f.zero?
    delta = (price.to_f - price_long.to_f) / price.to_f
    delta.abs
  end

  # Calcule le montant max de perte (USD) en fonction du stop_loss_price
  def compute_max_loss(entry, amt)
    return nil unless stop_loss_price.present? && entry > 0

    stop = stop_loss_price.to_d
    sl_delta = long? ? ((entry - stop) / entry).abs : ((stop - entry) / entry).abs
    sl_delta = [[sl_delta, 0.to_d].max, 1.to_d].min
    amt * sl_delta
  end

  # Calcule le montant max de gain (USD) en fonction du take_profit_price
  def compute_max_gain(entry, amt)
    return nil unless take_profit_price.present? && entry > 0

    tp = take_profit_price.to_d
    tp_delta = long? ? ((tp - entry) / entry).abs : ((entry - tp) / entry).abs
    tp_delta = [[tp_delta, 0.to_d].max, 1.to_d].min
    amt * tp_delta
  end

  # Applique les caps aux raw_pnl et renvoie applied_pnl, capped(bool), capped_amount(abs value)
  def apply_caps(raw_pnl, max_loss, max_gain)
    applied = raw_pnl
    capped = false
    capped_amount = 0.to_d

    if raw_pnl < 0 && max_loss
      capped_loss = -max_loss
      if raw_pnl < capped_loss
        applied = capped_loss
        capped = true
        capped_amount = (raw_pnl - applied).abs
      end
    end

    if raw_pnl > 0 && max_gain
      if raw_pnl > max_gain
        applied = max_gain
        capped = true
        capped_amount = (raw_pnl - applied).abs
      end
    end

    [applied, capped, capped_amount]
  end

  # Sauvegarde non-breaking des champs d'audit si présents sur le modèle
  def write_audit_fields(applied_pnl, capped, capped_amount)
    if has_attribute?("realized_pnl_usd")
      write_attribute(:realized_pnl_usd, applied_pnl)
    end
    if has_attribute?("pnl_was_capped")
      write_attribute(:pnl_was_capped, capped)
    end
    if has_attribute?("pnl_capped_amount") && capped_amount > 0
      write_attribute(:pnl_capped_amount, capped_amount)
    end

    if has_attribute?("realized_pnl_usd") || has_attribute?("pnl_was_capped") || has_attribute?("pnl_capped_amount")
      save!
    end
  end
end
