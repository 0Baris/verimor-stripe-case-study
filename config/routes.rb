Rails.application.routes.draw do
  mount Rswag::Ui::Engine => "/api-docs"
  mount Rswag::Api::Engine => "/api-docs"
  # Define your application routes per the DSL in https://guides.rubyonrails.org/routing.html

  # Reveal health status on /up that returns 200 if the app boots with no exceptions, otherwise 500.
  # Can be used by load balancers and uptime monitors to verify that the app is live.
  get "up" => "rails/health#show", as: :rails_health_check
  get "sw.js", to: ->(_env) { [ 200, { "Content-Type" => "application/javascript", "Cache-Control" => "no-store" }, [ "" ] ] }
  get "favicon.ico", to: redirect("/brand_icon.png")
  get "checkout/success", to: "checkout_redirects#success"
  get "checkout/cancel", to: "checkout_redirects#cancel"
  root "portal/dashboard#show"
  get "login", to: "portal/sessions#new"
  post "login", to: "portal/sessions#create"
  delete "logout", to: "portal/sessions#destroy"
  post "logout", to: "portal/sessions#destroy"
  get "register", to: "portal/registrations#new"
  post "register", to: "portal/registrations#create"
  get "stripe/install", to: "portal/stripe_installations#install", as: :stripe_install
  get "stripe/installation", to: "portal/stripe_installations#show", as: :stripe_installation
  get "stripe/api-key", to: "portal/stripe_installations#show", as: :portal_stripe_api_key_page
  post "stripe/credentials", to: "portal/stripe_credentials#update", as: :stripe_credentials
  post "stripe/integration", to: "portal/stripe_integrations#destroy", as: :stripe_integration_cleanup
  delete "stripe/integration", to: "portal/stripe_integrations#destroy", as: :stripe_integration
  put "stripe/api-key", to: "portal/stripe_api_keys#update", as: :portal_stripe_api_key
  post "stripe/api-key", to: "portal/stripe_api_keys#update"
  put "stripe/webhook", to: "portal/stripe_webhooks#update", as: :portal_stripe_webhook
  post "stripe/webhook", to: "portal/stripe_webhooks#update"
  get "notifications/waiting-for-credit", to: "portal/notifications#waiting_for_credit", as: :waiting_credit_notifications
  patch "notifications/waiting-for-credit/settings", to: "portal/notifications#update_credit_waiting_settings", as: :credit_waiting_settings
  post "notifications/waiting-for-credit/retry", to: "portal/notifications#retry_credit", as: :retry_waiting_credit_notifications
  post "notifications/retry-credit", to: "portal/notifications#retry_credit", as: :retry_credit_notifications
  post "notifications/:id/retry-credit", to: "portal/notifications#retry_credit_notification", as: :retry_credit_notification
  get "notifications", to: "portal/notifications#index", as: :notifications
  get "notifications/:id", to: "portal/notifications#show", as: :notification
  get "sms-template", to: "portal/sms_templates#edit", as: :sms_template
  put "sms-template", to: "portal/sms_templates#update"
  patch "sms-template", to: "portal/sms_templates#update"
  post "sms-template", to: "portal/sms_templates#update"
  get "webhooks", to: "portal/webhook_deliveries#index", as: :webhooks
  get "webhooks/:id", to: "portal/webhook_deliveries#show", as: :webhook
  put "webhooks/templates", to: "portal/webhook_deliveries#update_templates", as: :webhook_templates
  post "webhooks/templates", to: "portal/webhook_deliveries#update_templates"
  post "checkout-sessions", to: "portal/checkout_sessions#create", as: :portal_checkout_sessions
  post "credits/demo", to: "portal/credits#create", as: :demo_credits
  post "credits/demo/reset", to: "portal/credits#destroy", as: :reset_demo_credits
  delete "credits/demo", to: "portal/credits#destroy"

  # Defines the root path route ("/")
  # root "posts#index"
  #
  namespace :api do
    namespace :v1 do
      post "auth/register", to: "auth#register"
      post "auth/login", to: "auth#login"
      get "auth/me", to: "auth#me"

      get "dashboard", to: "dashboards#show"
      get "sms-templates", to: "sms_templates#index"
      put "sms-templates", to: "sms_templates#update"
      get "notifications/waiting-for-credit", to: "credit_waiting_notifications#index"
      patch "notifications/waiting-for-credit/settings", to: "credit_waiting_notifications#update_settings"
      post "notifications/waiting-for-credit/retry", to: "credit_waiting_notifications#retry_all"
      post "notifications/:id/retry-credit", to: "credit_waiting_notifications#retry_one"
      resources :notifications, only: %i[index show]
      get "stripe/install", to: "stripe_app#install", as: :stripe_install
      get "stripe/installation", to: "stripe_app#installation", as: :stripe_installation
      put "stripe/credentials", to: "stripe_credentials#update", as: :stripe_credentials
      delete "stripe/integration", to: "stripe_integrations#destroy", as: :stripe_integration
      post "stripe/ui/link", to: "stripe_app_ui#link"
      match "stripe/ui/link", to: "stripe_app_ui#options", via: :options
      post "stripe/ui/status", to: "stripe_app_ui#status"
      match "stripe/ui/status", to: "stripe_app_ui#options", via: :options
      resources :checkout_sessions, only: :create, path: "checkout-sessions"
      post "credits/demo", to: "credits#create"
      delete "credits/demo", to: "credits#destroy"
      get "webhook-deliveries", to: "webhook_deliveries#index"
      get "webhook-deliveries/:id", to: "webhook_deliveries#show"
      post "stripe/webhooks/:webhook_public_id", to: "webhooks/stripe#create"
    end
  end
end
