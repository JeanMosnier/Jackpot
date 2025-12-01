# lib/tasks/crypto_check.rake
namespace :crypto do
  desc "Check all cryptos: log last_price_change_percentage, stop_loss_price, take_profit_price, last snapshot price"
  task check_sl_tp: :environment do
    puts "=== Crypto SL/TP check — #{Time.current} ==="

    # Utiliser find_each plutôt que all.each pour éviter de charger tout en mémoire si beaucoup de cryptos :contentReference[oaicite:0]{index=0}
    Cryptocurrency.find_each do |crypto|
      pct = crypto.last_price_change_percentage
      sl  = crypto.stop_loss_price
      tp  = crypto.take_profit_price
      snapshot = crypto.last_snapshot

      snapshot_price = snapshot&.price

      # Affiche un résumé pour chaque crypto
      puts "#{crypto.id} | #{crypto.name} (#{crypto.symbol}): pct=#{pct.inspect}, price_snapshot=#{snapshot_price.inspect}, SL=#{sl.inspect}, TP=#{tp.inspect}"
    end

    puts "=== End of check ==="
  end
end
