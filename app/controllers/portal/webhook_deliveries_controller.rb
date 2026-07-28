module Portal
  class WebhookDeliveriesController < WebApplicationController
    def index
      load_index_data
    end

    def update_templates
      SmsTemplatesBulkUpsert.call(
        business: current_business,
        sender: params.require(:sender),
        templates: template_params,
      )
      redirect_to webhooks_path, notice: Portal::Copy::FLASH.fetch(:WEBHOOK_TEMPLATES_SAVED)
    rescue DomainException => error
      load_index_data
      flash.now[:alert] = error.message
      render :index, status: :unprocessable_content
    end

    def show
      @connection = StripeConnectionRepository.for_business(current_business)
      @delivery = StripeWebhookDeliveryRepository.find_for_connection!(@connection, params[:id])

      @payload_summary = sanitized_payload(@delivery.raw_payload)
    end

    private

    def load_index_data
      @connection = StripeConnectionRepository.for_business(current_business)
      @deliveries = StripeWebhookDeliveryRepository.ordered_for_connection(@connection)
      @templates = Sms::Template::EVENT_TYPES.each_key.to_h do |event_type|
        [ event_type, SmsTemplateRepository.find_by_event_type(business: current_business, event_type:) ]
      end
    end

    def template_params
      raw_templates = params.fetch(:templates, {})
      unless raw_templates.respond_to?(:each_pair)
        raise Sms::Errors.validation_error
      end

      raw_templates.each_pair.with_object({}) do |(event_type, values), result|
        raise Sms::Errors.validation_error unless values.respond_to?(:permit)

        result[event_type.to_s] = values.permit(:message, :active).to_h.symbolize_keys
      end
    end

    def sanitized_payload(raw_payload)
      redact(JSON.parse(raw_payload))
    rescue JSON::ParserError
      { "raw_payload" => "Geçersiz JSON" }
    end

    def redact(value)
      case value
      when Hash
        value.to_h { |key, item| [ key, sensitive_key?(key) ? "[REDACTED]" : redact(item) ] }
      when Array
        value.map { |item| redact(item) }
      else
        value
      end
    end

    def sensitive_key?(key)
      key.to_s.match?(/phone|email|name|message|metadata/i)
    end
  end
end
