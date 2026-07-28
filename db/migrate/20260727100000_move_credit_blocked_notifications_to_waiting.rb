class MoveCreditBlockedNotificationsToWaiting < ActiveRecord::Migration[8.1]
  CREDIT_BLOCKED_STATUS = 3
  FAILED_STATUS = 2
  CREDIT_BLOCKED_REASON = "INSUFFICIENT_DEMO_CREDITS"

  def up
    execute <<~SQL.squish
      UPDATE notifications
      SET status = #{CREDIT_BLOCKED_STATUS}
      WHERE status = #{FAILED_STATUS}
        AND failure_reason = '#{CREDIT_BLOCKED_REASON}'
    SQL
  end

  def down
    execute <<~SQL.squish
      UPDATE notifications
      SET status = #{FAILED_STATUS}
      WHERE status = #{CREDIT_BLOCKED_STATUS}
        AND failure_reason = '#{CREDIT_BLOCKED_REASON}'
    SQL
  end
end
