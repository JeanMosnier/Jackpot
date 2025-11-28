# frozen_string_literal: true

require 'test_helper'

class CryptocurrenciesControllerTest < ActionDispatch::IntegrationTest
  test 'should get dashboard' do
    get cryptocurrencies_dashboard_url
    assert_response :success
  end
end
