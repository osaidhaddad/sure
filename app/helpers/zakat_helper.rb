module ZakatHelper
  STATUS_VARIANTS = { due: :warning, in_hawl: :info, below_nisab: :success, needs_metal_price: :error }.freeze

  # Desktop only, like Portfolio: the report is a wide page of tables and the
  # mobile bar has no room for another entry.
  def zakat_nav_item
    {
      name: t("zakat.nav"),
      path: zakat_path,
      icon: "coins",
      icon_custom: false,
      active: page_active?(zakat_path),
      desktop_only: true
    }
  end

  def zakat_money(amount, currency)
    Money.new(amount || 0, currency).format
  end

  # "12 March 2026 · 23 Ramadan 1447 AH": every date a hawl turns on is shown
  # in both calendars, since the hawl is counted in Hijri years.
  def zakat_dual_date(date)
    return "" if date.nil?

    "#{format_date(date)} · #{Zakat::HijriDate.from_date(date).formatted}"
  end

  def zakat_status_variant(status)
    STATUS_VARIANTS.fetch(status, :info)
  end

  def zakat_category_label(category)
    t("zakat.categories.#{category}.label")
  end

  def zakat_category_options(account)
    ZakatAccountSetting.categories_for(account).map { |category| [ zakat_category_label(category), category ] }
  end

  def zakat_option_label(attribute, value)
    t("zakat.options.#{attribute}.#{value}")
  end

  def zakat_options_for(attribute, values)
    values.map { |value| [ zakat_option_label(attribute, value), value ] }
  end

  def zakat_rule_text(rule)
    t("zakat.rules.#{rule}")
  end

  def zakat_sources(keys)
    keys.map { |key| Zakat::Rules.source(key) }
  end

  def zakat_pool_label(pool)
    t("zakat.pools.#{pool}")
  end

  def zakat_percent(ratio)
    return "—" if ratio.nil?

    number_to_percentage(ratio.to_d * 100, precision: 3, strip_insignificant_zeros: true)
  end

  def zakat_hawl_progress(hawl, as_of)
    total = (hawl.end_on - hawl.start_on).to_i
    return 0 if total <= 0

    (((as_of - hawl.start_on).to_i.clamp(0, total) * 100.0) / total).round
  end

  # Under the strict rule the projection is taken on the lowest balance of
  # the hawl, not on today's balance, so the hint says which.
  def zakat_projected_hint(profile)
    strict = profile.hawl_mode == "continuous" && profile.acquisition_mode == "strict"
    t(strict ? "zakat.show.projected_hint_strict" : "zakat.show.projected_hint", rate: zakat_percent(profile.rate))
  end

  def zakat_warning_text(key, account_name)
    t("zakat.warnings.#{key}", account: account_name)
  end

  # Settings of a profile shown as label/value pairs on the report, each
  # with the source for the choice the user made.
  def zakat_rule_summary(profile)
    [
      [ :nisab_basis, profile.nisab_basis, profile.nisab_basis == "gold" ? :nisab_gold : :nisab_lower ],
      [ :year_type, profile.year_type, profile.lunar? ? :nisab_weights : :solar_rate ],
      [ :hawl_mode, profile.hawl_mode, :hawl_continuity ],
      [ :acquisition_mode, profile.acquisition_mode, profile.acquisition_mode == "strict" ? :acquisitions : :advance_payment ],
      [ :jewelry_zakatable, profile.jewelry_zakatable.to_s, :jewelry ],
      [ :combine_gold_silver, profile.combine_gold_silver.to_s, :combining ],
      [ :debt_policy, profile.debt_policy, :debts ],
      [ :receivables_policy, profile.receivables_policy, :receivables ],
      [ :hoarded_trade_policy, profile.hoarded_trade_policy, :trade_goods ],
      [ :minors_exempt, profile.minors_exempt.to_s, :minors ]
    ]
  end
end
