# Fixed figures and the citation for every rule the calculator applies. The
# explanation shown beside each amount comes from the rule key; its wording
# lives in config/locales/models/zakat/en.yml.
module Zakat::Rules
  LUNAR_RATE = BigDecimal("0.025")
  # 2.5% scaled to the longer Gregorian year (AAOIFI Shari'ah Standard 35).
  SOLAR_RATE = BigDecimal("0.02577")

  # Share of a long-term shareholding presumed to sit in zakatable company
  # assets when the company's own figures are unknown (NZF proxy).
  DEFAULT_LONG_TERM_SHARE_RATIO = BigDecimal("0.25")

  # How many days of history the report walks. Three Gregorian years cover
  # the current hawl, the previous one and the one before it.
  LOOKBACK_DAYS = 3 * 366

  SOURCES = {
    paper_money: { title: "IIFA Resolution 21 (9/3): Paper money", url: "https://iifa-aifi.org/en/32270.html" },
    nisab_weights: { title: "AAOIFI Shari'ah Standard 35 (summary)", url: "https://amalinvest.com/zakat-calculator" },
    nisab_lower: { title: "IslamQA 370380: nisab by the lower of gold and silver", url: "https://islamqa.info/ar/answers/370380" },
    nisab_gold: { title: "Al-Qaradawi: nisab of money measured by gold", url: "https://fiqh.islamonline.net/%D8%A8%D9%85%D8%A7%D8%B0%D8%A7-%D9%8A%D9%82%D8%AF%D8%B1-%D9%86%D8%B5%D8%A7%D8%A8-%D8%A7%D9%84%D9%86%D9%82%D9%88%D8%AF-%D9%81%D9%8A-%D8%A7%D9%84%D8%B2%D9%83%D8%A7%D8%A9-%D8%9F/" },
    hawl_continuity: { title: "Islamonline: nisab interrupted during the hawl", url: "https://fiqh.islamonline.net/%D8%A7%D9%84%D9%86%D8%B5%D8%A7%D8%A8-%D8%A3%D8%AB%D9%86%D8%A7%D8%A1-%D8%A7%D9%84%D8%AD%D9%88%D9%84/" },
    hawl_price_rise: { title: "IslamQA 442349: a metal price rise can break the hawl", url: "https://islamqa.info/ar/answers/442349" },
    acquisitions: { title: "Shamela: madhhab positions on wealth acquired during the hawl", url: "https://shamela.ws/book/9849/552" },
    advance_payment: { title: "Islamonline: paying zakat before the hawl ends", url: "https://islamonline.net/34294" },
    jewelry: { title: "IslamQA 59866: zakat on jewellery worn", url: "https://islamqa.info/ar/answers/59866" },
    gold_weight: { title: "AAOIFI Standard 35 on gold by weight or value", url: "https://fundingsouq.com/ae/en/blog/zakat-on-gold-complete-shariah-guide-for-muslim-investor/" },
    combining: { title: "IslamQA 201807: combining gold, silver and money", url: "https://islamqa.info/ar/answers/201807" },
    trade_goods: { title: "Dar al-Ifta 6851: trade goods, managing and waiting traders", url: "https://www.dar-alifta.org/ar/fatwa/details/17585" },
    shares: { title: "IIFA Resolution 28 (3/4): zakat on company shares", url: "https://iifa-aifi.org/en/32294.html" },
    shares_proxy: { title: "NZF: 25% proxy for long-term shareholdings", url: "https://nzf.org.uk/?p=7172" },
    shares_trading: { title: "NZF: shares bought to resell", url: "https://nzf.org.uk/?p=8078" },
    crypto: { title: "IslamQA 505892: zakat on digital currencies", url: "https://islamqa.info/ar/answers/505892" },
    fixed_assets: { title: "AAOIFI Standard 35: assets for personal use excluded", url: "https://amalinvest.com/zakat-calculator" },
    rental: { title: "IIFA Resolution 2 (2/2): leased real estate", url: "https://iifa-aifi.org/en/32196.html" },
    receivables: { title: "IIFA Resolution 1 (2/2): zakat on debts owed to you", url: "https://fiqh.islamonline.net/%D8%B2%D9%83%D8%A7%D8%A9-%D8%A7%D9%84%D8%AF%D9%8A%D9%86-%D9%81%D9%8A-%D8%A7%D9%84%D9%81%D9%82%D9%87-%D8%A7%D9%84%D8%A5%D8%B3%D9%84%D8%A7%D9%85%D9%8A/" },
    debts: { title: "Dar al-Ifta 5341: the schools on deducting debts", url: "https://www.dar-alifta.org/ar/fatwa/details/15928" },
    debts_twelve_months: { title: "NZF: deductible liabilities (12 months)", url: "https://nzf.org.uk/?p=8050" },
    debts_due_only: { title: "AMJA: only the instalment due is deducted", url: "https://www.amjaonline.org/fatwa/en/76458/zakat-mortgage-deduction" },
    retirement: { title: "Dar al-Ifta 24319: end-of-service and pension funds", url: "https://www.dar-alifta.org/ar/fatwa/details/24319" },
    minors: { title: "IslamQA 75307: zakat on a minor's wealth", url: "https://islamqa.info/ar/answers/75307" },
    solar_rate: { title: "AAOIFI Standard 35: rate for a Gregorian year", url: "https://amalinvest.com/zakat-calculator" }
  }.freeze

  def self.source(key)
    SOURCES.fetch(key.to_sym)
  end
end
