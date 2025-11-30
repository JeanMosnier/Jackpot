class SyncTopCryptocurrenciesJob < ApplicationJob
  queue_as :default

  require 'net/http'
  require 'uri'
  require 'json'

  def perform
    api_key = ENV['COINGECKO_API_KEY']
    raise 'CoinGecko API key not set' unless api_key.present?

    base_url = 'https://api.coingecko.com/api/v3/coins/markets'
    vs_currency = 'usd'
    order       = 'market_cap_desc'
    limit       = 500
    per_page    = 250 # maximum selon docs
    pages       = (limit.to_f / per_page).ceil

    all_coins = []

    (1..pages).each do |page|
      uri = URI(base_url)
      params = {
        vs_currency: vs_currency,
        order: order,
        per_page: per_page,
        page: page,
        sparkline: false
      }
      uri.query = URI.encode_www_form(params)

      http = Net::HTTP.new(uri.host, uri.port)
      http.use_ssl = (uri.scheme == 'https')
      request = Net::HTTP::Get.new(uri)
      request['x-cg-pro-api-key'] = api_key

      response = http.request(request)
      unless response.is_a?(Net::HTTPSuccess)
        Rails.logger.error("CoinGecko API Error: #{response.code} – #{response.body}")
        break
      end

      coins_page = JSON.parse(response.body)
      all_coins.concat(coins_page)
    end

    # Garantir qu'on ne prend que les 300 premiers
    coins_to_save = all_coins.first(limit)

    coins_to_save.each do |coin_data|
      crypto = Cryptocurrency.find_or_initialize_by(cg_id: coin_data['id'])
      crypto.symbol = coin_data['symbol']
      crypto.name   = coin_data['name']
      crypto.save! if crypto.changed?
    end
  end
end
