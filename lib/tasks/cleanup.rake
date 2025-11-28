# frozen_string_literal: true

namespace :db do
  desc 'Supprime toutes les données de cryptocurrencies et price_snapshots'
  task hard_cleanup: :environment do
    # supprime tous les snapshots
    n1 = Position.delete_all
    puts "Deleted #{n1} positions"

    n2 = Player.delete_all
    puts "Deleted #{n2} player(s)"

    n3 = PriceSnapshot.delete_all
    puts "Deleted #{n3} price_snapshots"

    # supprime toutes les cryptos
    n4 = CryptocurrenciesExchange.delete_all
    puts "Deleted #{n4} joint table"

    n5 = Exchange.delete_all
    puts "Deleted #{n5} exchanges"

    n6 = Cryptocurrency.delete_all
    puts "Deleted #{n6} cryptocurrencies"
  end
end
