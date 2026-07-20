class StripeConnectionUpsert
  def self.call(business:, oauth_response:)
    connection = business.stripe_connection || business.build_stripe_connection

    connection.update!(
      stripe_account_id: oauth_response.stripe_user_id,
      access_token: oauth_response.access_token,
      refresh_token: oauth_response.respond_to?(:refresh_token) ? oauth_response.refresh_token : nil,
    )

    connection
  rescue ActiveRecord::RecordInvalid => e
    raise StripeIntegration::Errors.account_already_connected if e.record.errors.of_kind?(:stripe_account_id, :taken)

    raise Notifications::Errors.validation_error(details: e.record.errors.to_hash)
  rescue ActiveRecord::RecordNotUnique
    raise StripeIntegration::Errors.account_already_connected
  end
end
