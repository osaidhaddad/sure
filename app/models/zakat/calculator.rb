# Builds a user's zakat report from what the app already stores: the daily
# balances of the accounts the user owns, dated exchange rates and the
# family's gold and silver prices.
#
# Nothing it computes is saved. Editing, deleting or importing an entry makes
# Sure re-materialize that account's balances from the earliest changed date
# (Entry#sync_account_later, Import#publish -> Family#sync_later); the next
# report reads the new balances, so backdated changes are reflected without
# any zakat-specific bookkeeping.
class Zakat::Calculator
  attr_reader :user, :profile, :as_of

  def initialize(user, as_of: nil)
    @user = user
    @profile = user.zakat_profile || raise(ArgumentError, "user has no zakat profile")
    @as_of = (as_of || Date.current).to_date
  end

  def report
    @report ||= Zakat::Report.new(
      profile: profile,
      as_of: as_of,
      start_date: start_date,
      accounts: accounts,
      engine: engine,
      payments: user.zakat_payments.where(currency: profile.currency).to_a,
      metal_prices_known: metal_prices_known?,
      history_truncated: history_truncated?,
      syncing: syncing?
    )
  end

  # Only accounts the user owns (see Zakat::Ownership). Zakat falls on the
  # owner, so a shared account is the owner's to report; ownership_share
  # covers joint holdings. Closed (disabled) accounts are included: their
  # past balances are part of the hawl even though they hold nothing today.
  def accounts
    @accounts ||= Zakat::Ownership.accounts_for(user, scope: :historical)
      .includes(:accountable, :zakat_account_setting)
      .order(:name)
      .to_a
  end

  def start_date
    @start_date ||= earliest_balance_date.nil? ? as_of : [ earliest_balance_date, lookback_floor ].max.clamp(lookback_floor, as_of)
  end

  # Records older than the lookback window exist, so the first hawl shown may
  # have begun before the window does.
  def history_truncated?
    earliest_balance_date.present? && earliest_balance_date < lookback_floor
  end

  # Balances are being rebuilt after an edit or import; the report will
  # change once that finishes.
  def syncing?
    user.family.syncing? || Sync.visible.where(syncable_type: "Account", syncable_id: accounts.map(&:id)).exists?
  end

  def engine
    @engine ||= Zakat::Engine.new(
      rules: rules,
      holdings: accounts.map { |account| holding_for(account) },
      gold_price: metal_series("gold"),
      silver_price: metal_series("silver")
    )
  end

  private
    def earliest_balance_date
      return @earliest_balance_date if defined?(@earliest_balance_date)

      @earliest_balance_date = Balance.where(account_id: accounts.map(&:id)).minimum(:date)
    end

    def lookback_floor
      as_of - Zakat::Rules::LOOKBACK_DAYS
    end

    def rules
      Zakat::Engine::Rules.new(
        nisab_basis: profile.nisab_basis,
        nisab_gold_grams: profile.nisab_gold_grams,
        nisab_silver_grams: profile.nisab_silver_grams,
        hawl_mode: profile.hawl_mode,
        acquisition_mode: profile.acquisition_mode,
        jewelry_zakatable: profile.jewelry_zakatable,
        combine_gold_silver: profile.combine_gold_silver,
        debt_policy: profile.debt_policy,
        receivables_policy: profile.receivables_policy,
        hoarded_trade_policy: profile.hoarded_trade_policy,
        minors_exempt: profile.minors_exempt,
        rate: profile.rate,
        end_for: profile.method(:hawl_end_for)
      )
    end

    def holding_for(account)
      setting = ZakatAccountSetting.effective_for(account)

      Zakat::Engine::Holding.new(
        id: account.id,
        name: account.name,
        liability: account.liability?,
        category: setting.category,
        ownership_share: setting.ownership_share || 1,
        zakatable_ratio: setting.zakatable_ratio,
        metal_grams: setting.metal_grams,
        karat: setting.karat,
        monthly_installment: installment_for(account, setting),
        trader_type: setting.trader_type,
        held_for_minor: setting.held_for_minor,
        values: Zakat::Series.new(balance_pairs.fetch(account.id, []), before_first: :zero),
        fx: fx_series(account.currency)
      )
    end

    # The instalment the owner entered, else the payment Sure derives for a
    # fixed-rate loan. In the account's currency.
    def installment_for(account, setting)
      return setting.monthly_installment if setting.monthly_installment.present?
      return nil unless account.accountable.is_a?(Loan)

      account.accountable.monthly_payment&.amount
    rescue StandardError
      nil
    end

    # [date, end_balance] per account in the account's own currency: every
    # row in the window plus the last one before it, so the first day of
    # the window carries the right value forward.
    def balance_pairs
      @balance_pairs ||= begin
        ids = accounts.map(&:id)
        scope = Balance.joins(:account).where(account_id: ids).where("balances.currency = accounts.currency")

        in_window = scope.where(date: start_date..as_of).pluck(:account_id, :date, :end_balance)
        seeds = scope.where("balances.date < ?", start_date)
          .select("DISTINCT ON (balances.account_id) balances.account_id, balances.date, balances.end_balance")
          .order("balances.account_id, balances.date DESC")
          .map { |row| [ row.account_id, row.date, row.end_balance ] }

        (seeds + in_window).group_by(&:first).transform_values { |rows| rows.map { |_, date, value| [ date, value ] } }
      end
    end

    def fx_series(currency)
      @fx_series ||= {}
      @fx_series[currency] ||= if currency.to_s.upcase == profile.currency
        Zakat::Series.new([ [ start_date, 1 ] ], before_first: :earliest)
      else
        pairs = ExchangeRate.where(from_currency: currency, to_currency: profile.currency)
          .where("rate > 0").where("date <= ?", as_of).order(:date).pluck(:date, :rate)
        Zakat::Series.new(pairs, before_first: :earliest)
      end
    end

    def metal_series(metal)
      pairs = user.family.zakat_metal_prices.where(metal: metal, currency: profile.currency)
        .where("date <= ?", as_of).order(:date).pluck(:date, :price_per_gram)
      pairs = user.family.zakat_metal_prices.where(metal: metal, currency: profile.currency).order(:date).limit(1).pluck(:date, :price_per_gram) if pairs.empty?
      Zakat::Series.new(pairs, before_first: :earliest)
    end

    def metal_prices_known?
      %w[gold silver].all? { |metal| user.family.zakat_metal_prices.exists?(metal: metal, currency: profile.currency) }
    end
end
