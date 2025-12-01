# app/jobs/player_trading_job.rb
class PlayerTradingJob < ApplicationJob
  queue_as :default

  MAX_RUNS = 72
  TARGET_TO_OPEN = 4
  POOL_SIZE = 10

  def perform
    player = Player.first
    return unless player

    # On lit le JobCounter géré par FetchCryptoPricesJob (on n'incrémente pas ici)
    counter = JobCounter.find_or_create_by!(name: 'fetch_prices')
    is_final_run = counter.count.present? && counter.count >= MAX_RUNS

    Rails.logger.info("PlayerTradingJob: starting for player id=#{player.id}, balance=#{player.balance} (fetch_prices.count=#{counter.count}, is_final_run=#{is_final_run})")

    opened = 0

    # --- Opening logic (Option B) ---
    # IMPORTANT: Ne pas ouvrir de nouvelles positions si on est en final_run
    unless is_final_run
      pool = Cryptocurrency
        .where("ABS(last_price_change_percentage) >= ?", 0.5)
        .order(Arel.sql("ABS(last_price_change_percentage) DESC"))
        .limit(POOL_SIZE)

      Rails.logger.debug("Pool of cryptos considered: #{pool.map { |c| "#{c.cg_id}(#{c.last_price_change_percentage})" }.join(', ')}")

      pool.each do |crypto|
        break if opened >= TARGET_TO_OPEN

        snapshot = crypto.last_snapshot
        unless snapshot
          Rails.logger.warn("No snapshot for #{crypto.cg_id}, skipping")
          next
        end

        entry_price = snapshot.price.to_d
        amount_usd  = 500.0.to_d
        is_short    = compute_is_short(crypto, snapshot)

        Rails.logger.info("Considering open: #{crypto.cg_id} entry=#{entry_price} amount=#{amount_usd} is_short=#{is_short}")

        # --- NOUVEAU CHECK: s'assurer qu'on a bien des SL/TP calculables ---
        begin
          sltp = crypto.class.calculate_sl_tp_from(price: entry_price, pct: crypto.last_price_change_percentage.to_f)
        rescue => e
          Rails.logger.warn("Failed to calculate SL/TP for #{crypto.cg_id}: #{e.class} #{e.message}")
          sltp = nil
        end

        unless sltp && sltp[:stop_loss] && sltp[:take_profit]
          Rails.logger.info("Skipping open for #{crypto.cg_id}: no SL/TP applicable (pct=#{crypto.last_price_change_percentage.inspect})")
          next
        end

        begin
          player.with_lock do
            if player.respond_to?(:trading_paused) && player.trading_paused
              Rails.logger.info("Skipping open: trading paused for player=#{player.id}")
              next
            end

            if player.balance.to_d < amount_usd
              Rails.logger.warn("Insufficient balance for player=#{player.id}: balance=#{player.balance}, required=#{amount_usd}")
              next
            end

            if player.positions.where(cryptocurrency_id: crypto.id, closed_at: nil).exists?
              Rails.logger.debug("Skipping open: already has open position for #{crypto.cg_id} player=#{player.id}")
              next
            end

            position = player.positions.build(
              cryptocurrency: crypto,
              entry_price: entry_price,
              opened_at: Time.current,
              amount_usd: amount_usd,
              is_short: is_short
            )

            if position.respond_to?(:set_sl_tp)
              begin
                position.set_sl_tp(entry_price, crypto.last_price_change_percentage.to_f)
              rescue => e
                Rails.logger.warn("set_sl_tp failed for #{crypto.cg_id}: #{e.class} #{e.message}")
              end
            end

            # Si, pour une raison, set_sl_tp n'a pas rempli les champs (double sécurité),
            # on refuse d'ouvrir la position.
            if position.stop_loss_price.blank? || position.take_profit_price.blank?
              Rails.logger.info("Aborting create: position for #{crypto.cg_id} would be created without SL/TP")
              next
            end

            begin
              position.save!
            rescue ActiveRecord::RecordNotUnique => e
              Rails.logger.warn("Position NOT created — unique constraint violated for player=#{player.id} crypto=#{crypto.cg_id}: #{e.class} #{e.message}")
              next
            end

            player.update!(
              balance: player.balance.to_d - amount_usd,
              invested: player.invested.to_d + amount_usd
            )

            opened += 1
            Rails.logger.info("Position opened id=#{position.id} crypto=#{crypto.cg_id} new_balance=#{player.balance} invested=#{player.invested} opened_count=#{opened}")
          end
        rescue ActiveRecord::RecordInvalid => e
          Rails.logger.error("Position NOT created for #{crypto.cg_id}: #{e.record.errors.full_messages.join(', ')}")
          next
        rescue => e
          Rails.logger.error("Unexpected error creating position for #{crypto.cg_id}: #{e.class} #{e.message}\n#{e.backtrace.first(8).join("\n")}")
          next
        end
      end


      Rails.logger.info("Opened #{opened} positions (target #{TARGET_TO_OPEN})")
    else
      Rails.logger.info("Final run detected — skipping opening phase.")
    end

    # --- Closing logic ---
    player.positions.where(closed_at: nil).find_each do |position|
      snapshot = position.cryptocurrency.last_snapshot
      if snapshot.nil?
        Rails.logger.warn("No snapshot for #{position.cryptocurrency&.cg_id} pos=#{position.id}")
        if is_final_run
          attempt_force_close(position, fallback_price: position.entry_price, reason: "final_run_no_snapshot")
        end
        next
      end

      current_price = snapshot.price.to_f

      if is_final_run
        attempt_force_close(position, exit_price: current_price, reason: "final_run")
        next
      end

      exit_reason = position.check_exit(current_price) if position.respond_to?(:check_exit)

      if exit_reason
        begin
          position.with_lock do
            next if position.closed_at.present?
            # On suppose que position.close! acceptera la signature existante dans ton modèle.
            # Ici on essaye d'appeler close! "typicalement" avec keyword exit_price et exit_reason
            # mais attempt_force_close est la routine robuste qui gère la signature exact si nécessaire.
            position.close!(exit_price: current_price, exit_reason: exit_reason) rescue begin
              # fallback vers tentative intelligente si signature différente
              attempt_force_close(position, exit_price: current_price, reason: exit_reason)
            end
          end
          Rails.logger.info("Position id=#{position.id} closed reason=#{exit_reason} price=#{current_price}")
        rescue => e
          Rails.logger.error("Failed to close position=#{position.id}: #{e.class} #{e.message}")
        end
      else
        Rails.logger.debug("No exit for pos=#{position.id} at price=#{current_price}")
      end
    end

    Rails.logger.info("PlayerTradingJob: finished")
  end

  private

  # Tentative robuste d'appel à position.close! en respectant la signature réelle.
  def attempt_force_close(position, exit_price: nil, fallback_price: nil, reason: "forced")
    exit_price ||= fallback_price
    return unless exit_price

    begin
      position.with_lock do
        next if position.closed_at.present?

        close_method = position.method(:close!)
        params = close_method.parameters # array like [[:req, :exit_price], [:key, :reason]]

        # Construire args positionnels et keyword arguments selon la signature
        positional_args = []
        keyword_args = {}

        # Si la méthode attend au moins un positional (req/opt), on passe exit_price en premier positional
        if params.any? { |type, _name| [:req, :opt].include?(type) }
          positional_args << exit_price
        end

        # Si la méthode accepte une seconde positional, on fournit reason en deuxième positional
        pos_count = params.count { |type, _| [:req, :opt].include?(type) }
        if pos_count >= 2
          positional_args << reason
        end

        # Pour les keyword params (type :key or :keyreq), détecter le nom attendu
        params.each do |type, name|
          next unless [:key, :keyreq].include?(type)
          if name == :reason || name == :exit_reason || name == :exitPrice || name == :exit_price
            # prefer :reason then :exit_reason etc.
            keyword_args[name] = reason
          elsif name == :exit_price || name == :price
            keyword_args[name] = exit_price
          end
        end

        # Appel flexible : positional + keyword if present
        if positional_args.any? && keyword_args.any?
          close_method.call(*positional_args, **keyword_args)
        elsif positional_args.any?
          close_method.call(*positional_args)
        elsif keyword_args.any?
          close_method.call(**keyword_args)
        else
          # no args expected
          close_method.call
        end
      end

      Rails.logger.info("Force-closed position id=#{position.id} reason=#{reason} price=#{exit_price}")
    rescue => e
      Rails.logger.error("Failed to force-close position=#{position.id}: #{e.class} #{e.message}\n#{e.backtrace.first(8).join("\n")}")
    end
  end

  # Renvoie true si short, false si long (fallback false)
  def compute_is_short(crypto, latest_snapshot = nil)
    if crypto.last_price_change_percentage?
      begin
        return crypto.last_price_change_percentage.to_d < 0
      rescue
        Rails.logger.warn("Invalid last_price_change_percentage for #{crypto.cg_id}: #{crypto.last_price_change_percentage.inspect}")
      end
    end

    snaps = crypto.price_snapshots.order(fetched_at: :desc).limit(2).pluck(:price, :fetched_at)
    if snaps.size >= 2
      latest_price = snaps[0][0].to_d
      prev_price   = snaps[1][0].to_d
      if prev_price > 0
        change = (latest_price - prev_price) / prev_price
        return change < 0
      end
    end

    false
  end
end
