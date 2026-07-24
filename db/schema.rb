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

ActiveRecord::Schema[8.1].define(version: 2026_07_23_120000) do
  # These are extensions that must be enabled in order to support this database
  enable_extension "pg_catalog.plpgsql"

  create_table "businesses", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.string "name", null: false
    t.string "public_id", null: false
    t.string "sms_sender_name"
    t.text "stripe_api_key_ciphertext"
    t.integer "stripe_connection_type", default: 0, null: false
    t.datetime "updated_at", null: false
    t.index ["public_id"], name: "index_businesses_on_public_id", unique: true
  end

  create_table "notifications", force: :cascade do |t|
    t.integer "amount_cents"
    t.integer "attempts", default: 0, null: false
    t.bigint "business_id", null: false
    t.datetime "created_at", null: false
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
    t.string "stripe_payment_intent_id", null: false
    t.datetime "updated_at", null: false
    t.index ["business_id", "stripe_event_id"], name: "index_notifications_on_business_id_and_stripe_event_id", unique: true
    t.index ["business_id"], name: "index_notifications_on_business_id"
    t.index ["stripe_payment_intent_id"], name: "index_notifications_on_stripe_payment_intent_id", unique: true
  end

  create_table "oauth_access_grants", force: :cascade do |t|
    t.bigint "application_id", null: false
    t.datetime "created_at", null: false
    t.integer "expires_in", null: false
    t.text "redirect_uri", null: false
    t.bigint "resource_owner_id", null: false
    t.datetime "revoked_at"
    t.string "scopes", default: "", null: false
    t.string "token", null: false
    t.index ["application_id"], name: "index_oauth_access_grants_on_application_id"
    t.index ["resource_owner_id"], name: "index_oauth_access_grants_on_resource_owner_id"
    t.index ["token"], name: "index_oauth_access_grants_on_token", unique: true
  end

  create_table "oauth_access_tokens", force: :cascade do |t|
    t.bigint "application_id", null: false
    t.datetime "created_at", null: false
    t.integer "expires_in"
    t.string "previous_refresh_token", default: "", null: false
    t.string "refresh_token"
    t.bigint "resource_owner_id"
    t.datetime "revoked_at"
    t.string "scopes"
    t.string "token", null: false
    t.index ["application_id"], name: "index_oauth_access_tokens_on_application_id"
    t.index ["refresh_token"], name: "index_oauth_access_tokens_on_refresh_token", unique: true
    t.index ["resource_owner_id"], name: "index_oauth_access_tokens_on_resource_owner_id"
    t.index ["token"], name: "index_oauth_access_tokens_on_token", unique: true
  end

  create_table "oauth_applications", force: :cascade do |t|
    t.bigint "business_id", null: false
    t.boolean "confidential", default: true, null: false
    t.datetime "created_at", null: false
    t.string "name", null: false
    t.text "redirect_uri", null: false
    t.string "scopes", default: "", null: false
    t.string "secret", null: false
    t.string "uid", null: false
    t.datetime "updated_at", null: false
    t.index ["business_id"], name: "index_oauth_applications_on_business_id", unique: true
    t.index ["uid"], name: "index_oauth_applications_on_uid", unique: true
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

  create_table "stripe_connections", force: :cascade do |t|
    t.text "access_token", null: false
    t.bigint "business_id", null: false
    t.datetime "created_at", null: false
    t.text "refresh_token"
    t.string "stripe_account_id", null: false
    t.datetime "updated_at", null: false
    t.index ["business_id"], name: "index_stripe_connections_on_business_id", unique: true
    t.index ["stripe_account_id"], name: "index_stripe_connections_on_stripe_account_id", unique: true
  end

  create_table "stripe_webhook_deliveries", force: :cascade do |t|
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
    t.index ["status", "created_at"], name: "index_stripe_webhook_deliveries_on_status_and_created_at"
    t.index ["stripe_event_id"], name: "index_stripe_webhook_deliveries_on_stripe_event_id"
  end

  add_foreign_key "notifications", "businesses"
  add_foreign_key "oauth_access_grants", "oauth_applications", column: "application_id"
  add_foreign_key "oauth_access_tokens", "oauth_applications", column: "application_id"
  add_foreign_key "oauth_applications", "businesses"
  add_foreign_key "sms_templates", "businesses"
  add_foreign_key "stripe_connections", "businesses"
end
