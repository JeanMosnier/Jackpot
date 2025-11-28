# frozen_string_literal: true

class CryptocurrenciesController < ApplicationController
  def dashboard
    @timestamp = Time.current
    @cryptos = Cryptocurrency
               .where('last_15m_change_percentage >= ? OR last_15m_change_percentage <= ?', 1.5, -1.5)
               .order(last_15m_change_percentage: :desc)
  end
end
