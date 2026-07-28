redis_url = ENV.fetch("REDIS_URL")

Sidekiq.transactional_push! unless Rails.env.test?

Sidekiq.configure_server do |config|
  config.redis = { url: redis_url }
  config.on(:startup) { CreditRetrySweepJob.ensure_scheduled }
end

Sidekiq.configure_client do |config|
  config.redis = { url: redis_url }
end
