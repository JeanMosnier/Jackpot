# lib/tasks/cron_reset.rake
namespace :cron do
  desc "Reset FetchCryptoPricesJob to run every 5 minutes"
  task reset_fetch_prices: :environment do
    require 'sidekiq/cron/job'

    job_name = "fetch_crypto_prices_every_5min"

    # Supprimer les jobs existants portant ce nom ou l'ancien
    old_names = ["fetch_crypto_prices", job_name]
    old_names.each do |name|
      if job = Sidekiq::Cron::Job.find(name)
        job.destroy
        puts "Destroyed existing Sidekiq-Cron job with name: #{name}"
      end
    end

    # Créer le nouveau job
    created = Sidekiq::Cron::Job.create(
      name: job_name,
      cron: '*/5 * * * *',
      class: 'FetchCryptoPricesJob',
      queue: 'default'
    )
    if created
      puts "Created new Sidekiq-Cron job '#{job_name}' with cron '*/5 * * * *'."
    else
      puts "Failed to create new Sidekiq-Cron job — check configuration."
    end
  end
end
