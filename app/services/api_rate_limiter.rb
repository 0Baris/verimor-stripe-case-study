class ApiRateLimiter
  Result = Data.define(:allowed?, :limit, :remaining, :retry_after)

  PUBLIC_CALLBACK = RateLimit::Policy::PUBLIC_CALLBACK
  REGISTRATION = RateLimit::Policy::REGISTRATION
  SESSION_LOGIN = RateLimit::Policy::SESSION_LOGIN
  BUSINESS = RateLimit::Policy::BUSINESS
  STRIPE_UI = RateLimit::Policy::STRIPE_UI

  LUA_SCRIPT = <<~LUA.freeze
    local count = redis.call("INCR", KEYS[1])
    if count == 1 then
      redis.call("EXPIRE", KEYS[1], ARGV[1])
    end
    return { count, redis.call("TTL", KEYS[1]) }
  LUA

  def self.consume(scope:, discriminator:, policy:)
    new(scope:, discriminator:, policy:).consume
  end

  def self.reset!
    keys = mutex.synchronize { @keys&.dup || [] }
    Sidekiq.redis { |redis| keys.each { |key| redis.del(key) } } if keys.any?
    mutex.synchronize { @keys = [] }
  end

  def self.remember(key)
    mutex.synchronize { (@keys ||= []) << key }
  end

  def self.mutex
    @mutex ||= Mutex.new
  end

  def initialize(scope:, discriminator:, policy:)
    @scope = scope
    @discriminator = Digest::SHA256.hexdigest(discriminator.to_s)
    @policy = policy
  end

  def consume
    count, ttl = Sidekiq.redis do |redis|
      redis.call("EVAL", LUA_SCRIPT, 1, redis_key, @policy.fetch(:period).to_i)
    end.map(&:to_i)
    self.class.remember(redis_key)

    Result.new(
      allowed?: count <= @policy.fetch(:limit),
      limit: @policy.fetch(:limit),
      remaining: [ @policy.fetch(:limit) - count, 0 ].max,
      retry_after: [ ttl, 1 ].max,
    )
  rescue RedisClient::Error => error
    report_redis_failure(error)
    Result.new(allowed?: true, limit: @policy.fetch(:limit), remaining: nil, retry_after: nil)
  end

  private

  def redis_key
    "rate_limit:#{@scope}:#{@discriminator}"
  end

  def report_redis_failure(error)
    return if Rails.env.test? || ENV["SENTRY_DSN"].blank?

    Sentry.capture_exception(error)
  end
end
