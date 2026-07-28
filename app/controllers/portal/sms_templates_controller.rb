module Portal
  class SmsTemplatesController < WebApplicationController
    def edit
      @templates = Sms::Template::EVENT_TYPES.each_key.to_h do |event_type|
        [ event_type, SmsTemplateRepository.find_by_event_type(business: current_business, event_type:) ]
      end
    end

    def update
      SmsTemplatesBulkUpsert.call(
        business: current_business,
        sender: params.require(:sender),
        templates: template_params,
      )
      redirect_to sms_template_path, notice: Portal::Copy::FLASH.fetch(:SMS_TEMPLATE_SAVED)
    rescue DomainException => error
      @templates = Sms::Template::EVENT_TYPES.each_key.to_h do |event_type|
        [ event_type, SmsTemplateRepository.find_by_event_type(business: current_business, event_type:) ]
      end
      flash.now[:alert] = error.message
      render :edit, status: :unprocessable_content
    end

    private

    def template_params
      return {
        Sms::Template::PAYMENT_SUCCEEDED.to_s => {
          message: params.require(:message),
          active: true,
        },
      } if params[:templates].blank?

      unless params[:templates].respond_to?(:each_pair)
        raise Sms::Errors.validation_error
      end

      params[:templates].each_pair.with_object({}) do |(event_type, values), result|
        raise Sms::Errors.validation_error unless values.respond_to?(:permit)

        result[event_type.to_s] = values.permit(:message, :active).to_h.symbolize_keys
      end
    end
  end
end
