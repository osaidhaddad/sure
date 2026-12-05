require "test_helper"

class Zakat::HawlTrackerTest < ActiveSupport::TestCase
  NISAB = BigDecimal("5000")
  START = Date.new(2025, 1, 1)
  YEAR = ->(date) { date + 354 }

  test "no hawl starts while wealth is below the nisab" do
    tracker = tracker_for(days: 400) { 4_999 }
    assert_empty tracker.hawls
  end

  test "a full year at or above the nisab completes the hawl at 2.5%" do
    tracker = tracker_for(days: 360) { 10_000 }

    hawl = tracker.completed.first
    assert_equal START, hawl.start_on
    assert_equal START + 354, hawl.end_on
    assert_equal BigDecimal("10000"), hawl.base
    assert_equal BigDecimal("250"), hawl.zakat
    assert tracker.current.in_progress?, "the next hawl opens on the anniversary"
    assert_equal START + 354, tracker.current.start_on
  end

  test "a dip below the nisab breaks the hawl under the majority view" do
    tracker = tracker_for(days: 360, mode: :continuous) { |day| day == 100 ? 1_000 : 10_000 }

    broken = tracker.hawls.first
    assert broken.broken?
    assert_equal START + 100, broken.broken_on
    assert_equal BigDecimal("0"), broken.zakat
    assert_equal START + 101, tracker.current.start_on, "a new hawl starts when the nisab is reached again"
    assert_empty tracker.completed
  end

  test "a dip in the middle does not matter under the Hanafi view" do
    tracker = tracker_for(days: 360, mode: :endpoints) { |day| day == 100 ? 1_000 : 10_000 }

    hawl = tracker.completed.first
    assert_equal START, hawl.start_on
    assert_equal BigDecimal("250"), hawl.zakat
  end

  test "losing everything breaks the hawl even under the Hanafi view" do
    tracker = tracker_for(days: 360, mode: :endpoints) { |day| day == 100 ? 0 : 10_000 }

    assert tracker.hawls.first.broken?
    assert_empty tracker.completed
  end

  test "a debt outweighing the assets for a while does not break the Hanafi hawl" do
    points = (0..360).map do |day|
      net = day == 100 ? 0 : 10_000
      Zakat::HawlTracker::Point.new(date: START + day, wealth: BigDecimal(net.to_s), nisab: NISAB, gross: BigDecimal("30000"))
    end
    tracker = Zakat::HawlTracker.new(points: points, mode: :endpoints, acquisition: :anniversary, rate: "0.025", end_for: YEAR)

    assert tracker.completed.any?
  end

  test "below the nisab on the anniversary means nothing is due under the Hanafi view" do
    tracker = tracker_for(days: 360, mode: :endpoints) { |day| day >= 350 ? 2_000 : 10_000 }

    hawl = tracker.hawls.first
    assert hawl.lapsed?
    assert_equal BigDecimal("0"), hawl.zakat
    assert_nil tracker.current
  end

  test "a rise in the nisab alone can break the hawl" do
    points = (0..360).map do |day|
      nisab = day == 200 ? BigDecimal("12000") : NISAB
      Zakat::HawlTracker::Point.new(date: START + day, wealth: BigDecimal("10000"), nisab: nisab)
    end
    tracker = Zakat::HawlTracker.new(points: points, mode: :continuous, acquisition: :anniversary, rate: "0.025", end_for: YEAR)

    assert tracker.hawls.first.broken?
    assert_equal START + 200, tracker.hawls.first.broken_on
  end

  test "anniversary mode zakats everything held on the last day" do
    tracker = tracker_for(days: 360, acquisition: :anniversary) { |day| day < 300 ? 6_000 : 20_000 }
    assert_equal BigDecimal("500"), tracker.completed.first.zakat
  end

  test "strict mode zakats only what was held all year" do
    tracker = tracker_for(days: 360, acquisition: :strict) { |day| day < 300 ? 6_000 : 20_000 }

    hawl = tracker.completed.first
    assert_equal BigDecimal("6000"), hawl.base
    assert_equal BigDecimal("150"), hawl.zakat
  end

  test "the Hanafi view always zakats the whole amount on the last day" do
    tracker = tracker_for(days: 360, mode: :endpoints, acquisition: :strict) { |day| day < 300 ? 6_000 : 20_000 }
    assert_equal BigDecimal("500"), tracker.completed.first.zakat
  end

  test "an unknown nisab never starts a hawl" do
    points = (0..400).map { |day| Zakat::HawlTracker::Point.new(date: START + day, wealth: BigDecimal("10000"), nisab: nil) }
    tracker = Zakat::HawlTracker.new(points: points, mode: :continuous, acquisition: :anniversary, rate: "0.025", end_for: YEAR)
    assert_empty tracker.hawls
  end

  test "the solar rate applies to the base" do
    tracker = tracker_for(days: 370, rate: "0.02577", year: ->(date) { date.next_year }) { 10_000 }
    assert_equal BigDecimal("257.7"), tracker.completed.first.zakat
  end

  private
    def tracker_for(days:, mode: :continuous, acquisition: :anniversary, rate: "0.025", year: YEAR)
      points = (0..days).map do |day|
        Zakat::HawlTracker::Point.new(date: START + day, wealth: BigDecimal(yield(day).to_s), nisab: NISAB)
      end
      Zakat::HawlTracker.new(points: points, mode: mode, acquisition: acquisition, rate: rate, end_for: year)
    end
end
