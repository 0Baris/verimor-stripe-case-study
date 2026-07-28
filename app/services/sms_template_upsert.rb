class SmsTemplateUpsert
  Result = Struct.new(:template, :success?, :error, keyword_init: true)

  def self.call(business:, sender:, message:)
    new(business:, sender:, message:).call
  end

  def initialize(business:, sender:, message:)
    @business = business
    @sender = sender.to_s.strip
    @message = message.to_s.strip
  end

  def call
    raise Sms::Errors.validation_error if @sender.blank? || @message.blank?
    raise Sms::Errors.amount_placeholder_required(
      details: { placeholder: Sms::Template::AMOUNT_PLACEHOLDER },
    ) unless @message.include?(Sms::Template::AMOUNT_PLACEHOLDER)

    template = nil

    ActiveRecord::Base.transaction do
      BusinessRepository.update!(@business, sms_sender_name: @sender)
      template = SmsTemplateRepository.find_or_initialize_by_event_type(
        business: @business,
        event_type: :payment_succeeded,
      )
      SmsTemplateRepository.update!(
        business: @business,
        template:,
        attributes: { body: @message, active: true },
      )
    end

    Result.new(template:, success?: true)
  rescue ActiveRecord::RecordInvalid => e
    raise Sms::Errors.validation_error(details: e.record.errors.to_hash)
  end
end
