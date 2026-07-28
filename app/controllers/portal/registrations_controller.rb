module Portal
  class RegistrationsController < WebApplicationController
    skip_before_action :require_business_session!

    def new
    end

    def create
      @registration_attributes = registration_params.to_h.symbolize_keys.except(:password, :password_confirmation)
      result = PortalRegistration.call(registration_params.to_h.symbolize_keys)

      reset_session
      session[:business_id] = result.business.id
      redirect_to root_path, notice: Portal::Copy::FLASH.fetch(:REGISTRATION_SUCCESS)
    rescue DomainException => error
      @registration_attributes ||= registration_params.to_h.symbolize_keys.except(:password, :password_confirmation)
      flash.now[:alert] = error.message
      render :new, status: error.status
    end

    private

    def registration_params
      params.permit(:name, :email, :password, :sms_sender_name)
    end
  end
end
