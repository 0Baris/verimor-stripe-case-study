module Portal
  class SessionsController < WebApplicationController
    skip_before_action :require_business_session!

    def new
    end

    def create
      return render_rate_limited if login_rate_limited?

      business = BusinessAuthenticator.call(**login_params.to_h.symbolize_keys)

      reset_session
      session[:business_id] = business.id
      redirect_to root_path
    rescue DomainException
      flash.now[:alert] = Portal::Copy::FLASH.fetch(:LOGIN_INVALID)
      render :new, status: :unprocessable_entity
    end

    def destroy
      reset_session
      redirect_to login_path, notice: Portal::Copy::FLASH.fetch(:LOGGED_OUT)
    end

    private

    def login_params
      params.permit(:email, :password)
    end

    def login_rate_limited?
      result = ApiRateLimiter.consume(
        scope: RateLimit::Scope::SESSION_LOGIN,
        discriminator: request.remote_ip,
        policy: ApiRateLimiter::SESSION_LOGIN,
      )
      return false if result.allowed?

      @rate_limit_result = result
      true
    end

    def render_rate_limited
      response.set_header("Retry-After", @rate_limit_result.retry_after.to_s)
      flash.now[:alert] = Portal::Copy::FLASH.fetch(:LOGIN_RATE_LIMITED)
      render :new, status: :too_many_requests
    end
  end
end
