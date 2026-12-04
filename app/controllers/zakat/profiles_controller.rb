# The zakat setup screen: the school and its rules, and how each account
# counts. One form saves both, so the user sees the effect of a rule and the
# accounts it applies to side by side.
class Zakat::ProfilesController < Zakat::BaseController
  before_action :require_profile!, except: :create

  RULE_PARAMS = %i[
    currency nisab_basis nisab_gold_grams nisab_silver_grams year_type hawl_mode acquisition_mode
    jewelry_zakatable combine_gold_silver debt_policy receivables_policy hoarded_trade_policy minors_exempt
  ].freeze

  SETTING_PARAMS = %i[
    category ownership_percent zakatable_percent metal_grams karat monthly_installment trader_type held_for_minor
  ].freeze

  def create
    profile = Current.user.zakat_profile || ZakatProfile.build_for(Current.user, preset: preset_param)
    profile.save! if profile.new_record?
    redirect_to edit_zakat_profile_path, notice: t("zakat.flash.profile_created")
  end

  def edit
    load_form
  end

  def update
    @profile.assign_attributes(profile_params)
    @profile.preset = @profile.matching_preset || "custom"

    saved = ZakatProfile.transaction do
      @profile.save && save_account_settings
    end

    if saved
      redirect_to zakat_path, notice: t("zakat.flash.profile_updated")
    else
      load_form
      render :edit, status: :unprocessable_entity
    end
  end

  def apply_preset
    @profile.apply_preset(preset_param)
    @profile.save!
    redirect_to edit_zakat_profile_path, notice: t("zakat.flash.preset_applied", preset: t("zakat.presets.#{@profile.preset}.name"))
  end

  private
    def preset_param
      params[:preset].presence_in(ZakatProfile::PRESET_NAMES) || "aaoifi"
    end

    def profile_params
      params.require(:zakat_profile).permit(*RULE_PARAMS)
    end

    def load_form
      @accounts = owned_accounts.to_a
      @settings = @accounts.index_with { |account| @settings&.dig(account) || ZakatAccountSetting.effective_for(account) }
      @breadcrumbs = [
        [ t("breadcrumbs.home"), root_path ],
        [ t("zakat.show.title"), zakat_path ],
        [ t("zakat.profiles.edit.title"), nil ]
      ]
    end

    # Saves one row per submitted account. An account whose submitted values
    # equal the inferred defaults keeps no row, so it follows any later
    # improvement to the inference instead of a frozen copy of it.
    def save_account_settings
      submitted = params.fetch(:accounts, {})
      return true if submitted.blank?

      accounts = owned_accounts.where(id: submitted.keys).index_by(&:id)
      raise ActiveRecord::RecordNotFound if accounts.size != submitted.keys.size

      @settings = {}
      submitted.each do |account_id, raw|
        account = accounts.fetch(account_id)
        attrs = setting_attributes(raw.permit(*SETTING_PARAMS))
        setting = account.zakat_account_setting || account.build_zakat_account_setting
        setting.assign_attributes(attrs)
        @settings[account] = setting

        if default_setting?(account, setting)
          setting.destroy! if setting.persisted?
        else
          setting.save || (return rollback!)
        end
      end

      true
    end

    def rollback!
      raise ActiveRecord::Rollback
    end

    def setting_attributes(raw)
      {
        category: raw[:category],
        ownership_share: percent_to_ratio(raw[:ownership_percent], default: 1),
        zakatable_ratio: percent_to_ratio(raw[:zakatable_percent], default: nil),
        metal_grams: raw[:metal_grams].presence,
        karat: raw[:karat].presence,
        monthly_installment: raw[:monthly_installment].presence,
        trader_type: raw[:trader_type].presence,
        held_for_minor: ActiveModel::Type::Boolean.new.cast(raw[:held_for_minor]) || false
      }
    end

    def percent_to_ratio(value, default:)
      return default if value.blank?

      (value.to_d / 100).round(4)
    end

    def default_setting?(account, setting)
      setting.category == ZakatAccountSetting.default_category_for(account) &&
        setting.ownership_share.to_d == 1 &&
        setting.zakatable_ratio.nil? && setting.metal_grams.nil? && setting.karat.nil? &&
        setting.monthly_installment.nil? && setting.trader_type.nil? && !setting.held_for_minor
    end
end
