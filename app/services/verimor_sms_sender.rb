class VerimorSmsSender
  def self.call(notification:, idempotency_key:)
    MockSmsSender.call(notification:, idempotency_key:)
  end
end
