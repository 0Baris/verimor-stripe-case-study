module Auth
  module Errors
    Definition = Data.define(:code, :status, :message_template)

    INVALID_TOKEN = Definition.new(ErrorCode::INVALID_TOKEN, :unauthorized, "Authentication is required")
    INVALID_REQUEST = Definition.new(
      ErrorCode::INVALID_REQUEST,
      :bad_request,
      "The request is missing or contains invalid parameters"
    )
    VALIDATION_ERROR = Definition.new(
      ErrorCode::VALIDATION_ERROR,
      :unprocessable_content,
      "The submitted data is invalid"
    )
    OAUTH_INVALID_CLIENT = Definition.new(
      ErrorCode::OAUTH_INVALID_CLIENT,
      :unauthorized,
      "Client authentication failed"
    )

    def self.invalid_token(details: nil) = exception(INVALID_TOKEN, details:)
    def self.invalid_request(details: nil) = exception(INVALID_REQUEST, details:)
    def self.validation_error(details: nil) = exception(VALIDATION_ERROR, details:)
    def self.oauth_invalid_client(details: nil) = exception(OAUTH_INVALID_CLIENT, details:)

    def self.exception(definition, details:)
      DomainException.new(code: definition.code, status: definition.status, message: definition.message_template, details:)
    end
    private_class_method :exception
  end
end
