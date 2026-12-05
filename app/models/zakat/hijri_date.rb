# A date in the tabular (arithmetical) Islamic calendar.
#
# The tabular calendar follows a fixed 30-year cycle of 354- and 355-day
# years, so it needs no lookup table or dependency. It can differ by a day or
# two from a sighting-based calendar or Umm al-Qura; docs/zakat.md lists this
# as a known limit. A lunar hawl is one Hijri year: the same day and month in
# the next Hijri year.
class Zakat::HijriDate
  include Comparable

  # Julian Day Number of 1 Muharram 1 AH (16 July 622, Julian calendar).
  EPOCH_JDN = 1_948_440

  attr_reader :year, :month, :day

  def self.from_date(date)
    from_jdn(date.to_date.jd)
  end

  def self.from_jdn(jdn)
    year = ((30 * (jdn - EPOCH_JDN)) + 10_646).div(10_631)
    month = [ 12, ((jdn - (29 + jdn_for(year, 1, 1))) / 29.5).ceil + 1 ].min
    day = jdn - jdn_for(year, month, 1) + 1
    new(year, month, day)
  end

  def self.jdn_for(year, month, day)
    day + (29.5 * (month - 1)).ceil + ((year - 1) * 354) + (3 + (11 * year)).div(30) + EPOCH_JDN - 1
  end

  def self.days_in_month(year, month)
    next_start = month == 12 ? jdn_for(year + 1, 1, 1) : jdn_for(year, month + 1, 1)
    next_start - jdn_for(year, month, 1)
  end

  def initialize(year, month, day)
    @year = year
    @month = month
    @day = day
  end

  def to_date
    Date.jd(self.class.jdn_for(year, month, day))
  end

  # The same day one Hijri year later. 30 Dhu al-Hijjah of a leap year falls
  # back to the 29th when the following year has no 30th.
  def next_year
    self.class.new(year + 1, month, [ day, self.class.days_in_month(year + 1, month) ].min)
  end

  def <=>(other)
    [ year, month, day ] <=> [ other.year, other.month, other.day ]
  end

  def to_s
    format("%04d-%02d-%02d", year, month, day)
  end

  def month_name
    I18n.t("zakat.hijri_months.m#{month}")
  end

  def formatted
    "#{day} #{month_name} #{year} AH"
  end
end
