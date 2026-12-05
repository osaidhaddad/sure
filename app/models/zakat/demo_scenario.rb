# Loads a worked example for demonstrating the zakat feature:
#
#   bin/rails "zakat:demo[user@example.com]"
#
# The accounts are built from real entries (opening balances and dated
# transactions) and their balances are materialized the same way a sync does,
# so editing any of these transactions in the app changes the zakat report
# exactly as it would for real data.
#
# The story: a salary account and savings, a medical bill seven months ago
# that briefly empties both, an insurance refund a few days later, then gold
# coins, shares and crypto bought afterwards. Worn jewellery, a home, a
# mortgage and a credit card complete the picture. Under the majority view
# the medical bill breaks the hawl; under the Hanafi view it does not.
#
# Metal prices are illustrative demo values, not market data.
class Zakat::DemoScenario
  PREFIX = "Zakat demo · ".freeze

  attr_reader :user, :today

  def initialize(user, today: Date.current)
    @user = user
    @today = today
  end

  def family
    user.family
  end

  def currency
    family.primary_currency_code
  end

  def load!
    clear!

    accounts = ActiveRecord::Base.transaction do
      created = build_accounts
      add_metal_prices
      created
    end

    accounts.each { |account| Balance::Materializer.new(account.reload, strategy: :forward).materialize_balances }
    accounts
  end

  def clear!
    family.accounts.where(owner_id: user.id).where("name LIKE ?", "#{PREFIX}%").find_each(&:destroy!)
    family.zakat_metal_prices.where(currency: currency).delete_all
  end

  private
    def d(days_ago)
      today - days_ago
    end

    def build_accounts
      checking = account("Salary account", "Depository", 3_000, opened: 480, subtype: "checking")
      savings = account("Savings", "Depository", 20_000, opened: 480, subtype: "savings")

      # Salary in, living costs out, every month.
      (0..15).each do |month|
        date = d(470 - (month * 30))
        break if date > today

        transaction(checking, -4_500, "Salary", date)
        transaction(checking, 4_000, "Living costs", date + 2) if date + 2 <= today
      end

      # The medical bill that empties both accounts, and the refund five days later.
      transaction(savings, 20_000, "Hospital bill", d(210))
      transaction(checking, 7_500, "Hospital bill", d(210))
      transaction(savings, -22_000, "Insurance refund", d(205))

      gold = account("Gold coins", "OtherAsset", 8_500, opened: 150)
      setting(gold, category: "gold", metal_grams: 60, karat: 24)

      jewellery = account("Wedding jewellery", "OtherAsset", 7_000, opened: 480)
      setting(jewellery, category: "jewelry", metal_grams: 70, karat: 21)

      brokerage = account("Long-term shares", "Investment", 15_000, opened: 150, subtype: "brokerage")
      crypto = account("Bitcoin wallet", "Crypto", 3_000, opened: 100, subtype: "wallet")

      loan_to_brother = account("Loan to my brother", "OtherAsset", 2_000, opened: 150)
      setting(loan_to_brother, category: "receivable_strong")

      home = account("Family home", "Property", 350_000, opened: 480, subtype: "single_family_home")

      mortgage = account("Mortgage", "Loan", 240_000, opened: 480, subtype: "mortgage")
      setting(mortgage, category: "debt_long", monthly_installment: 1_600)

      card = account("Credit card", "CreditCard", 1_200, opened: 60)

      [ checking, savings, gold, jewellery, brokerage, crypto, loan_to_brother, home, mortgage, card ]
    end

    def account(name, type, balance, opened:, subtype: nil)
      attributes = {
        name: "#{PREFIX}#{name}",
        balance: balance,
        currency: currency,
        accountable_type: type,
        accountable_attributes: {},
        owner_id: user.id
      }
      attributes[:subtype] = subtype if subtype
      family.accounts.create_and_sync(attributes, skip_initial_sync: true, opening_balance_date: d(opened))
    end

    def transaction(account, amount, name, date)
      account.entries.create!(entryable: Transaction.new, amount: amount, name: "#{name} (demo)", currency: account.currency, date: date)
    end

    def setting(account, **attributes)
      account.create_zakat_account_setting!(attributes)
    end

    # Monthly prices on a gentle upward path, enough to show the nisab moving.
    def add_metal_prices
      (0..16).each do |month|
        date = d(480 - (month * 30))
        break if date > today

        progress = month / 16.0
        price("gold", date, 100 + (50 * progress))
        price("silver", date, BigDecimal("1.10") + (BigDecimal("0.70") * progress.to_d))
      end
      price("gold", today, 150)
      price("silver", today, BigDecimal("1.80"))
    end

    def price(metal, date, value)
      family.zakat_metal_prices.find_or_initialize_by(metal: metal, currency: currency, date: date)
        .update!(price_per_gram: value.to_d.round(4), source: "manual")
    end
end
