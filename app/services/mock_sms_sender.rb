class MockSmsSender
  class << self
    def call(notification:, idempotency_key:)
      provider_message_id = "mock_#{notification.id}_#{SecureRandom.hex(8)}"
      redis_key = "#{Sms::Provider::MOCK_IDEMPOTENCY_KEY_PREFIX}#{idempotency_key}"
      created = Sidekiq.redis do |redis|
        redis.set(redis_key, provider_message_id, "nx", "ex", Sms::Provider::IDEMPOTENCY_TTL_SECONDS)
      end

      remember(redis_key)
      return SmsProvider::Result.new(provider_message_id:, duplicate?: false) if created

      existing_message_id = Sidekiq.redis { |redis| redis.get(redis_key) }
      SmsProvider::Result.new(provider_message_id: existing_message_id, duplicate?: true)
    end

    def reset!
      keys = delivery_mutex.synchronize { @keys&.dup || [] }
      Sidekiq.redis { |redis| keys.each { |key| redis.del(key) } } if keys.any?
      delivery_mutex.synchronize { @keys = [] }
    end

    private

    def remember(key)
      delivery_mutex.synchronize { (@keys ||= []) << key }
    end

    def delivery_mutex
      @delivery_mutex ||= Mutex.new
    end
  end
end
