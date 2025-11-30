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

ActiveRecord::Schema[7.1].define(version: 2025_11_30_161000) do
  create_table "cryptocurrencies", force: :cascade do |t|
    t.string "cg_id"
    t.string "symbol"
    t.string "name"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.decimal "last_price_change_percentage", precision: 8, scale: 4, default: "0.0", null: false
  end

  create_table "cryptocurrencies_exchanges", force: :cascade do |t|
    t.bigint "cryptocurrency_id", null: false
    t.bigint "exchange_id", null: false
    t.string "market_pair"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["cryptocurrency_id", "exchange_id"], name: "idx_crypto_exchange_unique", unique: true
  end

  create_table "exchanges", force: :cascade do |t|
    t.string "name", null: false
    t.string "slug"
    t.string "source", default: "coingecko", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["name"], name: "index_exchanges_on_name", unique: true
    t.index ["slug"], name: "index_exchanges_on_slug", unique: true
  end

  create_table "job_counters", force: :cascade do |t|
    t.string "name"
    t.integer "count"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
  end

  create_table "players", force: :cascade do |t|
    t.decimal "balance", precision: 20, scale: 2, default: "10500.0", null: false
    t.decimal "invested", precision: 20, scale: 2, default: "0.0", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
  end

  create_table "positions", force: :cascade do |t|
    t.integer "player_id", null: false
    t.integer "cryptocurrency_id", null: false
    t.decimal "entry_price", precision: 20, scale: 10, null: false
    t.datetime "opened_at", null: false
    t.decimal "amount_usd", precision: 20, scale: 2, null: false
    t.decimal "stop_loss_price", precision: 20, scale: 10
    t.decimal "take_profit_price", precision: 20, scale: 10
    t.datetime "closed_at"
    t.decimal "exit_price", precision: 20, scale: 10
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.boolean "is_short", default: false, null: false
    t.decimal "realized_pnl_usd", precision: 20, scale: 2
    t.boolean "pnl_was_capped", default: false, null: false
    t.decimal "pnl_capped_amount", precision: 20, scale: 2
    t.index ["cryptocurrency_id"], name: "index_positions_on_cryptocurrency_id"
    t.index ["is_short"], name: "index_positions_on_is_short"
    t.index ["player_id"], name: "index_positions_on_player_id"
    t.index ["pnl_was_capped"], name: "index_positions_on_pnl_was_capped"
  end

  create_table "price_snapshots", force: :cascade do |t|
    t.integer "cryptocurrency_id", null: false
    t.decimal "price", precision: 20, scale: 10, null: false
    t.string "currency", default: "usd", null: false
    t.datetime "fetched_at"
    t.boolean "initial", default: false, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["cryptocurrency_id", "fetched_at"], name: "index_price_snapshots_on_cryptocurrency_id_and_fetched_at"
    t.index ["cryptocurrency_id"], name: "index_price_snapshots_on_cryptocurrency_id"
  end

  add_foreign_key "cryptocurrencies_exchanges", "cryptocurrencies"
  add_foreign_key "cryptocurrencies_exchanges", "exchanges"
  add_foreign_key "positions", "cryptocurrencies"
  add_foreign_key "positions", "players"
  add_foreign_key "price_snapshots", "cryptocurrencies"
end
