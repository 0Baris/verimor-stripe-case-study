class AddSenderToNotifications < ActiveRecord::Migration[8.1]
  def change
    add_column :notifications, :sender, :string
  end
end
