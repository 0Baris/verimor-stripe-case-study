# This file is auto-generated from the current state of the database. Instead
# of editing this file, please use the migrations feature of Active Record to
# incrementally modify your database, and then regenerate this schema definition.
#
# This file is the source Rails uses to define your schema when running `bin/rails
# db:schema:load`. When creating a new database, `bin/rails db:schema:load` tends to
# be faster and is potentially less error prone than running all of your
# migrations from scratch. Old migrations may fail to apply correctly if those
# migrations use external dependencies or application code.
#
# It's strongly recommended that you check this file into your version control system.

ActiveRecord::Schema[8.1].define(version: 2026_07_27_130000) do
  # These are extensions that must be enabled in order to support this database
  enable_extension "pg_catalog.plpgsql"

  create_table "businesses", force: :cascade do |t|
    t.boolean "auto_send_credit_waiting_sms", default: false, null: false
    t.datetime "created_at", null: false
    t.integer "credit_waiting_max_age_seconds", default: 86400, null: false
    t.integer "demo_credits", default: 0, null: false
    t.string "email", null: false
    t.string "name", null: false
    t.string "password_digest", null: false
    t.string "public_id", null: false
    t.string "sms_sender_name"
    t.text "stripe_api_key_ciphertext"
    t.datetime "updated_at", null: false
    t.index "lower((email)::text)", name: "index_businesses_on_lower_email", unique: true
    t.index ["public_id"], name: "index_businesses_on_public_id", unique: true
  end

  create_table "notifications", force: :cascade do |t|
    t.integer "amount_cents"
    t.integer "attempts", default: 0, null: false
    t.bigint "business_id", null: false
    t.datetime "created_at", null: false
    t.datetime "credit_consumed_at"
    t.string "currency", default: "TRY", null: false
    t.string "customer_phone"
    t.string "failure_reason"
    t.text "message_body"
    t.string "provider_message_id"
    t.string "sender"
    t.datetime "sent_at"
    t.datetime "sms_enqueued_at"
    t.string "sms_job_id"
    t.integer "status", default: 0, null: false
    t.string "stripe_event_id", null: false
    t.string "stripe_event_type", null: false
    t.string "stripe_payment_intent_id", null: false
    t.string "stripe_resource_id", null: false
    t.datetime "updated_at", null: false
    t.index ["business_id", "stripe_event_id"], name: "index_notifications_on_business_id_and_stripe_event_id", unique: true
    t.index ["business_id", "stripe_event_type", "stripe_resource_id"], name: "index_notifications_on_business_event_resource", unique: true
    t.index ["business_id"], name: "index_notifications_on_business_id"
    t.index ["stripe_payment_intent_id", "stripe_event_type"], name: "index_notifications_on_payment_and_event_type", unique: true
  end

  create_table "sms_templates", force: :cascade do |t|
    t.boolean "active", default: true, null: false
    t.text "body", null: false
    t.bigint "business_id", null: false
    t.datetime "created_at", null: false
    t.integer "event_type", default: 0, null: false
    t.datetime "updated_at", null: false
    t.index ["business_id", "event_type"], name: "index_sms_templates_on_business_id_and_event_type", unique: true
    t.index ["business_id"], name: "index_sms_templates_on_business_id"
  end

  create_table "solid_cache_entries", force: :cascade do |t|
    t.integer "byte_size", null: false
    t.datetime "created_at", null: false
    t.binary "key", null: false
    t.bigint "key_hash", null: false
    t.binary "value", null: false
    t.index ["byte_size"], name: "index_solid_cache_entries_on_byte_size"
    t.index ["key_hash", "byte_size"], name: "index_solid_cache_entries_on_key_hash_and_byte_size"
    t.index ["key_hash"], name: "index_solid_cache_entries_on_key_hash", unique: true
  end

  create_table "stripe_app_link_codes", force: :cascade do |t|
    t.bigint "business_id", null: false
    t.datetime "created_at", null: false
    t.datetime "expires_at", null: false
    t.string "token_digest", null: false
    t.datetime "updated_at", null: false
    t.datetime "used_at"
    t.index ["business_id", "used_at"], name: "index_stripe_app_link_codes_on_business_id_and_used_at"
    t.index ["business_id"], name: "index_stripe_app_link_codes_on_business_id"
    t.index ["token_digest"], name: "index_stripe_app_link_codes_on_token_digest", unique: true
  end

  create_table "stripe_connections", force: :cascade do |t|
    t.text "api_key"
    t.bigint "business_id", null: false
    t.datetime "created_at", null: false
    t.datetime "installed_at", null: false
    t.boolean "livemode", default: false, null: false
    t.string "scope"
    t.string "stripe_account_id", null: false
    t.datetime "uninstalled_at"
    t.datetime "updated_at", null: false
    t.string "webhook_public_id", null: false
    t.text "webhook_signing_secret"
    t.index ["business_id"], name: "index_stripe_connections_on_business_id", unique: true
    t.index ["stripe_account_id"], name: "index_stripe_connections_on_stripe_account_id", unique: true
    t.index ["webhook_public_id"], name: "index_stripe_connections_on_webhook_public_id", unique: true
  end

  create_table "stripe_webhook_deliveries", force: :cascade do |t|
    t.bigint "business_id"
    t.datetime "created_at", null: false
    t.string "event_type"
    t.datetime "processed_at"
    t.string "processing_error"
    t.text "raw_payload", null: false
    t.string "status", default: "received", null: false
    t.string "stripe_account_id"
    t.string "stripe_event_id"
    t.text "stripe_signature"
    t.datetime "updated_at", null: false
    t.index ["business_id", "created_at"], name: "index_webhook_deliveries_on_business_and_created_at"
    t.index ["business_id"], name: "index_stripe_webhook_deliveries_on_business_id"
    t.index ["status", "created_at"], name: "index_stripe_webhook_deliveries_on_status_and_created_at"
    t.index ["stripe_event_id"], name: "index_stripe_webhook_deliveries_on_stripe_event_id"
  end

  add_foreign_key "notifications", "businesses"
  add_foreign_key "sms_templates", "businesses"
  add_foreign_key "stripe_app_link_codes", "businesses"
  add_foreign_key "stripe_connections", "businesses"
  add_foreign_key "stripe_webhook_deliveries", "businesses"
end
