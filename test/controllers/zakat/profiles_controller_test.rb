require "test_helper"

class Zakat::ProfilesControllerTest < ActionDispatch::IntegrationTest
  setup do
    @user = users(:family_admin)
    sign_in @user
    @profile = ZakatProfile.build_for(@user, preset: "aaoifi")
    @profile.save!
    @account = accounts(:other_asset)
  end

  test "edit lists the accounts the user owns" do
    get edit_zakat_profile_path

    assert_response :success
    assert_select "[data-testid=zakat-account-row-#{@account.id}]"
    assert_select "[data-testid=zakat-preset-card-aaoifi]"
  end

  test "edit redirects to the start page without a profile" do
    @profile.destroy!
    get edit_zakat_profile_path
    assert_redirected_to zakat_path
  end

  test "update saves rules and account settings" do
    patch zakat_profile_path, params: {
      zakat_profile: { jewelry_zakatable: "true", debt_policy: "twelve_months", nisab_basis: "gold" },
      accounts: { @account.id => { category: "jewelry", ownership_percent: "50", metal_grams: "120", karat: "21" } }
    }

    assert_redirected_to zakat_path
    assert_equal "custom", @profile.reload.preset
    assert @profile.jewelry_zakatable

    setting = @account.reload.zakat_account_setting
    assert_equal "jewelry", setting.category
    assert_equal BigDecimal("0.5"), setting.ownership_share
    assert_equal BigDecimal("120"), setting.metal_grams
    assert_equal 21, setting.karat
  end

  test "a setting equal to the inferred default keeps no row" do
    @account.create_zakat_account_setting!(category: "gold")

    patch zakat_profile_path, params: {
      zakat_profile: { nisab_basis: "gold" },
      accounts: { @account.id => { category: ZakatAccountSetting.default_category_for(@account), ownership_percent: "100" } }
    }

    assert_redirected_to zakat_path
    assert_nil @account.reload.zakat_account_setting
  end

  test "cannot change an account the user does not own" do
    other_account = accounts(:depository)
    other_account.update!(owner: users(:family_member))

    patch zakat_profile_path, params: {
      zakat_profile: { nisab_basis: "gold" },
      accounts: { other_account.id => { category: "excluded" } }
    }

    assert_response :not_found
    assert_nil other_account.reload.zakat_account_setting
  end

  test "cannot change an account in another family" do
    foreign = Account.create!(family: families(:empty), owner: users(:empty), name: "Foreign", balance: 0, currency: "USD", accountable: Depository.new)

    patch zakat_profile_path, params: {
      zakat_profile: { nisab_basis: "gold" },
      accounts: { foreign.id => { category: "excluded" } }
    }

    assert_response :not_found
    assert_nil foreign.reload.zakat_account_setting
  end

  test "invalid account settings re-render the form" do
    patch zakat_profile_path, params: {
      zakat_profile: { nisab_basis: "gold" },
      accounts: { @account.id => { category: "jewelry", karat: "30" } }
    }

    assert_response :unprocessable_entity
    assert_nil @account.reload.zakat_account_setting
  end

  test "applying a preset replaces the rules" do
    patch apply_preset_zakat_profile_path(preset: "shafii")

    assert_redirected_to edit_zakat_profile_path
    @profile.reload
    assert_equal "shafii", @profile.preset
    assert_equal "none", @profile.debt_policy
    assert_not @profile.combine_gold_silver
  end

  test "metal prices and payments are recorded for the current user" do
    post zakat_metal_prices_path, params: { zakat_metal_price: { metal: "gold", date: Date.current, price_per_gram: "95.5" } }
    price = @user.family.zakat_metal_prices.find_by!(metal: "gold", date: Date.current)
    assert_equal BigDecimal("95.5"), price.price_per_gram
    assert_equal @profile.currency, price.currency

    post zakat_payments_path, params: { zakat_payment: { amount: "120", paid_on: Date.current } }
    assert_equal BigDecimal("120"), @user.zakat_payments.last.amount
  end

  test "cannot remove another user's payment" do
    other = users(:family_member)
    payment = other.zakat_payments.create!(amount: 10, currency: "USD", paid_on: Date.current)

    delete zakat_payment_path(payment)

    assert_response :not_found
    assert ZakatPayment.exists?(payment.id)
  end
end
