require "test_helper"

class Zakat::EngineTest < ActiveSupport::TestCase
  DAY = Date.new(2026, 6, 1)

  test "cash counts in full" do
    day = engine(holdings: [ holding(category: "cash", value: 10_000) ]).day(DAY)

    assert_equal BigDecimal("10000"), day.pools[:all][:wealth]
    assert_equal :cash, day.items.first.rule
  end

  test "values are converted to the report currency and scaled by the ownership share" do
    holding = holding(category: "cash", value: 1_000, fx: 1.25, share: "0.5")
    assert_equal BigDecimal("625"), engine(holdings: [ holding ]).day(DAY).pools[:all][:wealth]
  end

  test "a missing exchange rate leaves the account out with a warning" do
    holding = holding(category: "cash", value: 1_000, fx: nil)
    item = engine(holdings: [ holding ]).day(DAY).items.first

    assert_equal :exchange_rate_missing, item.warning
    assert_equal BigDecimal("0"), item.zakatable
  end

  test "gold is valued by pure weight at the day's price" do
    holding = holding(category: "gold", value: 1, metal_grams: 100, karat: 18)
    day = engine(holdings: [ holding ], gold: 80).day(DAY)

    assert_equal BigDecimal("6000"), day.pools[:all][:wealth] # 100 g x 18/24 x 80
  end

  test "worn jewellery follows the chosen school" do
    jewelry = holding(category: "jewelry", value: 0, metal_grams: 100)

    assert_equal BigDecimal("8000"), engine(holdings: [ jewelry ], jewelry_zakatable: true).day(DAY).pools[:all][:wealth]
    exempt = engine(holdings: [ jewelry ], jewelry_zakatable: false).day(DAY)
    assert_equal BigDecimal("0"), exempt.pools[:all][:wealth]
    assert_equal :jewelry_exempt, exempt.items.first.rule
  end

  test "long-term shares use the proxy unless the owner set a ratio" do
    assert_equal BigDecimal("2500"), engine(holdings: [ holding(category: "shares_long_term", value: 10_000) ]).day(DAY).pools[:all][:wealth]
    assert_equal BigDecimal("4000"), engine(holdings: [ holding(category: "shares_long_term", value: 10_000, ratio: "0.4") ]).day(DAY).pools[:all][:wealth]
    assert_equal BigDecimal("10000"), engine(holdings: [ holding(category: "shares_trading", value: 10_000) ]).day(DAY).pools[:all][:wealth]
  end

  test "personal property, locked pensions and doubtful debts are not zakatable" do
    holdings = %w[personal_use rental_property retirement_locked receivable_weak excluded].map { |c| holding(category: c, value: 50_000) }
    assert_equal BigDecimal("0"), engine(holdings: holdings).day(DAY).pools[:all][:wealth]
  end

  test "a good receivable counts every year or only once received" do
    receivable = holding(category: "receivable_strong", value: 3_000)
    assert_equal BigDecimal("3000"), engine(holdings: [ receivable ], receivables_policy: "annual").day(DAY).pools[:all][:wealth]
    assert_equal BigDecimal("0"), engine(holdings: [ receivable ], receivables_policy: "on_receipt").day(DAY).pools[:all][:wealth]
  end

  test "a waiting trader's stock is zakated on sale under the Maliki rule" do
    stock = holding(category: "trade_goods", value: 20_000, trader_type: "hoarding")
    assert_equal BigDecimal("0"), engine(holdings: [ stock ], hoarded_trade_policy: "on_sale").day(DAY).pools[:all][:wealth]
    assert_equal BigDecimal("20000"), engine(holdings: [ stock ], hoarded_trade_policy: "annual").day(DAY).pools[:all][:wealth]
  end

  test "a minor's account follows the school" do
    savings = holding(category: "cash", value: 9_000, minor: true)
    assert_equal BigDecimal("0"), engine(holdings: [ savings ], minors_exempt: true).day(DAY).pools[:all][:wealth]
    assert_equal BigDecimal("9000"), engine(holdings: [ savings ], minors_exempt: false).day(DAY).pools[:all][:wealth]
  end

  test "debt policies" do
    cash = holding(category: "cash", value: 50_000)
    card = holding(category: "debt_short", value: 2_000, liability: true)
    mortgage = holding(category: "debt_long", value: 200_000, liability: true, installment: 1_500)

    wealth = ->(policy) { engine(holdings: [ cash, card, mortgage ], debt_policy: policy).day(DAY).pools[:all][:wealth] }

    assert_equal BigDecimal("50000"), wealth.call("none")
    assert_equal BigDecimal("30000"), wealth.call("twelve_months") # 50,000 - 2,000 - 12 x 1,500
    assert_equal BigDecimal("46500"), wealth.call("due_only")      # 50,000 - 2,000 - 1,500
    assert_equal BigDecimal("0"), wealth.call("all")                # the mortgage absorbs everything
  end

  test "a long-term debt without an instalment is not deducted and is flagged" do
    mortgage = holding(category: "debt_long", value: 200_000, liability: true)
    day = engine(holdings: [ holding(category: "cash", value: 10_000), mortgage ], debt_policy: "twelve_months").day(DAY)

    assert_equal BigDecimal("10000"), day.pools[:all][:wealth]
    assert_equal :installment_missing, day.items.last.warning
  end

  test "the Maliki rule lets debts reduce only cash, gold and silver" do
    holdings = [
      holding(category: "cash", value: 5_000),
      holding(category: "shares_trading", value: 40_000),
      holding(category: "debt_short", value: 30_000, liability: true)
    ]
    day = engine(holdings: holdings, debt_policy: "cash_only").day(DAY)

    assert_equal BigDecimal("5000"), day.deduction
    assert_equal BigDecimal("40000"), day.pools[:all][:wealth]
  end

  test "an overdraft follows the debt rule instead of reducing the total" do
    holdings = [ holding(category: "cash", value: 10_000), holding(category: "cash", value: -1_500) ]

    not_deducted = engine(holdings: holdings, debt_policy: "none").day(DAY)
    assert_equal BigDecimal("10000"), not_deducted.pools[:all][:wealth]
    assert_equal :overdraft_not_deducted, not_deducted.items.last.rule

    deducted = engine(holdings: holdings, debt_policy: "twelve_months").day(DAY)
    assert_equal BigDecimal("8500"), deducted.pools[:all][:wealth]
    assert_equal :overdraft_deducted, deducted.items.last.rule
  end

  test "an overdraft does not count as losing the assets under the Hanafi hawl" do
    holdings = [ holding(category: "cash", value: 10_000), holding(category: "cash", value: -20_000) ]
    day = engine(holdings: holdings, debt_policy: "all").day(DAY)

    assert_equal BigDecimal("0"), day.pools[:all][:wealth]
    assert_equal BigDecimal("10000"), day.pools[:all][:gross]
  end

  test "silver by weight ignores karat" do
    silver = holding(category: "silver", value: 0, metal_grams: 1_000, karat: 18)
    assert_equal BigDecimal("1000"), engine(holdings: [ silver ], silver: 1).day(DAY).pools[:all][:wealth]
  end

  test "nisab bases" do
    rules = ->(basis) { engine(holdings: [], basis: basis, gold: 100, silver: "1.2") }

    assert_equal BigDecimal("8500"), rules.call("gold").nisab_for(:all, DAY)
    assert_equal BigDecimal("714"), rules.call("silver").nisab_for(:all, DAY)
    assert_equal BigDecimal("714"), rules.call("lower").nisab_for(:all, DAY)
  end

  test "an unknown metal price leaves the nisab unknown" do
    assert_nil engine(holdings: [], basis: "lower", gold: 100, silver: nil).nisab_for(:all, DAY)
  end

  test "without combining, gold and money are measured against their own nisab" do
    holdings = [ holding(category: "gold", value: 0, metal_grams: 50), holding(category: "cash", value: 3_000) ]
    day = engine(holdings: holdings, combine: false, gold: 100, silver: 1, basis: "silver").day(DAY)

    assert_equal BigDecimal("5000"), day.pools[:gold][:wealth]
    assert_equal BigDecimal("8500"), day.pools[:gold][:nisab]
    assert_equal BigDecimal("3000"), day.pools[:money][:wealth]
    assert_equal BigDecimal("595"), day.pools[:money][:nisab]
  end

  private
    def engine(holdings:, basis: "gold", gold: 80, silver: 1, jewelry_zakatable: false, combine: true,
               debt_policy: "none", receivables_policy: "annual", hoarded_trade_policy: "annual", minors_exempt: false)
      rules = Zakat::Engine::Rules.new(
        nisab_basis: basis, nisab_gold_grams: 85, nisab_silver_grams: 595, hawl_mode: "continuous",
        acquisition_mode: "anniversary", jewelry_zakatable: jewelry_zakatable, combine_gold_silver: combine,
        debt_policy: debt_policy, receivables_policy: receivables_policy, hoarded_trade_policy: hoarded_trade_policy,
        minors_exempt: minors_exempt, rate: BigDecimal("0.025"), end_for: ->(date) { date + 354 }
      )
      Zakat::Engine.new(rules: rules, holdings: holdings, gold_price: price(gold), silver_price: price(silver))
    end

    def price(value)
      Zakat::Series.new(value.nil? ? [] : [ [ DAY - 30, value ] ], before_first: :earliest)
    end

    def holding(category:, value:, fx: 1, share: 1, liability: false, metal_grams: nil, karat: nil, ratio: nil,
                installment: nil, trader_type: nil, minor: false)
      Zakat::Engine::Holding.new(
        id: SecureRandom.uuid, name: category, liability: liability, category: category, ownership_share: share.to_d,
        zakatable_ratio: ratio&.to_d, metal_grams: metal_grams&.to_d, karat: karat, monthly_installment: installment&.to_d,
        trader_type: trader_type, held_for_minor: minor,
        values: Zakat::Series.new([ [ DAY - 10, value ] ]),
        fx: Zakat::Series.new(fx.nil? ? [] : [ [ DAY - 10, fx ] ], before_first: :earliest)
      )
    end
end
