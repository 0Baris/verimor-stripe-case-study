Rails.application.routes.draw do
  use_doorkeeper scope: "api/v1/oauth"
  mount Rswag::Ui::Engine => "/api-docs"
  mount Rswag::Api::Engine => "/api-docs"
  # Define your application routes per the DSL in https://guides.rubyonrails.org/routing.html

  # Reveal health status on /up that returns 200 if the app boots with no exceptions, otherwise 500.
  # Can be used by load balancers and uptime monitors to verify that the app is live.
  get "up" => "rails/health#show", as: :rails_health_check
  get "sw.js", to: ->(_env) { [ 200, { "Content-Type" => "application/javascript", "Cache-Control" => "no-store" }, [ "" ] ] }
  get "checkout/success", to: "checkout_redirects#success"
  get "checkout/cancel", to: "checkout_redirects#cancel"

  # Defines the root path route ("/")
  # root "posts#index"
  #
  namespace :api do
    namespace :v1 do
      resources :businesses, only: :create
      get "sms-template", to: "sms_templates#show"
      put "sms-template", to: "sms_templates#update"
      resources :notifications, only: %i[index show new]
      get "stripe/connect", to: "stripe_connect#new", as: :stripe_connect
      get "stripe/connect/callback", to: "stripe_connect#callback", as: :stripe_connect_callback
      resources :checkout_sessions, only: :create, path: "checkout-sessions"
      post "webhooks/stripe", to: "webhooks/stripe#create"
    end
  end
end
