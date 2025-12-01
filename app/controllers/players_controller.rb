# app/controllers/players_controller.rb
# frozen_string_literal: true

class PlayersController < ApplicationController
  before_action :set_player_for_portfolio, only: %i[portfolio portfolio_positions]

  # ============================
  #         PORTFOLIO
  # ============================
  def portfolio
    # Player déjà chargé par set_player_for_portfolio
    @open_positions = @player.positions.where(closed_at: nil).includes(:cryptocurrency)

    @closed_positions = @player.positions
                             .where.not(closed_at: nil)
                             .includes(:cryptocurrency)
                             .map do |pos|
      # Ajoute un label dynamique (Long/Short)
      pos.define_singleton_method(:direction_label) { pos.short? ? "Short" : "Long" } rescue nil
      pos
    end

    # =============================
    #   Calcul ancien total PnL
    # =============================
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

    # =====================================
    #  Nouveau calcul : total realized_pnl_usd
    # =====================================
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

    # =============================
    #         WIN RATE
    # =============================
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
            rescue
              pos.respond_to?(:realized_pnl) ? (pos.realized_pnl(pos.exit_price) || 0).to_d : 0.to_d
            end
          elsif pos.respond_to?(:realized_pnl)
            (pos.realized_pnl(pos.exit_price) || 0).to_d
          else
            0.to_d
          end

        wins += 1 if pnl_usd > 0
      rescue => e
        Rails.logger.warn("portfolio: error computing pnl for win rate pos=#{pos.id}: #{e.class} #{e.message}")
      end
    end

    @closed_wins  = wins
    @closed_total = total
    @win_rate     = total > 0 ? ((wins.to_f / total) * 100).round(2) : nil
  end

  # ============================
  #   PARTIAL POUR STIMULUS
  # ============================
  def portfolio_positions
    begin
      # Controle d'accès tolérant l'absence de current_user comme avant
      if defined?(current_user) && current_user
        unless current_user.admin? || current_user == @player
          head :forbidden and return
        end
      end

      # --- Open positions (pour le tableau principal) ---
      @open_positions = @player.positions
                              .where(closed_at: nil)
                              .includes(:cryptocurrency)
                              .order(opened_at: :desc)

      # --- Closed positions + métriques (reproduit la logique de `portfolio`) ---
      @closed_positions = @player.positions
                                .where.not(closed_at: nil)
                                .includes(:cryptocurrency)
                                .order(closed_at: :desc)
                                .map do |pos|
        pos.define_singleton_method(:direction_label) { pos.short? ? "Short" : "Long" } rescue nil
        pos
      end

      # total PnL (fallback logic comme dans portfolio)
      closed_positions_total_pnl = @closed_positions.sum do |pos|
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
          Rails.logger.warn("portfolio_positions: error computing closed_positions_total_pnl for pos=#{pos.id}: #{e.class} #{e.message}")
          0.to_d
        end
      end

      # total realized_pnl_usd (preferred)
      closed_positions_total_realized_pnl_usd = @closed_positions.sum do |pos|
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
          Rails.logger.warn("portfolio_positions: error computing closed_positions_total_realized_pnl_usd for pos=#{pos.id}: #{e.class} #{e.message}")
          0.to_d
        end
      end

      # win rate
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
              rescue
                pos.respond_to?(:realized_pnl) ? (pos.realized_pnl(pos.exit_price) || 0).to_d : 0.to_d
              end
            elsif pos.respond_to?(:realized_pnl)
              (pos.realized_pnl(pos.exit_price) || 0).to_d
            else
              0.to_d
            end

          wins += 1 if pnl_usd > 0
        rescue => e
          Rails.logger.warn("portfolio_positions: error computing pnl for win rate for pos=#{pos.id}: #{e.class} #{e.message}")
        end
      end

      closed_wins = wins
      closed_total = total
      win_rate = total > 0 ? ((wins.to_f / total) * 100).round(2) : nil

      # Rendre le partial en passant explicitement toutes les locals nécessaires
      render partial: "players/positions_table",
            locals: {
              open_positions: @open_positions,
              closed_positions: @closed_positions,
              closed_positions_total_pnl: closed_positions_total_pnl,
              closed_positions_total_realized_pnl_usd: closed_positions_total_realized_pnl_usd,
              win_rate: win_rate,
              closed_wins: closed_wins,
              closed_total: closed_total,
              player: @player
            }
    rescue => e
      Rails.logger.error("portfolio_positions ERROR: #{e.class} #{e.message}\n#{e.backtrace.join("\n")}")
      if Rails.env.development?
        render plain: "Error in portfolio_positions: #{e.class} #{e.message}\n\n#{e.backtrace.first(20).join("\n")}", status: :internal_server_error
      else
        head :internal_server_error
      end
    end
  end


  # ============================
  #     PRIVATE HELPERS
  # ============================
  private

  def set_player_for_portfolio
    @player =
      if params[:id].present?
        Player.find(params[:id])
      else
        Player.first_or_create!(balance: 10500.0, invested: 0.0)
      end
  end
end
