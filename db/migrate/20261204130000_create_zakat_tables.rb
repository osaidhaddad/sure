# Zakat feature tables. Nothing here stores a computed zakat figure: the
# report is derived from daily balances on every request, so edits and
# backdated imports can never leave a stale amount behind.
class CreateZakatTables < ActiveRecord::Migration[8.1]
  def change
    create_table :zakat_profiles, id: :uuid do |t|
      t.references :user, null: false, foreign_key: true, type: :uuid, index: { unique: true }
      t.string :preset, null: false, default: "aaoifi"
      t.string :currency, null: false
      t.string :nisab_basis, null: false, default: "gold"
      t.decimal :nisab_gold_grams, precision: 10, scale: 4, null: false, default: 85
      t.decimal :nisab_silver_grams, precision: 10, scale: 4, null: false, default: 595
      t.string :year_type, null: false, default: "lunar"
      t.string :hawl_mode, null: false, default: "continuous"
      t.string :acquisition_mode, null: false, default: "anniversary"
      t.boolean :jewelry_zakatable, null: false, default: false
      t.boolean :combine_gold_silver, null: false, default: true
      t.string :debt_policy, null: false, default: "twelve_months"
      t.string :receivables_policy, null: false, default: "annual"
      t.string :hoarded_trade_policy, null: false, default: "annual"
      t.boolean :minors_exempt, null: false, default: false
      t.timestamps
    end

    add_check_constraint :zakat_profiles, "preset IN ('hanafi','maliki','shafii','hanbali','aaoifi','custom')", name: "zakat_profiles_preset_known"
    add_check_constraint :zakat_profiles, "nisab_basis IN ('gold','silver','lower')", name: "zakat_profiles_nisab_basis_known"
    add_check_constraint :zakat_profiles, "year_type IN ('lunar','solar')", name: "zakat_profiles_year_type_known"
    add_check_constraint :zakat_profiles, "hawl_mode IN ('continuous','endpoints')", name: "zakat_profiles_hawl_mode_known"
    add_check_constraint :zakat_profiles, "acquisition_mode IN ('anniversary','strict')", name: "zakat_profiles_acquisition_mode_known"
    add_check_constraint :zakat_profiles, "debt_policy IN ('all','cash_only','twelve_months','due_only','none')", name: "zakat_profiles_debt_policy_known"
    add_check_constraint :zakat_profiles, "receivables_policy IN ('annual','on_receipt')", name: "zakat_profiles_receivables_policy_known"
    add_check_constraint :zakat_profiles, "hoarded_trade_policy IN ('annual','on_sale')", name: "zakat_profiles_hoarded_trade_policy_known"
    add_check_constraint :zakat_profiles, "nisab_gold_grams > 0 AND nisab_silver_grams > 0", name: "zakat_profiles_nisab_grams_positive"

    create_table :zakat_account_settings, id: :uuid do |t|
      t.references :account, null: false, foreign_key: { on_delete: :cascade }, type: :uuid, index: { unique: true }
      t.string :category, null: false
      t.decimal :ownership_share, precision: 5, scale: 4, null: false, default: 1
      t.decimal :zakatable_ratio, precision: 5, scale: 4
      t.decimal :metal_grams, precision: 14, scale: 4
      t.integer :karat
      t.decimal :monthly_installment, precision: 19, scale: 4
      t.string :trader_type
      t.boolean :held_for_minor, null: false, default: false
      t.timestamps
    end

    add_check_constraint :zakat_account_settings, "ownership_share >= 0 AND ownership_share <= 1", name: "zakat_account_settings_share_range"
    add_check_constraint :zakat_account_settings, "zakatable_ratio IS NULL OR (zakatable_ratio >= 0 AND zakatable_ratio <= 1)", name: "zakat_account_settings_ratio_range"
    add_check_constraint :zakat_account_settings, "karat IS NULL OR (karat >= 1 AND karat <= 24)", name: "zakat_account_settings_karat_range"
    add_check_constraint :zakat_account_settings, "metal_grams IS NULL OR metal_grams >= 0", name: "zakat_account_settings_grams_non_negative"
    add_check_constraint :zakat_account_settings, "monthly_installment IS NULL OR monthly_installment >= 0", name: "zakat_account_settings_installment_non_negative"
    add_check_constraint :zakat_account_settings, "trader_type IS NULL OR trader_type IN ('managing','hoarding')", name: "zakat_account_settings_trader_type_known"

    create_table :zakat_metal_prices, id: :uuid do |t|
      t.references :family, null: false, foreign_key: { on_delete: :cascade }, type: :uuid
      t.string :metal, null: false
      t.string :currency, null: false
      t.date :date, null: false
      t.decimal :price_per_gram, precision: 19, scale: 6, null: false
      t.string :source, null: false, default: "manual"
      t.timestamps
    end

    add_index :zakat_metal_prices, %i[family_id metal currency date], unique: true, name: "index_zakat_metal_prices_unique_day"
    add_check_constraint :zakat_metal_prices, "metal IN ('gold','silver')", name: "zakat_metal_prices_metal_known"
    add_check_constraint :zakat_metal_prices, "price_per_gram > 0", name: "zakat_metal_prices_price_positive"
    add_check_constraint :zakat_metal_prices, "source IN ('manual','provider')", name: "zakat_metal_prices_source_known"

    create_table :zakat_payments, id: :uuid do |t|
      t.references :user, null: false, foreign_key: { on_delete: :cascade }, type: :uuid
      t.decimal :amount, precision: 19, scale: 4, null: false
      t.string :currency, null: false
      t.date :paid_on, null: false
      t.date :hawl_end_on
      t.text :notes
      t.timestamps
    end

    add_index :zakat_payments, %i[user_id paid_on]
    add_check_constraint :zakat_payments, "amount > 0", name: "zakat_payments_amount_positive"
  end
end
