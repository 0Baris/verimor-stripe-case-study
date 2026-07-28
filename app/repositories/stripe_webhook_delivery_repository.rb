class StripeWebhookDeliveryRepository
  class << self
    def none
      StripeWebhookDelivery.none
    end

    def for_connection(connection)
      return none unless connection

      StripeWebhookDelivery.where(
        business_id: connection.business_id,
        stripe_account_id: connection.stripe_account_id,
      )
    end

    def for_business(business)
      StripeWebhookDelivery.where(business_id: business.id)
    end

    def ordered_for_connection(connection)
      for_connection(connection).order(created_at: :desc)
    end

    def recent_for_connection(connection, limit: nil)
      scope = ordered_for_connection(connection)
      limit ? scope.limit(limit) : scope
    end

    def find_for_connection!(connection, id)
      for_connection(connection).find(id)
    end

    def find_for_event(connection, stripe_event_id)
      for_connection(connection).find_by(stripe_event_id:)
    end

    def create!(connection:, attributes: {})
      StripeWebhookDelivery.create!(
        attributes.merge(
          business_id: connection.business_id,
          stripe_account_id: connection.stripe_account_id,
        ),
      )
    end

    def update!(connection:, delivery:, attributes: {})
      ensure_connection_scope!(delivery, connection)
      delivery.update!(
        attributes.merge(
          business_id: connection.business_id,
          stripe_account_id: connection.stripe_account_id,
        ),
      )
      delivery
    end

    def destroy!(connection:, delivery:)
      ensure_connection_scope!(delivery, connection)
      delivery.destroy!
    end

    def destroy_all_for_connection!(connection)
      for_connection(connection).delete_all
    end

    private

    def ensure_connection_scope!(delivery, connection)
      raise ActiveRecord::RecordNotFound unless connection &&
        delivery.business_id == connection.business_id &&
        delivery.stripe_account_id == connection.stripe_account_id
    end
  end
end
