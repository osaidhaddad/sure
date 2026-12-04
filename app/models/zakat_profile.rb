# A user's zakat settings. Zakat is an individual obligation, so the profile
# belongs to a user rather than to the family.
#
# Every point on which the schools of law differ is one column here. A preset
# writes a coherent set of values for those columns; the user can then change
# any of them, which marks the profile as "custom". See docs/zakat.md for the
# sources behind each preset value.
class ZakatProfile < ApplicationRecord
  PRESET_NAMES = %w[hanafi maliki shafii hanbali aaoifi].freeze
  PRESETS_WITH_CUSTOM = (PRESET_NAMES + %w[custom]).freeze

  RULE_ATTRIBUTES = %i[
    nisab_basis hawl_mode acquisition_mode jewelry_zakatable combine_gold_silver
    debt_policy receivables_policy hoarded_trade_policy minors_exempt
  ].freeze

  PRESETS = {
    "hanafi" => {
      nisab_basis: "lower", hawl_mode: "endpoints", acquisition_mode: "anniversary",
      jewelry_zakatable: true, combine_gold_silver: true, debt_policy: "twelve_months",
      receivables_policy: "on_receipt", hoarded_trade_policy: "annual", minors_exempt: true
    },
    "maliki" => {
      nisab_basis: "lower", hawl_mode: "continuous", acquisition_mode: "strict",
      jewelry_zakatable: false, combine_gold_silver: true, debt_policy: "cash_only",
      receivables_policy: "on_receipt", hoarded_trade_policy: "on_sale", minors_exempt: false
    },
    "shafii" => {
      nisab_basis: "lower", hawl_mode: "continuous", acquisition_mode: "strict",
      jewelry_zakatable: false, combine_gold_silver: false, debt_policy: "none",
      receivables_policy: "annual", hoarded_trade_policy: "annual", minors_exempt: false
    },
    "hanbali" => {
      nisab_basis: "lower", hawl_mode: "continuous", acquisition_mode: "strict",
      jewelry_zakatable: false, combine_gold_silver: true, debt_policy: "all",
      receivables_policy: "on_receipt", hoarded_trade_policy: "annual", minors_exempt: false
    },
    "aaoifi" => {
      nisab_basis: "gold", hawl_mode: "continuous", acquisition_mode: "anniversary",
      jewelry_zakatable: false, combine_gold_silver: true, debt_policy: "twelve_months",
      receivables_policy: "annual", hoarded_trade_policy: "annual", minors_exempt: false
    }
  }.freeze

  NISAB_BASES = %w[gold silver lower].freeze
  YEAR_TYPES = %w[lunar solar].freeze
  HAWL_MODES = %w[continuous endpoints].freeze
  ACQUISITION_MODES = %w[anniversary strict].freeze
  DEBT_POLICIES = %w[all cash_only twelve_months due_only none].freeze
  RECEIVABLES_POLICIES = %w[annual on_receipt].freeze
  HOARDED_TRADE_POLICIES = %w[annual on_sale].freeze

  belongs_to :user

  validates :preset, inclusion: { in: PRESETS_WITH_CUSTOM }
  validates :nisab_basis, inclusion: { in: NISAB_BASES }
  validates :year_type, inclusion: { in: YEAR_TYPES }
  validates :hawl_mode, inclusion: { in: HAWL_MODES }
  validates :acquisition_mode, inclusion: { in: ACQUISITION_MODES }
  validates :debt_policy, inclusion: { in: DEBT_POLICIES }
  validates :receivables_policy, inclusion: { in: RECEIVABLES_POLICIES }
  validates :hoarded_trade_policy, inclusion: { in: HOARDED_TRADE_POLICIES }
  validates :nisab_gold_grams, :nisab_silver_grams, numericality: { greater_than: 0 }
  validates :currency, presence: true

  before_validation :normalize_currency

  def self.build_for(user, preset: "aaoifi")
    new(user: user, currency: user.family.primary_currency_code).tap { |profile| profile.apply_preset(preset) }
  end

  # Writes the preset's values. A preset only sets the rule columns; the
  # nisab weights, year type and currency are independent of the school.
  def apply_preset(name)
    name = name.to_s
    return unless PRESETS.key?(name)

    assign_attributes(PRESETS.fetch(name).merge(preset: name))
  end

  # The preset whose rule values match this profile exactly, if any.
  def matching_preset
    PRESETS.find { |_name, values| values.all? { |key, value| public_send(key) == value } }&.first
  end

  def lunar?
    year_type == "lunar"
  end

  def rate
    lunar? ? Zakat::Rules::LUNAR_RATE : Zakat::Rules::SOLAR_RATE
  end

  # The anniversary of a hawl that starts on +date+.
  def hawl_end_for(date)
    lunar? ? Zakat::HijriDate.from_date(date).next_year.to_date : date.next_year
  end

  private
    def normalize_currency
      self.currency = currency.to_s.upcase.presence
    end
end
