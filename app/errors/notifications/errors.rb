module Notifications
  module Errors
    Definition = Data.define(:code, :status, :message_template)

    VALIDATION_ERROR = Definition.new(ErrorCode::VALIDATION_ERROR, :unprocessable_content, "The submitted data is invalid")
    NOT_FOUND = Definition.new(ErrorCode::NOT_FOUND, :not_found, "The requested resource was not found")
    INSUFFICIENT_DEMO_CREDITS = Definition.new(
      ErrorCode::INSUFFICIENT_DEMO_CREDITS,
      :unprocessable_content,
      "There is not enough demo credit to send this SMS",
    )

    def self.validation_error(details: nil) = exception(VALIDATION_ERROR, details:)
    def self.not_found(details: nil) = exception(NOT_FOUND, details:)
    def self.insufficient_demo_credits(details: nil) = exception(INSUFFICIENT_DEMO_CREDITS, details:)

    def self.exception(definition, details:)
      DomainException.new(code: definition.code, status: definition.status, message: definition.message_template, details:)
    end
    private_class_method :exception
  end
end
