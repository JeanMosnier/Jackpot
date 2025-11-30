# frozen_string_literal: true

class CryptocurrenciesController < ApplicationController
  def dashboard
    @timestamp = Time.current
    @cryptos = Cryptocurrency
               .where('last_price_change_percentage >= ? OR last_price_change_percentage <= ?', 0.5, -0.5)
               .order(last_price_change_percentage: :desc)
  end
end
