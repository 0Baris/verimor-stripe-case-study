class AddCreditWaitingPreferencesToBusinesses < ActiveRecord::Migration[8.1]
  def change
    add_column :businesses, :auto_send_credit_waiting_sms, :boolean, default: false, null: false
    add_column :businesses, :credit_waiting_max_age_seconds, :integer, default: 86_400, null: false
  end
end
