# frozen_string_literal: true

require "swagger_helper"

RSpec.describe "OAuth Tokens", type: :request do
  path "/api/v1/oauth/token" do
    post "Issue access token" do
      tags "OAuth"
      description "OAuth2 client_credentials token exchange using a Business client_id + client_secret. Standard form-urlencoded and JSON request bodies are documented."
      consumes "application/json", "application/x-www-form-urlencoded"
      produces "application/json"

      parameter name: :payload, in: :body, required: true, schema: {
        type: :object,
        properties: {
          grant_type: { type: :string, example: "client_credentials" },
          client_id: { type: :string, example: "cid_..." },
          client_secret: { type: :string, example: "csec_..." }
        },
        required: %w[grant_type client_id client_secret]
      }

      response "200", "token issued" do
        schema type: :object,
          properties: {
            access_token: { type: :string, example: "oauth_access_token" },
            token_type: { type: :string, example: "Bearer" },
            expires_in: { type: :integer, example: 7200 },
            scope: { type: :string, example: "api" },
            created_at: { type: :integer, example: 1_700_000_000 }
          },
          required: %w[access_token token_type expires_in]

        let!(:business) { Business.create!(name: "Token Biz", sms_sender_name: "TOKEN") }
        let!(:oauth_application) do
          business.create_oauth_application!(
            name: "Token Biz API client",
            redirect_uri: "urn:ietf:wg:oauth:2.0:oob",
            scopes: "api",
          )
        end
        let(:payload) do
          {
            grant_type: "client_credentials",
            client_id: oauth_application.uid,
            client_secret: oauth_application.secret,
          }
        end

        run_test!
      end

      response "401", "invalid credentials" do
        schema "$ref" => "#/components/schemas/OAuthError"
        example "application/json", :invalid_client, SwaggerErrorExample.oauth(Auth::Errors.oauth_invalid_client)

        let(:payload) do
          { grant_type: "client_credentials", client_id: "cid_missing", client_secret: "wrong" }
        end

        run_test!
      end

      response "429", "token rate limit exceeded" do
        schema "$ref" => "#/components/schemas/Error"
        example "application/json", :rate_limited, SwaggerErrorExample.domain(RateLimit::Errors.exceeded)
        header "Retry-After", schema: { type: :integer }
        header "RateLimit-Limit", schema: { type: :integer }
        header "RateLimit-Remaining", schema: { type: :integer }
        header "RateLimit-Reset", schema: { type: :integer }
        let!(:business) { Business.create!(name: "Limited token") }
        let!(:oauth_application) do
          business.create_oauth_application!(
            name: "Limited token client", redirect_uri: "urn:ietf:wg:oauth:2.0:oob", scopes: "api",
          )
        end
        let(:payload) do
          { grant_type: "client_credentials", client_id: oauth_application.uid, client_secret: oauth_application.secret }
        end

        before do
          allow_any_instance_of(OauthRateLimit).to receive(:call).and_return(
            [
              429,
              {
                "Content-Type" => "application/json",
                "Retry-After" => "60",
                "RateLimit-Limit" => "10",
                "RateLimit-Remaining" => "0",
                "RateLimit-Reset" => (Time.current.to_i + 60).to_s,
              },
              [ SwaggerErrorExample.domain(RateLimit::Errors.exceeded).to_json ],
            ],
          )
        end

        run_test!
      end
    end
  end
end
