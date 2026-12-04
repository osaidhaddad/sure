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
