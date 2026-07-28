class BusinessRegistration
  Result = Struct.new(:business, :success?, :error, keyword_init: true)

  def self.call(attributes)
    new(attributes).call
  end

  def initialize(attributes)
    @attributes = attributes
  end

  def call
    attributes = normalized_attributes
    validate_attributes!(attributes)

    business = nil
    ActiveRecord::Base.transaction do
      business = BusinessRepository.create!(
        name: attributes[:name],
        sms_sender_name: attributes[:sms_sender_name],
        email: attributes[:email],
        password: attributes[:password],
      )

    end

    Result.new(business: business, success?: true)
  rescue ActiveRecord::RecordInvalid => e
    if e.record.errors.of_kind?(:email, :taken)
      raise Auth::Errors.email_already_registered
    end

    raise Auth::Errors.validation_error(details: e.record.errors.to_hash)
  rescue ActiveRecord::RecordNotUnique => e
    raise Auth::Errors.email_already_registered if unique_constraint(e) == "index_businesses_on_lower_email"

    raise
  end

  private

  def normalized_attributes
    attributes = @attributes.to_h.symbolize_keys
    attributes.merge(email: attributes[:email].to_s.strip.downcase)
  end

  def validate_attributes!(attributes)
    %i[name email sms_sender_name password].each do |field|
      raise Auth::Errors.required_field(field:) if attributes[field].blank?
    end

    raise Auth::Errors.invalid_email unless attributes[:email].match?(URI::MailTo::EMAIL_REGEXP)
    raise Auth::Errors.password_too_weak unless Auth::Password.valid?(attributes[:password])
    raise Auth::Errors.email_already_registered if BusinessRepository.find_by_email(attributes[:email])
  end

  def unique_constraint(error)
    cause = error.cause
    return cause.constraint if cause.respond_to?(:constraint)
    return unless cause.respond_to?(:result) && cause.result

    cause.result.error_field(PG::Result::PG_DIAG_CONSTRAINT_NAME)
  end
end
