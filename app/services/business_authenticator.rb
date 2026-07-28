class BusinessAuthenticator
  def self.call(email:, password:)
    business = BusinessRepository.find_by_email(email)
    raise Auth::Errors.invalid_credentials unless business&.authenticate(password)

    business
  end
end
