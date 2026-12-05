# The read-only result shown on the Zakat page: where each hawl stands, what
# is due, the line-by-line working for today and a month-by-month view.
class Zakat::Report
  PoolHawls = Data.define(:pool, :hawls, :current)
  DueHawl = Data.define(:pool, :hawl, :paid, :outstanding) do
    def settled? = outstanding <= 0
  end
  Month = Data.define(:month_end, :wealth, :nisab, :above_nisab, :set_aside)
  Event = Data.define(:date, :kind, :pool, :amount, :nisab)

  MONTHS = 12

  attr_reader :profile, :as_of, :start_date, :accounts, :engine

  def initialize(profile:, as_of:, start_date:, accounts:, engine:, payments:, metal_prices_known:, history_truncated: false, syncing: false)
    @profile = profile
    @as_of = as_of
    @start_date = start_date
    @accounts = accounts
    @engine = engine
    @payments = payments
    @metal_prices_known = metal_prices_known
    @history_truncated = history_truncated
    @syncing = syncing
  end

  def syncing?
    @syncing
  end

  def currency
    profile.currency
  end

  def money(amount)
    Money.new(amount || 0, currency)
  end

  def days
    @days ||= (start_date..as_of).map { |date| engine.day(date) }
  end

  def today
    days.last
  end

  def pools
    @pools ||= engine.pool_names.map do |pool|
      points = days.map do |day|
        Zakat::HawlTracker::Point.new(date: day.date, wealth: day.pools[pool][:wealth], nisab: day.pools[pool][:nisab], gross: day.pools[pool][:gross])
      end
      tracker = Zakat::HawlTracker.new(
        points: points, mode: profile.hawl_mode, acquisition: profile.acquisition_mode,
        rate: profile.rate, end_for: profile.method(:hawl_end_for)
      )
      PoolHawls.new(pool: pool, hawls: tracker.hawls, current: tracker.current)
    end
  end

  def current_hawls
    pools.filter_map(&:current)
  end

  # Completed hawls, newest first, with what has been recorded as paid.
  # Payments are recorded against a completion date; when several pools
  # complete on the same day, the amount paid is shared out across them in
  # turn so no payment counts twice.
  def due_hawls
    @due_hawls ||= begin
      unallocated = @payments.group_by(&:hawl_end_on).transform_values { |rows| rows.sum(&:amount).to_d }
      completed = pools.flat_map { |pool| pool.hawls.select(&:completed?).map { |hawl| [ pool.pool, hawl ] } }
      completed.sort_by { |_, hawl| hawl.end_on }.map do |pool, hawl|
        paid = [ unallocated.fetch(hawl.end_on, 0.to_d), hawl.zakat ].min
        unallocated[hawl.end_on] = unallocated.fetch(hawl.end_on, 0.to_d) - paid
        DueHawl.new(pool: pool, hawl: hawl, paid: paid, outstanding: [ hawl.zakat - paid, 0 ].max)
      end.reverse
    end
  end

  def outstanding
    due_hawls.sum(&:outstanding)
  end

  def projected_zakat
    current_hawls.sum(&:zakat)
  end

  def nisab_today(pool = engine.pool_names.first)
    today.pools[pool][:nisab]
  end

  def wealth_today
    today.total_wealth
  end

  def status
    return :needs_metal_price if engine.pool_names.any? { |pool| nisab_today(pool).nil? }
    return :due if outstanding.positive?
    return :in_hawl if current_hawls.any?

    :below_nisab
  end

  # Today's working. A closed account is kept in the history but left out
  # of today's rows once it holds nothing.
  def items_today
    closed = accounts.select { |account| account.status == "disabled" }.map(&:id)
    today.items.reject { |item| closed.include?(item.holding_id) && item.native_value.to_d.zero? }
  end

  def assets_today
    items_today.reject(&:deduction)
  end

  def debts_today
    items_today.select(&:deduction)
  end

  def warnings
    @warnings ||= begin
      list = items_today.filter_map { |item| [ item.warning, item.name ] if item.warning }
      list << [ :metal_price_missing, nil ] unless @metal_prices_known
      list << [ :history_starts_late, nil ] if start_date > as_of - 365 && start_date < as_of
      list << [ :history_truncated, nil ] if @history_truncated
      list.uniq
    end
  end

  # Zakatable wealth at the end of each of the last twelve months, and the
  # amount to put aside that month to have the year's zakat ready: one
  # twelfth of what would be due on that wealth. An estimate by design.
  def monthly
    @monthly ||= begin
      index = days.index_by(&:date)
      ends = (0...MONTHS).map { |offset| (as_of << offset).end_of_month }.map { |date| [ date, as_of ].min }.uniq.reverse
      ends.filter_map do |date|
        day = index[date]
        next if day.nil?

        nisab = day.pools[engine.pool_names.first][:nisab]
        # Only pools that reach their own nisab carry zakat.
        due_pools = engine.pool_names.select { |pool| (n = day.pools[pool][:nisab]) && day.pools[pool][:wealth] >= n }
        due_wealth = due_pools.sum { |pool| day.pools[pool][:wealth] }.to_d
        Month.new(month_end: date, wealth: day.total_wealth, nisab: nisab, above_nisab: due_pools.any?,
                  set_aside: (due_wealth * profile.rate / 12).round(2))
      end
    end
  end

  # The hawl history as dated events for the timeline, newest first.
  def events
    @events ||= pools.flat_map do |pool|
      pool.hawls.flat_map do |hawl|
        list = [ Event.new(date: hawl.start_on, kind: :started, pool: pool.pool, amount: nil, nisab: nil) ]
        list << Event.new(date: hawl.broken_on, kind: :broken, pool: pool.pool, amount: hawl.end_wealth, nisab: hawl.end_nisab) if hawl.broken?
        list << Event.new(date: hawl.end_on, kind: :completed, pool: pool.pool, amount: hawl.zakat, nisab: hawl.end_nisab) if hawl.completed?
        list << Event.new(date: hawl.end_on, kind: :lapsed, pool: pool.pool, amount: hawl.end_wealth, nisab: hawl.end_nisab) if hawl.lapsed?
        list
      end
    end.sort_by(&:date).reverse
  end

  def hijri(date)
    Zakat::HijriDate.from_date(date)
  end
end
