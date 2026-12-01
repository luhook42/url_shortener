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

ActiveRecord::Schema[8.1].define(version: 20_261_201_224_126) do
  # These are extensions that must be enabled in order to support this database
  enable_extension 'pg_catalog.plpgsql'

  create_table 'links', force: :cascade do |t|
    t.integer 'click_count', default: 0, null: false
    t.datetime 'created_at', null: false
    t.string 'long_url', null: false
    t.string 'short_code', null: false
    t.datetime 'updated_at', null: false
    t.bigint 'user_id'
    t.index ['short_code'], name: 'index_links_on_short_code', unique: true
    t.index ['user_id'], name: 'index_links_on_user_id'
    t.check_constraint 'length(long_url::text) <= 8000', name: 'links_long_url_length'
    t.check_constraint "long_url::text ~* '^https?://'::text", name: 'links_long_url_http'
    t.check_constraint "short_code::text ~ '^[a-zA-Z0-9]{7}$'::text", name: 'links_short_code_format'
  end

  create_table 'users', force: :cascade do |t|
    t.datetime 'created_at', null: false
    t.string 'email', null: false
    t.string 'password_digest', null: false
    t.integer 'session_version', default: 0, null: false
    t.datetime 'updated_at', null: false
    t.index ['email'], name: 'index_users_on_email', unique: true
    t.check_constraint 'email::text = lower(email::text)', name: 'users_email_lowercase'
  end

  add_foreign_key 'links', 'users'
end
