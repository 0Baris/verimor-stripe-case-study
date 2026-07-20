class BusinessRegistration
  Result = Struct.new(:business, :oauth_application, :success?, :error, keyword_init: true)

  def self.call(attributes)
    new(attributes).call
  end

  def initialize(attributes)
    @attributes = attributes
  end

  def call
    business = nil
    oauth_application = nil

    ActiveRecord::Base.transaction do
      business = Business.create!(
        name: @attributes[:name],
        sms_sender_name: @attributes[:sms_sender_name],
      )

      oauth_application = business.create_oauth_application!(
        name: "#{business.name} API client",
        redirect_uri: "urn:ietf:wg:oauth:2.0:oob",
        scopes: "api",
      )
    end

    Result.new(business: business, oauth_application: oauth_application, success?: true)
  rescue ActiveRecord::RecordInvalid => e
    raise Auth::Errors.validation_error(details: e.record.errors.to_hash)
  end
end
