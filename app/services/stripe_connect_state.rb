class StripeConnectState
  PURPOSE = :stripe_connect

  def self.generate(business_id:)
    verifier.generate({ business_id: }, purpose: PURPOSE, expires_in: 15.minutes)
  end

  def self.business_id(state)
    payload = verifier.verified(state, purpose: PURPOSE)
    payload&.with_indifferent_access&.[](:business_id)
  end

  def self.verifier
    Rails.application.message_verifier("stripe-connect-state")
  end
  private_class_method :verifier
end
