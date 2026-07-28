class BackfillSmsEventTemplates < ActiveRecord::Migration[8.1]
  def up
    say_with_time "Backfill SMS event templates" do
      execute <<~SQL.squish
        INSERT INTO sms_templates (business_id, event_type, body, active, created_at, updated_at)
        SELECT businesses.id, event_types.event_type, event_types.body, TRUE, CURRENT_TIMESTAMP, CURRENT_TIMESTAMP
        FROM businesses
        CROSS JOIN (
          VALUES
            (0, 'Ödemeniz alındı: {tutar}'),
            (1, 'Ödeme oturumunuzun süresi doldu: {tutar}'),
            (2, 'Ödemeniz gerçekleştirilemedi: {tutar}'),
            (3, 'Ödemeniz iade edildi: {tutar}')
        ) AS event_types(event_type, body)
        WHERE NOT EXISTS (
          SELECT 1 FROM sms_templates
          WHERE sms_templates.business_id = businesses.id
            AND sms_templates.event_type = event_types.event_type
        )
      SQL
    end
  end

  def down
    execute "DELETE FROM sms_templates WHERE event_type IN (1, 2, 3)"
  end
end
