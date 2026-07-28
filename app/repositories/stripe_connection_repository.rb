class StripeConnectionRepository
  class << self
    def for_business(business)
      StripeConnection.find_by(business_id: business.id)
    end

    def active_for_business(business)
      connection = for_business(business)
      connection if connection&.active?
    end

    def find_by_account_id(stripe_account_id, active: false)
      scope = StripeConnection.all
      scope = scope.active if active
      scope.find_by(stripe_account_id:)
    end

    def find_by_webhook_public_id(webhook_public_id, active: true)
      scope = StripeConnection.all
      scope = scope.active if active
      scope.find_by(webhook_public_id:)
    end

    def build_for_business(business, attributes = {})
      business.build_stripe_connection(attributes.except(:business_id))
    end

    def create!(business:, attributes: {})
      business.create_stripe_connection!(attributes.merge(business_id: business.id))
    end

    def update!(business:, connection:, attributes: {})
      ensure_business_scope!(connection, business)
      connection.update!(attributes.merge(business_id: business.id))
      connection
    end

    def destroy!(business:, connection:)
      ensure_business_scope!(connection, business)
      connection.destroy!
    end

    def upsert_for_business!(business:, attributes: {})
      connection = for_business(business) || build_for_business(business)
      update!(business:, connection:, attributes:)
    end

    private

    def ensure_business_scope!(connection, business)
      raise ActiveRecord::RecordNotFound unless business && connection.business_id == business.id
    end
  end
end
