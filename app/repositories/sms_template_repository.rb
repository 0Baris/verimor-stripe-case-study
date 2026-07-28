class SmsTemplateRepository
  class << self
    def for_business(business)
      SmsTemplate.where(business_id: business.id)
    end

    def all_for_business(business)
      for_business(business)
    end

    def find_for_business!(business, id)
      for_business(business).find(id)
    end

    def find_by_event_type(business:, event_type:)
      for_business(business).find_by(event_type:)
    end

    def find_or_initialize_by_event_type(business:, event_type:)
      for_business(business).find_or_initialize_by(event_type:)
    end

    def create!(business:, attributes: {})
      for_business(business).create!(attributes.merge(business_id: business.id))
    end

    def update!(business:, template:, attributes: {})
      ensure_business_scope!(template, business)
      template.update!(attributes.merge(business_id: business.id))
      template
    end

    def destroy!(business:, template:)
      ensure_business_scope!(template, business)
      template.destroy!
    end

    def upsert!(business:, event_type:, attributes: {})
      template = find_or_initialize_by_event_type(business:, event_type:)
      update!(business:, template:, attributes:)
    end

    private

    def ensure_business_scope!(template, business)
      raise ActiveRecord::RecordNotFound unless business && template.business_id == business.id
    end
  end
end
