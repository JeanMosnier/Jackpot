# frozen_string_literal: true

namespace :job_counter do
  desc 'Reset the fetch_prices counter to zero'
  task reset_fetch_prices: :environment do
    counter = JobCounter.find_or_create_by(name: 'fetch_prices')
    counter.update!(count: 0)
    puts "JobCounter 'fetch_prices' has been reset to 0"
  end
end
