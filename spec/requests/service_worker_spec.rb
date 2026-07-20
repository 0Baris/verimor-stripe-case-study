# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Service worker fallback", type: :request do
  it "serves an empty JavaScript response for the browser request" do
    get "/sw.js"

    expect(response).to have_http_status(:ok)
    expect(response.media_type).to eq("application/javascript")
    expect(response.body).to be_empty
  end
end
