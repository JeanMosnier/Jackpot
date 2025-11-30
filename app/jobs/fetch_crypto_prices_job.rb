# frozen_string_literal: true

class FetchCryptoPricesJob < ApplicationJob
  queue_as :default

  require 'net/http'
  require 'uri'
  require 'json'

  def perform
    counter = JobCounter.find_or_create_by!(name: 'fetch_prices')
    counter.count ||= 0
    return if counter.count >= 72

    api_key = ENV['COINGECKO_API_KEY']
    raise 'CoinGecko API key not set' unless api_key.present?

    crypto_ids = Cryptocurrency.pluck(:cg_id)
    Rails.logger.info("Starting FetchCryptoPricesJob for #{crypto_ids.size} cryptos")

    crypto_ids.each_slice(100).with_index(1) do |batch_ids, idx|
      uri    = URI('https://api.coingecko.com/api/v3/coins/markets')
      params = {
        vs_currency: 'usd',
        ids: batch_ids.join(','),
        order: 'market_cap_desc',
        per_page: batch_ids.size,
        page: 1,
        sparkline: false
      }
      uri.query = URI.encode_www_form(params)

      http = Net::HTTP.new(uri.host, uri.port)
      http.use_ssl = (uri.scheme == 'https')
      request = Net::HTTP::Get.new(uri)
      request['x-cg-demo-api-key'] = api_key

      response = http.request(request)
      unless response.is_a?(Net::HTTPSuccess)
        Rails.logger.error("CoinGecko API Error batch #{idx}: #{response.code} – #{response.body}")
        next
      end

      coins = JSON.parse(response.body)
      Rails.logger.info("Batch #{idx}: fetched #{coins.size} coins")

      coins.each do |coin_data|
        crypto = Cryptocurrency.find_by(cg_id: coin_data['id'])
        next unless crypto

        # création du snapshot
        PriceSnapshot.create!(
          cryptocurrency: crypto,
          price: coin_data['current_price'],
          currency: 'usd',
          fetched_at: Time.current
        )

        # calcul de la variation et mise à jour du champ
        last_two = crypto.price_snapshots.order(fetched_at: :desc).limit(2)
        next unless last_two.size == 2

        new_price = last_two.first.price.to_f
        old_price = last_two.second.price.to_f
        change_pct = ((new_price - old_price) / old_price) * 100.0
        crypto.update!(last_price_change_percentage: change_pct)
      end
    end

    counter.increment!(:count)
    Rails.logger.info('FetchCryptoPricesJob done.')
    PlayerTradingJob.perform_later
    Rails.logger.info('Triggered PlayerTradingJob after fetching prices')
  end
end
