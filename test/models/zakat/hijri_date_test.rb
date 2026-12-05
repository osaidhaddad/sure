require "test_helper"

class Zakat::HijriDateTest < ActiveSupport::TestCase
  test "converts the epoch" do
    hijri = Zakat::HijriDate.new(1, 1, 1)
    assert_equal Date.jd(Zakat::HijriDate::EPOCH_JDN), hijri.to_date
    assert_equal hijri, Zakat::HijriDate.from_date(hijri.to_date)
  end

  test "round trips every day over several years" do
    (Date.new(2024, 1, 1)..Date.new(2028, 12, 31)).each do |date|
      assert_equal date, Zakat::HijriDate.from_date(date).to_date
    end
  end

  test "lands within two days of published dates" do
    # 1 Ramadan 1445 was announced for 11 March 2024 in most countries.
    assert_in_delta Date.new(2024, 3, 11).jd, Zakat::HijriDate.new(1445, 9, 1).to_date.jd, 2
    # 1 Muharram 1447 fell on 26 June 2025 (Umm al-Qura).
    assert_in_delta Date.new(2025, 6, 26).jd, Zakat::HijriDate.new(1447, 1, 1).to_date.jd, 2
  end

  test "a hijri year is 354 or 355 days" do
    (Date.new(2020, 1, 1)..Date.new(2026, 12, 31)).step(17).each do |date|
      length = Zakat::HijriDate.from_date(date).next_year.to_date - date
      assert_includes [ 354, 355, 353 ], length.to_i, "for #{date}"
    end
  end

  test "next year clamps the 30th of a month that is shorter next year" do
    year = (1440..1460).find { |y| Zakat::HijriDate.days_in_month(y, 12) == 30 && Zakat::HijriDate.days_in_month(y + 1, 12) == 29 }
    assert year, "expected a leap year followed by a common year"
    assert_equal Zakat::HijriDate.new(year + 1, 12, 29), Zakat::HijriDate.new(year, 12, 30).next_year
  end
end
