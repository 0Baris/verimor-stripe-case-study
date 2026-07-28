module ApiTokenHelpers
  def api_headers_for(business)
    { "Authorization" => "Bearer #{ApiToken.issue(business)}" }
  end
end

RSpec.configure do |config|
  config.include ApiTokenHelpers, type: :request
end
