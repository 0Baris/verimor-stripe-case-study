module Sms
  module Errors
    Definition = Data.define(:code, :status, :message_template)

    VALIDATION_ERROR = Definition.new(ErrorCode::VALIDATION_ERROR, :unprocessable_content, "The submitted data is invalid")
    AMOUNT_PLACEHOLDER_REQUIRED = Definition.new(
      ErrorCode::AMOUNT_PLACEHOLDER_REQUIRED,
      :unprocessable_content,
      "The SMS template must include the {tutar} placeholder"
    )
    TEMPLATE_NOT_FOUND = Definition.new(ErrorCode::TEMPLATE_NOT_FOUND, :not_found, "The requested resource was not found")
    DELIVERY_FAILED = Definition.new(
      ErrorCode::DELIVERY_FAILED,
      :unprocessable_content,
      "The SMS provider permanently rejected the delivery",
    )
    RETRIES_EXHAUSTED = Definition.new(ErrorCode::RETRIES_EXHAUSTED, :unprocessable_content, "Retries exhausted: %{error_class}")

    def self.validation_error(details: nil) = exception(VALIDATION_ERROR, details:)
    def self.amount_placeholder_required(details: nil) = exception(AMOUNT_PLACEHOLDER_REQUIRED, details:)
    def self.template_not_found(details: nil) = exception(TEMPLATE_NOT_FOUND, details:)
    def self.delivery_failed(details: nil) = exception(DELIVERY_FAILED, details:)
    def self.retries_exhausted(error_class:, details: nil) = exception(RETRIES_EXHAUSTED, details:, error_class:)

    def self.exception(definition, details:, **message_values)
      DomainException.new(
        code: definition.code,
        status: definition.status,
        message: definition.message_template % message_values,
        details:,
      )
    end
    private_class_method :exception
  end
end
