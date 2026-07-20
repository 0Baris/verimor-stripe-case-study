class CreateSmsTemplates < ActiveRecord::Migration[8.1]
  def change
    create_table :sms_templates do |t|
      t.references :business, null: false, foreign_key: true
      t.integer :event_type, null: false, default: 0
      t.text :body, null: false
      t.boolean :active, null: false, default: true

      t.timestamps
    end

    add_index :sms_templates, [ :business_id, :event_type ], unique: true
  end
end
