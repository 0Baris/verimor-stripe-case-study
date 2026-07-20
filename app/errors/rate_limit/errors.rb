module RateLimit
  module Errors
    Definition = Data.define(:code, :status, :message_template)

    EXCEEDED = Definition.new(ErrorCode::EXCEEDED, :too_many_requests, "Too many requests. Please retry later.")

    def self.exceeded(details: nil)
      DomainException.new(
        code: EXCEEDED.code,
        status: EXCEEDED.status,
        message: EXCEEDED.message_template,
        details:,
      )
    end
  end
end
