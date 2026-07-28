require_relative "boot"

require "rails/all"
require "digest"
require_relative "../app/errors/stripe/error_code"
require_relative "../app/errors/stripe/errors"

# Require the gems listed in Gemfile, including any gems
# you've limited to :test, :development, or :production.
Bundler.require(*Rails.groups)

module VerimorStripeCs
  class Application < Rails::Application
    # Initialize configuration defaults for originally generated Rails version.
    config.load_defaults 8.1
    config.filter_parameters += %i[phone customer_phone message message_body customer_details]
    config.middleware.use ActionDispatch::Cookies
    config.middleware.use ActionDispatch::Session::CookieStore,
      key: "_verimor_stripe_cs_session",
      httponly: true,
      same_site: :lax,
      secure: Rails.env.production?
    config.middleware.use ActionDispatch::Flash
    # PUT/PATCH forms also expose backwards-compatible POST routes. Keep the
    # CSRF token session-bound instead of binding it to one HTTP method.
    config.action_controller.per_form_csrf_tokens = false

    # Please, add to the `ignore` list any other `lib` subdirectories that do
    # not contain `.rb` files, or that should not be reloaded or eager loaded.
    # Common ones are `templates`, `generators`, or `middleware`, for example.
    config.autoload_lib(ignore: %w[assets tasks])

    # Configuration for the application, engines, and railties goes here.
    #
    # These settings can be overridden in specific environments using the files
    # in config/environments, which are processed later.
    #
    # config.time_zone = "Central Time (US & Canada)"
    # config.eager_load_paths << Rails.root.join("extras")

    # The portal and JSON API share one Rails session/CSRF boundary.
    config.api_only = false

    config.after_initialize do
      ApiToken.validate_configuration!
    end
  end
end
