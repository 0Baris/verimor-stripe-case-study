class SentryReporter
  def self.capture(exception, notification:, event_type:)
    return if Rails.env.test? || ENV["SENTRY_DSN"].blank?

    Sentry.with_scope do |scope|
      scope.set_tags(
        business_public_id: notification.business.public_id,
        notification_id: notification.id,
        event_type:,
      )
      Sentry.capture_exception(exception)
    end
  end
end
