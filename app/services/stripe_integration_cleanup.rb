class StripeIntegrationCleanup
  def self.call(business:)
    new(business:).call
  end

  def initialize(business:)
    @business = business
  end

  def call
    connection = StripeConnectionRepository.for_business(@business)

    ActiveRecord::Base.transaction do
      StripeWebhookDeliveryRepository.destroy_all_for_connection!(connection) if connection
      StripeAppLinkCodeRepository.destroy_all_for_business!(@business)
      StripeConnectionRepository.destroy!(business: @business, connection:) if connection
    end
  end
end
