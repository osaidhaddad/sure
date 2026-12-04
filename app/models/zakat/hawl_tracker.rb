# Walks a daily series of zakatable wealth against the nisab and finds each
# hawl: when it began, whether it broke, and what was due when it completed.
#
# Two readings of the hawl are supported (see docs/zakat.md):
#
# * continuous: the majority view (Maliki, Shafi'i, Hanbali). Wealth must
#   stay at or above the nisab on every day; one day below breaks the hawl
#   and a new one starts when the nisab is next reached.
# * endpoints: the Hanafi view. Only the first and last day must be at or
#   above the nisab; a dip in between does not matter, but losing the whole
#   amount does.
#
# And two ways of treating wealth acquired during the hawl:
#
# * anniversary: everything held on the last day is zakated then. This is
#   the Hanafi rule, and for the other schools it is the permitted advance
#   payment of zakat on the newer money.
# * strict: only what was held for the whole year is due now, i.e. the
#   lowest balance of the hawl; the rest waits for its own anniversary.
#
# Pure Ruby on purpose: it takes plain dates and decimals, so its rules can
# be tested without a database.
class Zakat::HawlTracker
  # +wealth+ is zakatable wealth net of deductible debts; +gross+ is before
  # debts. The Hanafi hawl only breaks when the wealth itself is gone, not
  # when a debt outweighs it for a while, so that test reads +gross+.
  Point = Data.define(:date, :wealth, :nisab, :gross) do
    def initialize(date:, wealth:, nisab:, gross: nil)
      super(date: date, wealth: wealth, nisab: nisab, gross: gross || wealth)
    end

    def at_or_above_nisab?
      !nisab.nil? && wealth >= nisab
    end
  end

  Hawl = Data.define(:start_on, :end_on, :status, :base, :zakat, :broken_on, :min_wealth, :end_wealth, :end_nisab) do
    def completed? = status == :completed
    def in_progress? = status == :in_progress
    def broken? = status == :broken
    def lapsed? = status == :lapsed
  end

  MODES = %i[continuous endpoints].freeze
  ACQUISITION_MODES = %i[anniversary strict].freeze

  # +end_for+ returns the anniversary of a hawl starting on a date.
  def initialize(points:, mode:, acquisition:, rate:, end_for:)
    @points = points.sort_by(&:date)
    @mode = mode.to_sym
    @acquisition = mode.to_sym == :endpoints ? :anniversary : acquisition.to_sym
    @rate = rate.to_d
    @end_for = end_for
    raise ArgumentError, "unknown hawl mode #{mode}" unless MODES.include?(@mode)
    raise ArgumentError, "unknown acquisition mode #{acquisition}" unless ACQUISITION_MODES.include?(@acquisition)
  end

  def hawls
    @hawls ||= walk
  end

  def current
    hawls.reverse.find(&:in_progress?)
  end

  def completed
    hawls.select(&:completed?)
  end

  private
    attr_reader :points, :mode, :acquisition, :rate, :end_for

    def walk
      results = []
      open = nil

      points.each do |point|
        if open.nil?
          open = start(point) if point.at_or_above_nisab?
          next
        end

        open[:min] = [ open[:min], point.wealth ].min

        if point.date >= open[:end_on]
          results << close(open, point)
          # The anniversary that closes one hawl opens the next, provided the
          # nisab is still held that day.
          open = point.at_or_above_nisab? ? start(point) : nil
        elsif breaks?(point)
          results << broken(open, point)
          open = nil
        end
      end

      results << in_progress(open) if open
      results
    end

    def start(point)
      { start_on: point.date, end_on: end_for.call(point.date), min: point.wealth, last: point }
    end

    def breaks?(point)
      if mode == :continuous
        !point.at_or_above_nisab?
      else
        point.gross <= 0
      end
    end

    def close(open, point)
      unless point.at_or_above_nisab?
        status = mode == :continuous ? :broken : :lapsed
        return hawl(open, status:, base: 0, broken_on: (status == :broken ? point.date : nil), end_point: point)
      end

      base = acquisition == :strict ? open[:min] : point.wealth
      hawl(open, status: :completed, base: base, end_point: point)
    end

    def broken(open, point)
      hawl(open, status: :broken, base: 0, broken_on: point.date, end_point: point)
    end

    def in_progress(open)
      last = points.last
      base = acquisition == :strict ? [ open[:min], last.wealth ].min : last.wealth
      hawl(open, status: :in_progress, base: base, end_point: last)
    end

    def hawl(open, status:, base:, end_point:, broken_on: nil)
      base = [ base.to_d, 0 ].max
      Hawl.new(
        start_on: open[:start_on],
        end_on: open[:end_on],
        status: status,
        base: base,
        zakat: (status == :broken || status == :lapsed) ? 0.to_d : (base * rate).round(2),
        broken_on: broken_on,
        min_wealth: [ open[:min], end_point.wealth ].min,
        end_wealth: end_point.wealth,
        end_nisab: end_point.nisab
      )
    end
end
