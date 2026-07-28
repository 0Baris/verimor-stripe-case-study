class SmsSenderFactory
  def self.call(notification:, idempotency_key:)
    VerimorSmsSender.call(notification:, idempotency_key:)
  end
end
