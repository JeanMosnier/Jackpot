class CryptocurrenciesExchange < ApplicationRecord
  belongs_to :cryptocurrency
  belongs_to :exchange

  validates :cryptocurrency_id, :exchange_id, presence: true
  validates :exchange_id, uniqueness: { scope: :cryptocurrency_id }
end
