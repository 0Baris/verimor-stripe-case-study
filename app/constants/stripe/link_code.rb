module Stripe
  module LinkCode
    LENGTH = 6
    FORMAT = /\A\d{6}\z/
    TTL = 10.minutes
    MAX_GENERATION_ATTEMPTS = 10
  end
end
