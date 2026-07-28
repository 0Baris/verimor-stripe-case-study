module Notifications
  module CreditWaiting
    DEFAULT_MAX_AGE_SECONDS = 86_400

    MAX_AGE_OPTIONS = {
      "30 dakika" => 30.minutes.to_i,
      "1 saat" => 1.hour.to_i,
      "6 saat" => 6.hours.to_i,
      "24 saat" => 24.hours.to_i,
      "3 gün" => 3.days.to_i
    }.freeze
  end
end
