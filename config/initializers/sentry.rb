unless Rails.env.test? || ENV["SENTRY_DSN"].blank?
  Sentry.init do |config|
    config.dsn = ENV.fetch("SENTRY_DSN")
    config.send_default_pii = false
    config.breadcrumbs_logger = [ :active_support_logger ]
    config.before_send = lambda do |event, _hint|
      if event.request
        event.request.headers = {}
        event.request.cookies = nil
      end

      event
    end
  end
end
