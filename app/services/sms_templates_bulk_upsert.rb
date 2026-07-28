class SmsTemplatesBulkUpsert
  Result = Data.define(:templates, :success?)

  def self.call(business:, sender:, templates:)
    new(business:, sender:, templates:).call
  end

  def initialize(business:, sender:, templates:)
    @business = business
    @sender = sender.to_s.strip
    @templates = templates
  end

  def call
    raise Sms::Errors.validation_error if @sender.blank?

    saved_templates = []
    ActiveRecord::Base.transaction do
      BusinessRepository.update!(@business, sms_sender_name: @sender)
      Sms::Template::EVENT_TYPES.each_key do |event_type|
        values = @templates.fetch(event_type.to_s, {})
        template = SmsTemplateRepository.find_or_initialize_by_event_type(
          business: @business,
          event_type:,
        )
        template.assign_attributes(
          body: (values[:message].presence || template.body.presence || SmsTemplate.default_body_for(event_type)).to_s.strip,
          active: values.key?(:active) ? ActiveModel::Type::Boolean.new.cast(values[:active]) : (template.active.nil? ? true : template.active),
        )
        SmsTemplateRepository.update!(business: @business, template:)
        saved_templates << template
      end
    end

    Result.new(templates: saved_templates, success?: true)
  rescue ActiveRecord::RecordInvalid, KeyError => error
    details = error.respond_to?(:record) ? error.record.errors.to_hash : nil
    raise Sms::Errors.validation_error(details:)
  end
end
