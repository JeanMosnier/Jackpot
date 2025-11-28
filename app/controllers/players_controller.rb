# app/controllers/players_controller.rb
# frozen_string_literal: true

class PlayersController < ApplicationController
  def portfolio
    @player = Player.first_or_create!(balance: 10500.0, invested: 0.0)

    @open_positions = @player.positions.where(closed_at: nil).includes(:cryptocurrency)

    @closed_positions = @player.positions
                             .where.not(closed_at: nil)
                             .includes(:cryptocurrency)
                             .map do |pos|
      # conserve ton comportement existant : ajoute direction_label si possible
      pos.define_singleton_method(:direction_label) { pos.short? ? "Short" : "Long" } rescue nil
      pos
    end

    # Total PnL (existant) — somme calculée comme auparavant (applied logic)
    @closed_positions_total_pnl = @closed_positions.sum do |pos|
      begin
        if pos.respond_to?(:realized_pnl)
          (pos.realized_pnl(pos.exit_price) || 0).to_d
        else
          entry = pos.entry_price.to_d
          exit  = pos.exit_price.to_d
          amt   = pos.amount_usd.to_d
          next 0.to_d if entry.zero?
          if pos.respond_to?(:short?) ? pos.short? : pos["is_short"]
            ((entry - exit) / entry) * amt
          else
            ((exit - entry) / entry) * amt
          end
        end
      rescue => e
        Rails.logger.warn("portfolio: error computing closed_positions_total_pnl for pos=#{pos.id}: #{e.class} #{e.message}")
        0.to_d
      end
    end

    # Nouveau : total à partir de realized_pnl_usd si présent,
    # fallback sur applied_pnl_for_exit(pos.exit_price) ou realized_pnl(pos.exit_price)
    @closed_positions_total_realized_pnl_usd = @closed_positions.sum do |pos|
      begin
        if pos.respond_to?(:realized_pnl_usd) && pos.realized_pnl_usd.present?
          pos.realized_pnl_usd.to_d
        elsif pos.respond_to?(:applied_pnl_for_exit)
          (pos.applied_pnl_for_exit(pos.exit_price) || 0).to_d
        elsif pos.respond_to?(:realized_pnl)
          (pos.realized_pnl(pos.exit_price) || 0).to_d
        else
          0.to_d
        end
      rescue => e
        Rails.logger.warn("portfolio: error computing closed_positions_total_realized_pnl_usd for pos=#{pos.id}: #{e.class} #{e.message}")
        0.to_d
      end
    end

    # --- Nouveau : calcul du win rate basé sur les pnls résolus ---
    wins = 0
    total = @closed_positions.size

    @closed_positions.each do |pos|
      begin
        pnl_usd =
          if pos.respond_to?(:realized_pnl_usd) && pos.realized_pnl_usd.present?
            pos.realized_pnl_usd.to_d
          elsif pos.respond_to?(:applied_pnl_for_exit)
            begin
              (pos.applied_pnl_for_exit(pos.exit_price) || 0).to_d
            rescue => _e
              pos.respond_to?(:realized_pnl) ? (pos.realized_pnl(pos.exit_price) || 0).to_d : 0.to_d
            end
          elsif pos.respond_to?(:realized_pnl)
            (pos.realized_pnl(pos.exit_price) || 0).to_d
          else
            0.to_d
          end

        wins += 1 if pnl_usd > 0
      rescue => e
        Rails.logger.warn("portfolio: error computing pnl for win rate for pos=#{pos.id}: #{e.class} #{e.message}")
        # en cas d'erreur, on n'incrémente pas wins
      end
    end

    @closed_wins = wins
    @closed_total = total
    @win_rate = total > 0 ? ((wins.to_f / total) * 100).round(2) : nil
  end
end

