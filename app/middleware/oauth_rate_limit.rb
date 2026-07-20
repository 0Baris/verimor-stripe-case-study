class OauthRateLimit
  TOKEN_PATH = "/api/v1/oauth/token".freeze

  def initialize(app)
    @app = app
  end

  def call(env)
    return @app.call(env) unless token_request?(env)

    result = ApiRateLimiter.consume(
      scope: "oauth_token",
      discriminator: ActionDispatch::Request.new(env).remote_ip,
      policy: ApiRateLimiter::TOKEN,
    )
    return @app.call(env) if result.allowed?

    rate_limited_response(result)
  end

  private

  def token_request?(env)
    env["REQUEST_METHOD"] == "POST" && env["PATH_INFO"] == TOKEN_PATH
  end

  def rate_limited_response(result)
    exception = RateLimit::Errors.exceeded
    body = { error: { code: exception.code, message: exception.message, details: exception.details } }.to_json
    [
      429,
      {
        "Content-Type" => "application/json",
        "Content-Length" => body.bytesize.to_s,
        "Retry-After" => result.retry_after.to_s,
        "RateLimit-Limit" => result.limit.to_s,
        "RateLimit-Remaining" => "0",
        "RateLimit-Reset" => (Time.now.to_i + result.retry_after).to_s,
      },
      [ body ],
    ]
  end
end
