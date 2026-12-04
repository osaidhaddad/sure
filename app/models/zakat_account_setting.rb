# How one account is treated for zakat. Most accounts never need a row: the
# category is inferred from the account type (see .default_category_for). A
# row exists only when the owner confirmed or changed that inference, or
# supplied something the type cannot tell us (gold weight, intent to sell,
# a loan's instalment).
class ZakatAccountSetting < ApplicationRecord
  ASSET_CATEGORIES = %w[
    cash gold silver jewelry trade_goods shares_trading shares_long_term crypto
    receivable_strong receivable_weak retirement_locked retirement_accessible
    personal_use rental_property excluded
  ].freeze
  LIABILITY_CATEGORIES = %w[debt_short debt_long excluded].freeze
  CATEGORIES = (ASSET_CATEGORIES + LIABILITY_CATEGORIES).uniq.freeze
  TRADER_TYPES = %w[managing hoarding].freeze

  RETIREMENT_SUBTYPES = %w[
    401k roth_401k 403b 457b tsp ira roth_ira sep_ira simple_ira sipp
    workplace_pension_uk lisa rrsp lira rrif dpsp prpp pension retirement
  ].freeze
  PERSONAL_PROPERTY_SUBTYPES = %w[single_family_home multi_family_home condominium townhouse second_home apartment].freeze
  RENTAL_PROPERTY_SUBTYPES = %w[investment_property commercial].freeze
  LONG_TERM_LOAN_SUBTYPES = %w[mortgage student auto home_equity business].freeze

  belongs_to :account

  validates :category, inclusion: { in: CATEGORIES }
  validates :account_id, uniqueness: true
  validates :ownership_share, numericality: { greater_than_or_equal_to: 0, less_than_or_equal_to: 1 }
  validates :zakatable_ratio, numericality: { greater_than_or_equal_to: 0, less_than_or_equal_to: 1 }, allow_nil: true
  validates :karat, numericality: { only_integer: true, greater_than_or_equal_to: 1, less_than_or_equal_to: 24 }, allow_nil: true
  validates :metal_grams, :monthly_installment, numericality: { greater_than_or_equal_to: 0 }, allow_nil: true
  validates :trader_type, inclusion: { in: TRADER_TYPES }, allow_nil: true
  validate :category_matches_classification

  normalizes :trader_type, with: ->(value) { value.presence }

  # The treatment we assume when the owner has not said otherwise. Ambiguous
  # types default to the conservative reading and the setup screen asks.
  def self.default_category_for(account)
    subtype = account.subtype.to_s

    case account.accountable_type
    when "Depository"
      subtype == "hsa" ? "retirement_locked" : "cash"
    when "Investment"
      if subtype == "gold" then "gold"
      elsif RETIREMENT_SUBTYPES.include?(subtype) then "retirement_locked"
      else "shares_long_term"
      end
    when "Crypto" then "crypto"
    when "Property"
      RENTAL_PROPERTY_SUBTYPES.include?(subtype) ? "rental_property" : "personal_use"
    when "Vehicle" then "personal_use"
    when "OtherAsset" then "excluded"
    when "Loan"
      LONG_TERM_LOAN_SUBTYPES.include?(subtype) ? "debt_long" : "debt_short"
    when "CreditCard", "OtherLiability" then "debt_short"
    else "excluded"
    end
  end

  # Unsaved settings carrying the inferred defaults, for accounts without a row.
  def self.effective_for(account)
    account.zakat_account_setting || new(account: account, category: default_category_for(account))
  end

  def self.categories_for(account)
    account.liability? ? LIABILITY_CATEGORIES : ASSET_CATEGORIES
  end

  def inferred?
    new_record?
  end

  def purity
    (karat.presence || 24).to_d / 24
  end

  private
    def category_matches_classification
      return if account.nil? || category.blank?
      return if self.class.categories_for(account).include?(category)

      errors.add(:category, :inclusion)
    end
end
