require "test_helper"

class ZakatControllerTest < ActionDispatch::IntegrationTest
  setup do
    @user = users(:family_admin)
    sign_in @user
  end

  test "shows the school picker before setup" do
    get zakat_path

    assert_response :success
    assert_select "[data-testid=zakat-preset-hanafi]"
    assert_select "[data-testid=zakat-preset-aaoifi]"
  end

  test "creating a profile applies the chosen school" do
    post zakat_profile_path(preset: "maliki")

    assert_redirected_to edit_zakat_profile_path
    profile = @user.reload.zakat_profile
    assert_equal "maliki", profile.preset
    assert_equal "cash_only", profile.debt_policy
    assert_equal "on_sale", profile.hoarded_trade_policy
  end

  test "shows the report once set up" do
    ZakatProfile.build_for(@user, preset: "hanafi").save!
    families(:dylan_family).zakat_metal_prices.create!(metal: "gold", currency: @user.family.primary_currency_code, date: Date.current, price_per_gram: 100)
    families(:dylan_family).zakat_metal_prices.create!(metal: "silver", currency: @user.family.primary_currency_code, date: Date.current, price_per_gram: 1)

    get zakat_path

    assert_response :success
    assert_select "[data-testid=zakat-kpis]"
    assert_select "[data-testid=zakat-breakdown]"
    assert_select "[data-testid=zakat-monthly]"
    assert_select "[data-testid=zakat-rules]"
  end

  test "the report never shows another member's accounts" do
    ZakatProfile.build_for(@user).save!
    other = users(:family_member)
    account = accounts(:depository)
    account.update!(owner: other)

    get zakat_path

    assert_response :success
    assert_select "[data-testid=zakat-item-#{account.id}]", count: 0
  end
end
