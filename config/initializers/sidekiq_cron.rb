# frozen_string_literal: true

require 'sidekiq/cron/job'

schedule = {
  'fetch_crypto_prices' => {
    'cron' => '*/15 * * * *', # toutes les 15 minutes
    'class' => 'FetchCryptoPricesJob',
    'queue' => 'default' # adapte le nom de queue si nécessaire
  }
}

Sidekiq::Cron::Job.load_from_hash(schedule)
