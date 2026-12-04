# A sparse dated series read as "the last value on or before a date".
#
# Balances, exchange rates and metal prices are not stored for every day, so
# each lookup carries the latest known value forward. What happens before the
# first known value depends on what the series holds:
#
# * :zero for balances: an account with no balance yet held nothing.
# * :earliest for prices and rates: the nearest known price is a better
#   estimate than none, the same fallback Balance::ChartSeriesBuilder uses.
class Zakat::Series
  def initialize(pairs, before_first: :zero)
    @pairs = pairs.map { |date, value| [ date.to_date, value.nil? ? nil : value.to_d ] }.sort_by(&:first)
    @dates = @pairs.map(&:first)
    @before_first = before_first
  end

  def empty?
    @pairs.empty?
  end

  def first_date
    @dates.first
  end

  def at(date)
    return nil if @pairs.empty?

    index = @dates.bsearch_index { |d| d > date }
    index = index.nil? ? @pairs.size : index

    if index.zero?
      @before_first == :earliest ? @pairs.first.last : BigDecimal("0")
    else
      @pairs[index - 1].last
    end
  end
end
