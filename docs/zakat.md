# Zakat

Sure can estimate the zakat due on the wealth a user tracks in the app. It
follows the hawl (the lunar year) day by day from the balances Sure already
stores, measures the wealth against the nisab at each day's gold and silver
price, and shows the rule and source behind every figure.

The result is an estimate based on the settings the user chooses. It is not
a fatwa, and the app says so on every zakat screen.

- [What the feature does](#what-the-feature-does)
- [Rules implemented](#rules-implemented)
- [Where the schools differ, and how each is supported](#where-the-schools-differ-and-how-each-is-supported)
- [How accounts are treated](#how-accounts-are-treated)
- [How the calculation works](#how-the-calculation-works)
- [Keeping results up to date](#keeping-results-up-to-date)
- [Data model](#data-model)
- [Access rules](#access-rules)
- [Assumptions](#assumptions)
- [Not supported](#not-supported)
- [Known limits](#known-limits)
- [Sources](#sources)
- [Developer notes](#developer-notes)

## What the feature does

- **Expected zakat.** `/zakat` shows what is due from completed hawls that
  have not been recorded as paid, and what would be due if the running hawl
  completed today.
- **Explanation of every amount.** A row per account shows its value, the
  share that counts, the zakatable amount, the rule applied and its sources.
  Deducted debts are listed separately. The rules in force are listed with a
  source for each choice.
- **Hawl history.** The dates each hawl started, broke (with the wealth and
  the nisab on that day) or completed, in both Gregorian and Hijri dates.
- **Up-to-date results.** The report is computed from the stored daily
  balances on every request, so adding, editing, deleting or importing
  records, including backdated ones, is reflected as soon as Sure has
  re-synced the account.
- **Month-by-month view.** Zakatable wealth at each of the last twelve
  month ends, the nisab that day and the amount to set aside that month to
  have the year's zakat ready (an estimate: 1/12 of 2.5% of the wealth).
- **Payments.** A payment can be recorded against a completed hawl; the
  hawl then shows as settled.

## Rules implemented

| Rule | Implementation | Source |
| --- | --- | --- |
| Rate | 2.5% for a lunar year. 2.577% if the user counts in Gregorian years. | AAOIFI Shari'ah Standard 35 |
| Nisab | 85 g of gold or 595 g of silver; both weights are editable (NZF uses 87.48 g and 612.36 g). | AAOIFI Shari'ah Standard 35 |
| Paper money | Bank balances and cash are zakatable like gold and silver. | IIFA Resolution 21 (9/3) |
| Gold and silver | Valued by pure weight (weight x karat / 24) at the day's price when the weight is entered, otherwise by the account value. | AAOIFI Shari'ah Standard 35 |
| Hawl | One Hijri year (354 or 355 days) from the day the nisab was reached. | Hadith "no zakat on wealth until a year passes"; all four schools |
| Nisab during the hawl | Configurable: every day (majority) or first and last day (Hanafi). | Islamonline summary of the schools; IslamQA 442349 |
| Metal price changes | The nisab is revalued every day, so a price rise alone can break a hawl under the majority view. | IslamQA 442349 |
| Wealth acquired during the hawl | Configurable: joins the running hawl (Hanafi; for the others, permitted advance payment), or only what was held all year is due. | Shamela summary of the schools; Islamonline on advance payment |
| Worn jewellery | Configurable: zakatable (Hanafi) or exempt (Maliki, Shafi'i, Hanbali). Jewellery that is forbidden or hoarded is always zakatable. | IslamQA 59866, 546902 |
| Combining for the nisab | Configurable: gold, silver and money added together (majority), or gold and silver each need their own nisab (Shafi'i). | IslamQA 201807 |
| Trade goods | Valued at market price each year. Optional Maliki rule: a trader who waits for a better price pays once, for one year, when selling. | Dar al-Ifta 6851 |
| Shares bought to resell | Full market value. | NZF |
| Long-term shares | The shareholder's part of the company's zakatable assets; when unknown, 25% of market value (NZF proxy). The percentage is editable per account. | IIFA Resolution 28 (3/4); NZF |
| Cryptocurrency | Treated as money, full market value. | IslamQA 505892 |
| Home, car, personal property | Not zakatable. | AAOIFI Shari'ah Standard 35 |
| Rental property | The property is not zakatable; rent is zakatable once received, which it is when it reaches a tracked account. | IIFA Resolution 2 (2/2) |
| Money owed to you | Good debts count every year, or only when received, depending on the school. Doubtful debts never count until received. | IIFA Resolution 1 (2/2) |
| Your debts | Configurable: deduct all, deduct from cash only (Maliki), deduct only the next 12 months of a long-term loan (NZF), deduct only the instalment due (AMJA), or deduct nothing (Shafi'i). | Dar al-Ifta 5341; NZF; AMJA |
| Locked pensions | Not counted until they can be withdrawn; accessible pensions count (optionally net of tax or penalties). | Dar al-Ifta 24319; IslamQA 252545 |
| Minors | Configurable per school: Hanafi exempts a minor's wealth, the majority do not. | IslamQA 75307 |

## Where the schools differ, and how each is supported

Each point of disagreement is one setting on the user's zakat profile. A
**preset** writes the values of one school; the user can then change any of
them, and the profile becomes "Custom".

| Setting | Hanafi | Maliki | Shafi'i | Hanbali | Contemporary (AAOIFI) |
| --- | --- | --- | --- | --- | --- |
| Nisab for money | Lower of gold and silver | Lower | Lower | Lower | Gold (85 g) |
| Nisab during the hawl | First and last day | Every day | Every day | Every day | Every day |
| Wealth acquired mid-year | Joins the hawl | Own year | Own year | Own year | Joins the hawl |
| Worn jewellery | Zakatable | Exempt | Exempt | Exempt | Exempt |
| Combine gold and silver | Yes | Yes | No | Yes | Yes |
| Your debts | Due now + 12 months of long-term loans | From cash, gold and silver only | Not deducted | All debts | Due now + 12 months |
| Money owed to you | When received | When received | Every year | When received | Every year |
| Waiting trader's stock | Every year | Once, on sale | Every year | Every year | Every year |
| Minor's wealth | Exempt | Zakatable | Zakatable | Zakatable | Zakatable |

Notes on the presets:

- **Nisab for paper money** is a contemporary question with no direct
  position in the classical schools. The presets of the four schools use
  "whichever is lower", the principle of the greater benefit to the poor
  that the Hanbali school applies to trade goods and that the Saudi Standing
  Committee and Ibn Baz applied to paper money. Al-Qaradawi and AAOIFI
  prefer gold. Both are one click away.
- **Hanafi debts.** The classical Hanafi position deducts all debts owed to
  people. Contemporary Hanafi scholars limit long-term loans such as
  mortgages to the instalments of the coming year, which is what the preset
  uses; "deduct all debts" is available.
- **Wealth acquired mid-year** under the majority view has its own hawl. The
  app approximates this by zakating, on each anniversary, the lowest
  zakatable balance of the year (the part certainly held all year).
  Choosing "zakat everything on the anniversary" instead is the permitted
  advance payment of zakat on the newer money, which the Hanafi, Shafi'i and
  Hanbali schools allow and the Maliki school does not (beyond a short
  period).

## How accounts are treated

Each account the user owns gets a zakat category. It is guessed from the
account type until the user saves the settings screen:

| Sure account | Guessed category |
| --- | --- |
| Depository (checking, savings, cash, CD, money market) | Cash |
| Depository HSA | Pension you cannot withdraw |
| Investment, subtype gold | Gold |
| Investment, retirement subtypes (401k, IRA, SIPP, pension, ...) | Pension you cannot withdraw |
| Other investments (brokerage, ISA, mutual fund, ...) | Shares held long term (25%) |
| Crypto | Cryptocurrency |
| Property, investment or commercial | Rental property |
| Other property, Vehicle | Personal use |
| Other asset | Not counted (the user says what it is) |
| Loan (mortgage, student, auto, home equity, business) | Long-term loan |
| Other loans, credit cards, other liabilities | Debt due now |

Per account the user can also set: their ownership share, the percentage
that counts, the gold or silver weight and karat, a loan's monthly
instalment (otherwise the payment Sure derives for a fixed-rate loan is
used), whether a trader sells continuously or waits for prices, and whether
the account is held for a child.

## How the calculation works

```text
Entries, imports ─▶ Sure's sync ─▶ balances (one row per account per day)
                                    exchange_rates, zakat_metal_prices
                                               │
                                               ▼
               Zakat::Engine   values every account on every day by the rules
                                               │
                                               ▼
               Zakat::HawlTracker   finds each hawl: start, break, completion
                                               │
                                               ▼
               Zakat::Report   amounts, explanations, history, months
```

1. **Daily values.** `Zakat::Calculator` loads, for the accounts the user
   owns, the stored balance of each day in the last three years (carrying
   the last balance forward), the dated exchange rate to the report
   currency, and the family's gold and silver prices.
2. **Rules.** `Zakat::Engine` turns each account's value into a zakatable
   amount or a deduction according to its category and the profile, and adds
   the results into pools: one pool when gold, silver and money are
   combined, three pools (money, gold, silver) when they are not. Each pool
   has a nisab per day.
3. **Hawl.** `Zakat::HawlTracker` walks each pool's days: a hawl starts on
   the first day at or above the nisab and completes on the same Hijri date
   a year later. Under "every day", one day below the nisab breaks it; under
   "first and last day" only losing everything breaks it (the assets
   themselves: a debt that outweighs them for a while does not), and ending
   below the nisab means nothing is due.
4. **Amount.** On completion the zakat is the rate times the wealth on the
   last day, or times the lowest wealth of the year under the strict
   acquisition rule.

The Hijri calendar is the tabular (arithmetical) calendar,
`Zakat::HijriDate`, implemented without a dependency.

## Keeping results up to date

No zakat figure is stored. Creating, editing or deleting an entry calls
`Entry#sync_account_later`, and publishing an import calls
`Family#sync_later`; both re-materialize the affected balances from the
earliest changed date. The zakat report reads those balances on the next
request, so a backdated change moves hawl dates and amounts automatically.
Changes to zakat settings, metal prices and payments take effect on the next
request as well.

## Data model

| Table | Purpose |
| --- | --- |
| `zakat_profiles` | One per user: preset, report currency, nisab weights and basis, year type and every rule setting. Check constraints restrict each setting to its known values. |
| `zakat_account_settings` | Optional, one per account: category, ownership share, counted percentage, metal weight and karat, monthly instalment, trader type, held for a child. An account whose settings equal the guessed defaults has no row. |
| `zakat_metal_prices` | Gold and silver price per gram per day and currency, per family. Entered by hand or fetched from the exchange-rate provider when it quotes XAU/XAG. |
| `zakat_payments` | Payments a user records against a completed hawl. |

Migration: `db/migrate/20261204130000_create_zakat_tables.rb`.

## Access rules

- Every zakat query is scoped to `Current.user` and `Current.family`.
- A report covers only the accounts the user owns (`accounts.owner_id`).
  Zakat is due from the owner, so an account shared with the user is left to
  its owner; joint ownership is expressed with the ownership share. An
  account whose owner was deleted is reported by the family's default owner
  (the user `Account#assign_default_owner` would pick), so it is never left
  out of every report (`Zakat::Ownership`).
- Account settings can only be written for accounts the user owns, which
  their owner can always write (`Account.writable_by`). Another member's or
  another family's account returns 404.
- Profiles and payments belong to one user and are never shown to other
  members of the family.

## Assumptions

- A balance in Sure is the account's market value on that day (holdings and
  crypto as priced by the configured provider).
- Gold and silver prices come from the user or the exchange-rate provider.
  The latest price on or before a day is used; before the first price, the
  earliest one. Without any price the nisab is unknown and the report asks
  for prices instead of guessing.
- Under the Hanafi reading of the hawl, a debt that outweighs the assets
  in the middle of the year does not break the hawl as long as the assets
  themselves remain; only their loss does. Debts are applied in full on the
  anniversary.
- Gold with no karat entered is treated as 24 karat. A silver weight is
  taken as pure silver.
- A negative balance on an asset account (an overdraft) is money owed: it
  is deducted only if the chosen debt rule deducts debts.
- Closed accounts stay in the history of the hawl, so moving money from a
  closed account to a new one does not break it; they are left out of
  today's rows once empty.
- A missing exchange rate leaves the account out of the total and shows a
  warning; it is never counted at a rate of 1.
- Long-term shares count at 25% unless the user enters another percentage.
- When gold and silver are not combined, money forms a third pool measured
  against the money nisab.
- When records start less than a year ago, the first hawl is measured from
  the first record, and the report says so.

## Not supported

- Zakat on crops and fruits, livestock, minerals and buried treasure.
- Zakat al-Fitr.
- Company zakat from a full balance sheet; a business is supported only as
  an account of trade goods.
- The exact zakatable assets of each listed company (the proxy is used).
- Ja'fari and other schools beyond the four Sunni schools and AAOIFI.
- Purifying income mixed with interest or other unlawful income.
- Zakat owed for past years the user did not pay.
- Who may receive zakat.
- Translations other than English.

## Known limits

- The tabular Hijri calendar can differ by a day or two from a
  sighting-based calendar or Umm al-Qura.
- The strict rule for wealth acquired mid-year uses the lowest balance of
  the year rather than tracking every deposit's own anniversary.
- Payments are matched to a hawl by its completion date; with separate gold,
  silver and money pools completing on the same day, one payment is shown
  against each.
- The report looks back three years; when older records exist, the report
  says the first hawl shown may have begun earlier.
- A debt owed to the user that is counted "when received": once received the
  money is counted with the user's cash from then on. The Hanafi and
  Hanbali duty to pay for the past years on receipt is not calculated.
- A waiting trader's stock under the Maliki rule: the one year of zakat due
  when it is sold is not calculated separately; the proceeds join the cash.
- Payments count toward the report in the profile's currency; payments
  recorded in another currency are not converted.
- While Sure is re-syncing balances after an edit or import the report says
  so, since its figures are about to change.
- Combined gold, silver and money are added by value in the profile's
  currency, as Abu Hanifa held. The Maliki and Hanbali schools and Abu
  Hanifa's two companions combine gold and silver by proportion of each
  one's nisab instead. The two methods give different answers only when a
  user holds both gold and silver and each is below its own nisab.
- Questions of intent are left to the user: reducing wealth below the nisab
  to avoid zakat (which the Maliki and Hanbali schools say does not remove
  it), and whether wealth lost after zakat fell due was lost through delay.

## Sources

- IIFA (OIC International Islamic Fiqh Academy) Resolution 21 (9/3), paper
  money: https://iifa-aifi.org/en/32270.html
- IIFA Resolution 28 (3/4), zakat on company shares:
  https://iifa-aifi.org/en/32294.html
- IIFA Resolution 2 (2/2), leased real estate:
  https://iifa-aifi.org/en/32196.html
- IIFA Resolution 1 (2/2), zakat on debts (text):
  https://fiqh.islamonline.net/زكاة-الدين-في-الفقه-الإسلامي/
- AAOIFI Shari'ah Standard 35 (Zakah), summaries: https://amalinvest.com/zakat-calculator
  and https://fundingsouq.com/ae/en/blog/zakat-on-gold-complete-shariah-guide-for-muslim-investor/
- Dar al-Ifta al-Misriyyah 5341, the schools on deducting debts:
  https://www.dar-alifta.org/ar/fatwa/details/15928
- Dar al-Ifta al-Misriyyah 6851, trade goods of managing and waiting
  traders: https://www.dar-alifta.org/ar/fatwa/details/17585
- Dar al-Ifta al-Misriyyah 24319, end-of-service benefits:
  https://www.dar-alifta.org/ar/fatwa/details/24319
- Islamonline, nisab interrupted during the hawl:
  https://fiqh.islamonline.net/النصاب-أثناء-الحول/
- Islamonline, al-Qaradawi on measuring the nisab of money by gold:
  https://fiqh.islamonline.net/بماذا-يقدر-نصاب-النقود-في-الزكاة-؟/
- Islamonline, paying zakat before the hawl ends: https://islamonline.net/34294
- IslamQA 59866 (jewellery worn), 546902 (forbidden jewellery), 370380
  (nisab by the lower of gold and silver), 442349 (a price rise breaks the
  hawl), 201807 (combining gold, silver and money), 505892 (digital
  currencies), 75307 (minors), 252545 (pension funds):
  https://islamqa.info/ar/answers/59866
- Dorar al-Saniyyah, combining gold and silver for the nisab (by value or
  by proportion): https://dorar.net/feqhia/2155
- Ibn Abidin, Radd al-Muhtar, the Hanafi example of combining by value:
  https://shamela.ws/book/21613/959
- Dorar al-Saniyyah, wealth lost after zakat fell due:
  https://dorar.net/feqhia/2434
- Shamela, the schools on wealth acquired during the hawl:
  https://shamela.ws/book/9849/552
- National Zakat Foundation, deductible liabilities: https://nzf.org.uk/?p=8050
- National Zakat Foundation, 25% proxy for long-term shares: https://nzf.org.uk/?p=7172
- Amana / Saturna, 30% proxy for long-term shares:
  https://www.saturna.com/insights/investor-education/investing-and-zakat
- AMJA, mortgage deduction: https://www.amjaonline.org/fatwa/en/76458/zakat-mortgage-deduction

The same sources are linked from the report next to the rule they support
(`Zakat::Rules::SOURCES`).

## Developer notes

| Area | Files |
| --- | --- |
| Settings and presets | `app/models/zakat_profile.rb` |
| Account categories and defaults | `app/models/zakat_account_setting.rb` |
| Rules, rates and sources | `app/models/zakat/rules.rb` |
| Valuation by rule | `app/models/zakat/engine.rb` |
| Hawl tracking | `app/models/zakat/hawl_tracker.rb` |
| Hijri calendar | `app/models/zakat/hijri_date.rb` |
| Loading data, building the report | `app/models/zakat/calculator.rb`, `app/models/zakat/report.rb` |
| Screens | `app/controllers/zakat_controller.rb`, `app/controllers/zakat/*`, `app/views/zakat/**` |
| Demo data | `app/models/zakat/demo_scenario.rb`, `lib/tasks/zakat.rake` |
| Tests | `test/models/zakat/*`, `test/controllers/zakat*` |

`Zakat::Engine`, `Zakat::HawlTracker`, `Zakat::Series` and `Zakat::HijriDate`
are plain Ruby with no database access, so every rule can be tested
directly.

To load a worked example for a user:

```sh
bin/rails "zakat:demo[user@example.com]"
```

It creates ten accounts from real entries (salary, savings, a hospital bill
that briefly empties both, gold coins, worn jewellery, shares, crypto, a
loan to a relative, a home, a mortgage and a credit card) plus illustrative
gold and silver prices. With the Shafi'i rules the hospital bill breaks the
hawl; with the Hanafi rules the hawl completes and zakat is due. Editing the
bill in the transactions list changes the report after the account re-syncs.
`bin/rails "zakat:clear_demo[user@example.com]"` removes it.

On a fresh development database (for example a GitHub Codespace on this
branch), `bin/setup`, then `bin/rails zakat:demo_setup`, then `bin/dev`
gives a running app with the demo login `user@example.com` / `Password1!`
and the zakat demo loaded.
