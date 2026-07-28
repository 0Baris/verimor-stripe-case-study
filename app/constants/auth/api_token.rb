module Auth
  module ApiToken
    ALGORITHM = "HS256"
    ISSUER = "verimor-stripe-cs"
    AUDIENCE = "verimor-api"
    TTL = 2.hours
  end
end
