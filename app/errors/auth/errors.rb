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
    EMAIL_ALREADY_REGISTERED = Definition.new(
      ErrorCode::EMAIL_ALREADY_REGISTERED,
      :unprocessable_content,
      "Bu email ile kayıtlı bir hesap zaten var."
    )
    REQUIRED_FIELD = Definition.new(ErrorCode::REQUIRED_FIELD, :unprocessable_content, "Bu alan zorunludur.")
    INVALID_EMAIL = Definition.new(ErrorCode::INVALID_EMAIL, :unprocessable_content, "Geçerli bir email adresi girin.")
    PASSWORD_TOO_WEAK = Definition.new(
      ErrorCode::PASSWORD_TOO_WEAK,
      :unprocessable_content,
      "Şifre en az 8 karakter olmalı; en az bir büyük harf, bir rakam ve bir özel karakter içermeli."
    )
    INVALID_CREDENTIALS = Definition.new(
      ErrorCode::INVALID_CREDENTIALS,
      :unauthorized,
      "Email veya şifre hatalı."
    )
    CSRF_INVALID = Definition.new(
      ErrorCode::CSRF_INVALID,
      :unprocessable_content,
      "İstek güvenlik doğrulamasından geçemedi."
    )

    def self.invalid_token(details: nil) = exception(INVALID_TOKEN, details:)
    def self.invalid_request(details: nil) = exception(INVALID_REQUEST, details:)
    def self.validation_error(details: nil) = exception(VALIDATION_ERROR, details:)
    def self.email_already_registered(details: nil) = exception(EMAIL_ALREADY_REGISTERED, details:)
    def self.required_field(field:) = exception(REQUIRED_FIELD, details: { field: })
    def self.invalid_email(details: nil) = exception(INVALID_EMAIL, details:)
    def self.password_too_weak(details: nil) = exception(PASSWORD_TOO_WEAK, details:)
    def self.invalid_credentials(details: nil) = exception(INVALID_CREDENTIALS, details:)
    def self.csrf_invalid(details: nil) = exception(CSRF_INVALID, details:)

    def self.exception(definition, details:)
      DomainException.new(code: definition.code, status: definition.status, message: definition.message_template, details:)
    end
    private_class_method :exception
  end
end
