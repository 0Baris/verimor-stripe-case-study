class ApplicationController < ActionController::API
  before_action :authenticate_business!
  before_action :enforce_rate_limit!

  rescue_from DomainException, with: :render_domain_exception
  rescue_from ActionController::ParameterMissing, with: :render_missing_parameter
  rescue_from ActiveRecord::RecordInvalid, with: :render_record_invalid
  rescue_from ActiveRecord::RecordNotFound do
    render_domain_exception(Notifications::Errors.not_found)
  end

  private

  def authenticate_business!
    raise Auth::Errors.invalid_token unless doorkeeper_token&.acceptable?(Doorkeeper.config.default_scopes.to_a)

    doorkeeper_authorize!
    return if performed?

    @current_business = doorkeeper_token.application.business

    return if @current_business

    raise Auth::Errors.invalid_token
  end

  def current_business
    @current_business
  end

  def rate_limit_policy
    current_business ? ApiRateLimiter::BUSINESS : ApiRateLimiter::PUBLIC_CALLBACK
  end

  def rate_limit_scope
    current_business ? "business" : "public"
  end

  def rate_limit_discriminator
    current_business ? current_business.public_id : request.remote_ip
  end

  def enforce_rate_limit!
    result = ApiRateLimiter.consume(
      scope: rate_limit_scope,
      discriminator: rate_limit_discriminator,
      policy: rate_limit_policy,
    )
    return if result.allowed?

    response.set_header("Retry-After", result.retry_after.to_s)
    response.set_header("RateLimit-Limit", result.limit.to_s)
    response.set_header("RateLimit-Remaining", "0")
    response.set_header("RateLimit-Reset", (Time.current.to_i + result.retry_after).to_s)
    raise RateLimit::Errors.exceeded
  end

  def render_domain_exception(exception)
    render json: {
      error: {
        code: exception.code,
        message: exception.message,
        details: exception.details
      }
    }, status: exception.status
  end

  def render_missing_parameter(exception)
    render_domain_exception(
      Auth::Errors.invalid_request(details: { parameter: exception.param })
    )
  end

  def render_record_invalid(exception)
    render_domain_exception(
      Notifications::Errors.validation_error(details: exception.record.errors.to_hash)
    )
  end
end
