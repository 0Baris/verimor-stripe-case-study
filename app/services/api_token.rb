class ApiToken
  class ConfigurationError < StandardError; end

  class << self
    def validate_configuration!
      secret
      true
    end

    def issue(business)
      now = Time.current
      JWT.encode(
        {
          sub: business.public_id,
          iss: Auth::ApiToken::ISSUER,
          aud: Auth::ApiToken::AUDIENCE,
          iat: now.to_i,
          exp: (now + Auth::ApiToken::TTL).to_i,
        },
        secret,
        Auth::ApiToken::ALGORITHM,
      )
    end

    def authenticate(token)
      payload, = JWT.decode(
        token,
        secret,
        true,
        algorithm: Auth::ApiToken::ALGORITHM,
        iss: Auth::ApiToken::ISSUER,
        verify_iss: true,
        aud: Auth::ApiToken::AUDIENCE,
        verify_aud: true,
      )

      BusinessRepository.find_by_public_id(payload.fetch("sub"))
    rescue JWT::DecodeError, KeyError
      nil
    end

    private

    def secret
      ENV["JWT_SECRET"].presence ||
        Rails.application.credentials.jwt_secret.presence ||
        raise(ConfigurationError, "JWT_SECRET must be configured")
    end
  end
end
