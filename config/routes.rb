# frozen_string_literal: true

Rails.application.routes.draw do
  get 'cryptocurrencies/dashboard', to: 'cryptocurrencies#dashboard', as: :cryptocurrencies_dashboard
  get 'cryptocurrencies/dashboard_table', to: 'cryptocurrencies#dashboard_table', as: :dashboard_table_cryptocurrencies
  get 'portfolio', to: 'players#portfolio', as: :portfolio
  get 'portfolio/positions', to: 'players#portfolio_positions', as: :portfolio_positions

  # Define your application routes per the DSL in https://guides.rubyonrails.org/routing.html

  # Reveal health status on /up that returns 200 if the app boots with no exceptions, otherwise 500.
  # Can be used by load balancers and uptime monitors to verify that the app is live.
  get 'up' => 'rails/health#show', as: :rails_health_check

  # Defines the root path route ("/")
  # root "posts#index"
end
