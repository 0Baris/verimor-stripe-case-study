module SmsProvider
  class TemporaryError < StandardError; end
  class RateLimitedError < TemporaryError; end
  class PermanentError < StandardError; end

  Result = Struct.new(:provider_message_id, :duplicate?, keyword_init: true)

  def self.timeout_seconds
    [ ENV.fetch("SMS_PROVIDER_TIMEOUT_SECONDS", Sms::Provider::DEFAULT_TIMEOUT_SECONDS).to_i, 1 ].max
  end
end
