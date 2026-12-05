require "test_helper"

class Zakat::CalculatorTest < ActiveSupport::TestCase
  setup do
    @family = families(:empty)
    @user = users(:empty)
    @today = Date.new(2026, 12, 4)
    @profile = ZakatProfile.build_for(@user, preset: "shafii")
    @profile.update!(currency: "USD", nisab_basis: "gold")
    add_price("gold", 100, @today - 900)
    add_price("silver", 1, @today - 900)
  end

  test "a full hawl of savings above the nisab is due at 2.5%" do
    savings = create_account("Savings", Depository.new)
    set_balance(savings, @today - 400, 20_000)

    report = calculate

    due = report.due_hawls.first
    assert due, "expected a completed hawl"
    assert_equal BigDecimal("500"), due.hawl.zakat
    assert_equal :due, report.status
  end

  test "a backdated withdrawal that dips below the nisab restarts the hawl" do
    savings = create_account("Savings", Depository.new)
    set_balance(savings, @today - 400, 20_000)
    assert calculate.due_hawls.any?

    # What a backdated transaction leaves behind once the account re-syncs.
    set_balance(savings, @today - 200, 3_000)
    set_balance(savings, @today - 199, 20_000)

    report = calculate
    assert_empty report.due_hawls
    assert_equal @today - 199, report.current_hawls.first.start_on
    assert report.events.any? { |event| event.kind == :broken && event.date == @today - 200 }
  end

  test "the same dip does not restart the hawl under the Hanafi preset" do
    @profile.apply_preset("hanafi")
    @profile.update!(nisab_basis: "gold")
    savings = create_account("Savings", Depository.new)
    set_balance(savings, @today - 400, 20_000)
    set_balance(savings, @today - 200, 3_000)
    set_balance(savings, @today - 199, 20_000)

    assert calculate.due_hawls.any?
  end

  test "only accounts the user owns are counted" do
    mine = create_account("Mine", Depository.new)
    theirs = create_account("Theirs", Depository.new, owner: users(:sso_only))
    set_balance(mine, @today - 10, 1_000)
    set_balance(theirs, @today - 10, 50_000)

    report = calculate
    assert_equal [ mine.id ], report.items_today.map(&:holding_id)
    assert_equal BigDecimal("1000"), report.wealth_today
  end

  test "account settings change the treatment" do
    shares = create_account("Brokerage", Investment.new)
    set_balance(shares, @today - 10, 10_000)
    assert_equal BigDecimal("2500"), calculate.wealth_today

    shares.create_zakat_account_setting!(category: "shares_trading")
    assert_equal BigDecimal("10000"), calculate.wealth_today
  end

  test "foreign currency accounts are converted at the day's rate" do
    euros = create_account("Euro savings", Depository.new, currency: "EUR")
    set_balance(euros, @today - 10, 1_000)
    ExchangeRate.create!(from_currency: "EUR", to_currency: "USD", date: @today - 20, rate: 1.1)

    assert_equal BigDecimal("1100"), calculate.wealth_today
  end

  test "without prices the report asks for them" do
    @family.zakat_metal_prices.delete_all
    savings = create_account("Savings", Depository.new)
    set_balance(savings, @today - 10, 1_000)

    report = calculate
    assert_equal :needs_metal_price, report.status
    assert_includes report.warnings.map(&:first), :metal_price_missing
  end

  test "payments settle a completed hawl" do
    savings = create_account("Savings", Depository.new)
    set_balance(savings, @today - 400, 20_000)
    end_on = calculate.due_hawls.first.hawl.end_on

    @user.zakat_payments.create!(amount: 500, currency: "USD", paid_on: @today, hawl_end_on: end_on)

    report = calculate
    assert report.due_hawls.first.settled?
    assert_equal BigDecimal("0"), report.outstanding
  end

  test "monthly breakdown covers twelve month ends" do
    savings = create_account("Savings", Depository.new)
    set_balance(savings, @today - 400, 24_000)

    months = calculate.monthly
    assert_equal 12, months.size
    assert_equal BigDecimal("50"), months.last.set_aside # 24,000 x 2.5% / 12
  end

  test "a closed account still counts in the history of the hawl" do
    old_bank = create_account("Old bank", Depository.new)
    new_bank = create_account("New bank", Depository.new)
    set_balance(old_bank, @today - 400, 20_000)
    set_balance(old_bank, @today - 100, 0)
    set_balance(new_bank, @today - 100, 20_000)
    old_bank.update_columns(status: "disabled")

    report = calculate

    assert report.due_hawls.any?, "moving money between banks must not break the hawl"
    assert_not_includes report.items_today.map(&:holding_id), old_bank.id, "an empty closed account is not listed today"
  end

  test "an account without an owner is reported by the family's default owner" do
    orphan = create_account("Orphaned savings", Depository.new)
    set_balance(orphan, @today - 10, 4_000)
    orphan.update_columns(owner_id: nil)

    assert_includes calculate.items_today.map(&:holding_id), orphan.id
    assert_not Zakat::Ownership.accounts_for(users(:sso_only)).exists?(id: orphan.id)
  end

  test "one payment is not counted twice when separate pools complete the same day" do
    @profile.update!(combine_gold_silver: false, nisab_basis: "silver")
    savings = create_account("Savings", Depository.new)
    gold = create_account("Gold", OtherAsset.new)
    gold.create_zakat_account_setting!(category: "gold", metal_grams: 200)
    set_balance(savings, @today - 400, 20_000)
    set_balance(gold, @today - 400, 1)

    report = calculate
    completed = report.due_hawls
    assert_equal 2, completed.map(&:pool).uniq.size
    end_on = completed.first.hawl.end_on
    total_due = completed.sum { |due| due.hawl.zakat }

    @user.zakat_payments.create!(amount: completed.first.hawl.zakat, currency: "USD", paid_on: @today, hawl_end_on: end_on)

    report = calculate
    assert_equal total_due - completed.first.hawl.zakat, report.outstanding
  end

  test "the monthly set-aside leaves out a pool below its own nisab" do
    @profile.update!(combine_gold_silver: false, nisab_basis: "silver")
    savings = create_account("Savings", Depository.new)
    gold = create_account("Gold", OtherAsset.new)
    gold.create_zakat_account_setting!(category: "gold", metal_grams: 10) # 1,000 < 8,500 gold nisab
    set_balance(savings, @today - 400, 12_000)
    set_balance(gold, @today - 400, 1)

    assert_equal BigDecimal("25"), calculate.monthly.last.set_aside # 12,000 x 2.5% / 12
  end

  test "records older than the lookback window are flagged" do
    savings = create_account("Savings", Depository.new)
    set_balance(savings, @today - (Zakat::Rules::LOOKBACK_DAYS + 30), 20_000)

    assert_includes calculate.warnings.map(&:first), :history_truncated
  end

  private
    def calculate
      Zakat::Calculator.new(@user.reload, as_of: @today).report
    end

    def create_account(name, accountable, owner: @user, currency: "USD")
      @family.accounts.create!(name: name, balance: 0, currency: currency, accountable: accountable, owner: owner)
    end

    def set_balance(account, date, amount)
      account.balances.where(date: date).delete_all
      account.balances.create!(date: date, balance: amount, start_cash_balance: amount, currency: account.currency)
    end

    def add_price(metal, price, date)
      @family.zakat_metal_prices.create!(metal: metal, currency: "USD", date: date, price_per_gram: price)
    end
end
