class BackfillDefaultSmsTemplates < ActiveRecord::Migration[8.1]
  def up
    execute <<~SQL.squish
      INSERT INTO sms_templates (business_id, event_type, body, active, created_at, updated_at)
      SELECT businesses.id, 0, 'Ödemeniz alındı: {tutar}', TRUE, CURRENT_TIMESTAMP, CURRENT_TIMESTAMP
      FROM businesses
      WHERE NOT EXISTS (
        SELECT 1
        FROM sms_templates
        WHERE sms_templates.business_id = businesses.id
          AND sms_templates.event_type = 0
      )
    SQL
  end

  def down
    # Existing templates are user data and must not be deleted on rollback.
  end
end
