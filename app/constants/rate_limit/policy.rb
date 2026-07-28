module RateLimit
  module Policy
    PUBLIC_CALLBACK = { limit: 60, period: 1.minute }.freeze
    REGISTRATION = { limit: 5, period: 1.minute }.freeze
    SESSION_LOGIN = { limit: 10, period: 1.minute }.freeze
    BUSINESS = { limit: 60, period: 1.minute }.freeze
    STRIPE_UI = { limit: 10, period: 1.minute }.freeze
  end
end
