class AddSmsDispatchStateToNotifications < ActiveRecord::Migration[8.1]
  def change
    add_column :notifications, :sms_enqueued_at, :datetime
    add_column :notifications, :sms_job_id, :string
  end
end
