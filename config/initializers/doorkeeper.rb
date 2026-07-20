# frozen_string_literal: true

Doorkeeper.configure do
  orm :active_record
  api_only

  grant_flows %w[client_credentials]
  default_scopes :api
  enforce_configured_scopes
end

# Every confidential OAuth client belongs to exactly one tenant. Client
# credentials identify that client, so the access token's application is the
# authoritative source for the current business.
Doorkeeper::Application.class_eval do
  belongs_to :business, inverse_of: :oauth_application
end
