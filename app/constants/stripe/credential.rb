module Stripe
  module Credential
    RESTRICTED_API_KEY_SCOPE = "restricted_api_key"
    RESTRICTED_API_KEY_PATTERN = /\Ark_(?:test|live)_[A-Za-z0-9]+\z/
    WEBHOOK_SECRET_PATTERN = /\Awhsec_[A-Za-z0-9]+\z/
    SIGNATURE_HEADER = "Stripe-Signature"
    MAX_WEBHOOK_PAYLOAD_BYTES = 1.megabyte
  end
end
