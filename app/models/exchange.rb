class Exchange < ApplicationRecord
  has_many :cryptocurrencies_exchanges, dependent: :destroy
  has_many :cryptocurrencies, through: :cryptocurrencies_exchanges

  validates :name, presence: true, uniqueness: true
end
