# Values every account for zakat on a given day and adds the results up into
# the pools whose hawl the HawlTracker follows. Pure Ruby: the Calculator
# loads plain values from the database and hands them over, so every rule
# here can be tested without one.
#
# Every figure carries the key of the rule that produced it, which the report
# shows next to the amount together with its source.
class Zakat::Engine
  Rules = Data.define(
    :nisab_basis, :nisab_gold_grams, :nisab_silver_grams, :hawl_mode, :acquisition_mode,
    :jewelry_zakatable, :combine_gold_silver, :debt_policy, :receivables_policy,
    :hoarded_trade_policy, :minors_exempt, :rate, :end_for
  )

  # One account as the engine sees it. +values+ and +fx+ are Zakat::Series in
  # the account's own currency and to the report currency.
  Holding = Data.define(
    :id, :name, :liability, :category, :ownership_share, :zakatable_ratio, :metal_grams,
    :karat, :monthly_installment, :trader_type, :held_for_minor, :values, :fx
  ) do
    def purity
      (karat.presence || 24).to_d / 24
    end
  end

  LineItem = Data.define(:holding_id, :name, :category, :pool, :native_value, :value, :zakatable, :deduction, :ratio, :rule, :sources, :warning)

  Day = Data.define(:date, :pools, :items, :deduction) do
    def total_wealth = pools.values.sum { |pool| pool[:wealth] }
  end

  POOLS_COMBINED = %i[all].freeze
  POOLS_SEPARATE = %i[money gold silver].freeze

  # Categories that are money in the sense of the Maliki rule that debts
  # reduce only gold, silver and cash ("al-'ayn").
  CASH_LIKE = %w[cash gold silver jewelry receivable_strong].freeze

  attr_reader :rules, :holdings, :gold_price, :silver_price

  def initialize(rules:, holdings:, gold_price:, silver_price:)
    @rules = rules
    @holdings = holdings
    @gold_price = gold_price
    @silver_price = silver_price
  end

  def pool_names
    rules.combine_gold_silver ? POOLS_COMBINED : POOLS_SEPARATE
  end

  def day(date)
    items = holdings.map { |holding| value(holding, date) }
    assets = items.reject(&:deduction)
    debts = items.select(&:deduction)

    deduction = debts.sum { |item| item.deduction || 0 }.to_d
    if rules.debt_policy == "cash_only"
      cash_like = assets.select { |item| CASH_LIKE.include?(item.category) }.sum(&:zakatable)
      deduction = [ deduction, cash_like ].min
    end

    pools = pool_names.index_with do |pool|
      { gross: assets.select { |item| item.pool == pool }.sum(&:zakatable).to_d, nisab: nisab_for(pool, date) }
    end

    remaining = deduction
    deduction_order.each do |pool|
      next unless pools.key?(pool)

      taken = [ remaining, pools[pool][:gross] ].min
      pools[pool][:deducted] = taken
      remaining -= taken
    end
    pools.each_value do |pool|
      pool[:deducted] ||= 0.to_d
      pool[:wealth] = [ pool[:gross] - pool[:deducted], 0 ].max
    end

    Day.new(date: date, pools: pools, items: items, deduction: deduction)
  end

  # Nisab in the report currency on +date+, or nil when the metal price it
  # depends on is unknown. A nil nisab never starts a hawl.
  def nisab_for(pool, date)
    gold = gold_price.at(date)&.*(rules.nisab_gold_grams.to_d)
    silver = silver_price.at(date)&.*(rules.nisab_silver_grams.to_d)

    case pool
    when :gold then gold
    when :silver then silver
    else
      case rules.nisab_basis
      when "gold" then gold
      when "silver" then silver
      else gold && silver ? [ gold, silver ].min : nil
      end
    end
  end

  private
    def deduction_order
      rules.combine_gold_silver ? %i[all] : %i[money gold silver]
    end

    def pool_for(category)
      return :all if rules.combine_gold_silver

      case category
      when "gold", "jewelry" then :gold
      when "silver" then :silver
      else :money
      end
    end

    def value(holding, date)
      fx = holding.fx.at(date)
      native = holding.values.at(date) || 0.to_d
      share = holding.ownership_share.to_d
      converted = fx && (native * fx * share)

      holding.liability ? debt_item(holding, native, converted, fx, date) : asset_item(holding, native, converted, date)
    end

    def asset_item(holding, native, converted, date)
      # A negative asset balance (an overdraft) is money owed, so it follows
      # the debt rule of the school instead of silently reducing the total.
      return overdraft_item(holding, native, converted) if converted&.negative?

      if holding.held_for_minor && rules.minors_exempt
        return item(holding, native, converted, 0, rule: :minor_exempt, sources: %i[minors])
      end

      case holding.category
      when "cash"
        item(holding, native, converted, 1, rule: :cash, sources: %i[paper_money])
      when "gold", "silver"
        metal_item(holding, native, converted, date, zakatable: true)
      when "jewelry"
        metal_item(holding, native, converted, date, zakatable: rules.jewelry_zakatable)
      when "trade_goods"
        if holding.trader_type == "hoarding" && rules.hoarded_trade_policy == "on_sale"
          item(holding, native, converted, 0, rule: :trade_on_sale, sources: %i[trade_goods])
        else
          item(holding, native, converted, 1, rule: :trade_annual, sources: %i[trade_goods])
        end
      when "shares_trading"
        item(holding, native, converted, 1, rule: :shares_trading, sources: %i[shares shares_trading])
      when "shares_long_term"
        ratio = holding.zakatable_ratio || Zakat::Rules::DEFAULT_LONG_TERM_SHARE_RATIO
        item(holding, native, converted, ratio, rule: :shares_long_term, sources: %i[shares shares_proxy])
      when "crypto"
        item(holding, native, converted, 1, rule: :crypto, sources: %i[crypto])
      when "receivable_strong"
        if rules.receivables_policy == "annual"
          item(holding, native, converted, 1, rule: :receivable_annual, sources: %i[receivables])
        else
          item(holding, native, converted, 0, rule: :receivable_on_receipt, sources: %i[receivables])
        end
      when "receivable_weak"
        item(holding, native, converted, 0, rule: :receivable_weak, sources: %i[receivables])
      when "retirement_locked"
        item(holding, native, converted, 0, rule: :retirement_locked, sources: %i[retirement])
      when "retirement_accessible"
        item(holding, native, converted, holding.zakatable_ratio || 1, rule: :retirement_accessible, sources: %i[retirement])
      when "personal_use"
        item(holding, native, converted, 0, rule: :personal_use, sources: %i[fixed_assets])
      when "rental_property"
        item(holding, native, converted, 0, rule: :rental_property, sources: %i[rental])
      else
        item(holding, native, converted, 0, rule: :excluded, sources: [])
      end
    end

    # Gold and silver are valued by weight when the weight is known, so the
    # value follows the metal price rather than a balance typed in once.
    def metal_item(holding, native, converted, date, zakatable:)
      price = holding.category == "silver" ? silver_price.at(date) : gold_price.at(date)
      jewelry = holding.category == "jewelry"
      rule = if !zakatable then :jewelry_exempt
      elsif jewelry then :jewelry_zakatable
      else :metal
      end
      sources = jewelry ? %i[jewelry gold_weight] : %i[gold_weight]

      if holding.metal_grams.present?
        if price.nil?
          return item(holding, native, nil, zakatable ? 1 : 0, rule: rule, sources: sources, warning: :metal_price_missing)
        end

        # Karat applies to gold; a silver weight is taken as pure silver.
        purity = holding.category == "silver" ? 1.to_d : holding.purity
        value = holding.metal_grams.to_d * purity * price * holding.ownership_share.to_d
        LineItem.new(
          holding_id: holding.id, name: holding.name, category: holding.category, pool: pool_for(holding.category),
          native_value: native, value: value, zakatable: zakatable ? value : 0.to_d, deduction: nil,
          ratio: zakatable ? 1.to_d : 0.to_d, rule: rule, sources: sources, warning: nil
        )
      else
        warning = jewelry && zakatable ? :metal_weight_missing : nil
        item(holding, native, converted, zakatable ? 1 : 0, rule: rule, sources: sources, warning: warning)
      end
    end

    def debt_item(holding, native, converted, fx, date)
      if holding.category == "excluded"
        return debt(holding, native, converted, 0, rule: :excluded, sources: [])
      end

      owed = converted.nil? ? nil : [ converted, 0 ].max
      instalment = holding.monthly_installment && fx && holding.monthly_installment.to_d * fx * holding.ownership_share.to_d
      long = holding.category == "debt_long"

      case rules.debt_policy
      when "none"
        debt(holding, native, converted, 0, rule: :debts_not_deducted, sources: %i[debts])
      when "all", "cash_only"
        debt(holding, native, converted, owed, rule: :"debts_#{rules.debt_policy}", sources: %i[debts])
      when "twelve_months", "due_only"
        months = rules.debt_policy == "twelve_months" ? 12 : 1
        sources = rules.debt_policy == "twelve_months" ? %i[debts debts_twelve_months] : %i[debts debts_due_only]
        if !long
          debt(holding, native, converted, owed, rule: :debts_short, sources: sources)
        elsif instalment.nil?
          debt(holding, native, converted, 0, rule: :"debts_#{rules.debt_policy}", sources: sources, warning: :installment_missing)
        else
          capped = owed && [ owed, instalment * months ].min
          debt(holding, native, converted, capped, rule: :"debts_#{rules.debt_policy}", sources: sources)
        end
      end
    end

    def overdraft_item(holding, native, converted)
      owed = -converted
      if rules.debt_policy == "none"
        debt(holding, native, converted, 0, rule: :overdraft_not_deducted, sources: %i[debts])
      else
        debt(holding, native, converted, owed, rule: :overdraft_deducted, sources: %i[debts])
      end
    end

    def item(holding, native, converted, ratio, rule:, sources:, warning: nil)
      warning ||= :exchange_rate_missing if converted.nil?
      ratio = ratio.to_d
      LineItem.new(
        holding_id: holding.id, name: holding.name, category: holding.category, pool: pool_for(holding.category),
        native_value: native, value: converted, zakatable: converted.nil? ? 0.to_d : (converted * ratio),
        deduction: nil, ratio: ratio, rule: rule, sources: sources, warning: warning
      )
    end

    def debt(holding, native, converted, deduction, rule:, sources:, warning: nil)
      warning ||= :exchange_rate_missing if converted.nil?
      LineItem.new(
        holding_id: holding.id, name: holding.name, category: holding.category, pool: nil,
        native_value: native, value: converted, zakatable: 0.to_d, deduction: (deduction || 0).to_d,
        ratio: nil, rule: rule, sources: sources, warning: warning
      )
    end
end
