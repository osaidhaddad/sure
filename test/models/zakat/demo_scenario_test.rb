require "test_helper"

class Zakat::DemoScenarioTest < ActiveSupport::TestCase
  setup do
    @user = users(:empty)
    Zakat::DemoScenario.new(@user).load!
  end

  test "the hospital bill breaks the hawl under the Shafi'i rules" do
    ZakatProfile.build_for(@user, preset: "shafii").save!
    report = Zakat::Calculator.new(@user.reload).report

    assert report.events.any? { |event| event.kind == :broken }
    assert_empty report.due_hawls
    assert report.current_hawls.any?
  end

  test "the same history completes a hawl under the Hanafi rules" do
    ZakatProfile.build_for(@user, preset: "hanafi").save!
    report = Zakat::Calculator.new(@user.reload).report

    assert report.due_hawls.any?
    assert report.outstanding.positive?
    assert_equal :due, report.status
  end

  test "editing a past transaction changes the report after the balances are rebuilt" do
    ZakatProfile.build_for(@user, preset: "shafii").save!
    entry = @user.family.entries.joins(:account).where(accounts: { owner_id: @user.id }).find_by!(name: "Hospital bill (demo)", amount: 20_000)

    entry.update!(amount: 2_000)
    Balance::Materializer.new(entry.account.reload, strategy: :forward).materialize_balances

    report = Zakat::Calculator.new(@user.reload).report
    assert report.events.none? { |event| event.kind == :broken }, "a smaller bill no longer empties the accounts"
  end

  test "loading twice replaces the demo accounts" do
    count = @user.family.accounts.where("name LIKE ?", "#{Zakat::DemoScenario::PREFIX}%").count
    Zakat::DemoScenario.new(@user).load!
    assert_equal count, @user.family.accounts.where("name LIKE ?", "#{Zakat::DemoScenario::PREFIX}%").count
  end
end
