class DropApiCredentials < ActiveRecord::Migration[8.1]
  def change
    drop_table :api_credentials
  end
end
