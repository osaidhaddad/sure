# Price of one gram of pure gold or silver on a date, in one currency. The
# nisab is a weight of metal, so its value in money changes every day; the
# calculator reads the price on each day of a hawl.
class ZakatMetalPrice < ApplicationRecord
  METALS = %w[gold silver].freeze
  SOURCES = %w[manual provider].freeze
  TROY_OUNCE_IN_GRAMS = BigDecimal("31.1034768")

  # ISO 4217 codes a forex provider quotes the metals under, per troy ounce.
  PROVIDER_SYMBOLS = { "gold" => "XAU", "silver" => "XAG" }.freeze

  belongs_to :family

  validates :metal, inclusion: { in: METALS }
  validates :source, inclusion: { in: SOURCES }
  validates :date, :currency, presence: true
  validates :price_per_gram, numericality: { greater_than: 0 }
  validates :date, uniqueness: { scope: %i[family_id metal currency] }

  before_validation { self.currency = currency.to_s.upcase.presence }

  scope :chronological, -> { order(:date) }

  # Tries the configured exchange-rate provider for XAU/XAG, which forex
  # providers quote per troy ounce. Returns the saved price, or nil when no
  # provider is configured or it has no quote; the user can then enter one.
  def self.fetch_from_provider(family:, metal:, currency:, date: Date.current)
    provider = ExchangeRate.provider
    return nil if provider.nil?

    response = provider.fetch_exchange_rate(from: PROVIDER_SYMBOLS.fetch(metal), to: currency, date: date)
    return nil unless response.success? && response.data&.rate.to_d.positive?

    price = response.data.rate.to_d / TROY_OUNCE_IN_GRAMS
    record = family.zakat_metal_prices.find_or_initialize_by(metal: metal, currency: currency.to_s.upcase, date: date)
    record.update!(price_per_gram: price.round(6), source: "provider")
    record
  rescue StandardError => e
    Rails.logger.warn("Zakat metal price fetch failed for #{metal}/#{currency}: #{e.message}")
    nil
  end
end
