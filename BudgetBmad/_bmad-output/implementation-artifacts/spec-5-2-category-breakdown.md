---
title: 'Story 5.2: Category breakdown'
type: 'feature'
created: '2026-10-24'
status: 'done'
baseline_revision: '8ccc4a90d15789a627399e0ffc496f73e68f4c40'
review_loop_iteration: 0
followup_review_recommended: false
context:
  - '{project-root}/_bmad-output/implementation-artifacts/epic-5-context.md'
warnings: ['oversized']
deferred: []
---

<intent-contract>

## Intent

**Problem:** Insights (Story 5.1) shows only per-currency totals for the selected range, so the user cannot see which categories the money went to or drill into them (FR32 breakdown, UX-DR27).

**Approach:** Add a pure `categoryTotals` rule that groups counted rows in a range by direction, currency and category; render one directly labeled horizontal-bar chart per (direction, currency) under the 5.1 totals, each with a one-line summary; tapping a bar opens All transactions limited to that category and range with Counted preselected.

## Boundaries & Constraints

**Always:**
- `lib/domain/ledger/rules/category_totals.dart`: `List<CategoryBreakdown> categoryTotals(Iterable<Transaction> ledger, TimeRange range, {required Map<String, Category> categories, required String leadingCurrency})`. Only rows that are `isCounted` and in `range` (half-open), summing the original `amount` (never `converted`) with `Money.+`. Model in `lib/domain/ledger/model/category_breakdown.dart`: `CategoryBreakdown(direction, currency, List<CategoryTotal> totals)`, `CategoryTotal(Category category, Money total)`, value equality, unmodifiable lists.
- Ordering: breakdowns debits first, then credits; within a direction `leadingCurrency` first, then ISO code. Within a breakdown: total descending, then category name ascending (`compareTo` on name), then category id. Zero totals and empty breakdowns are left out. Rows whose `categoryId` is not in `categories` are skipped. Archived categories are included.
- Pure domain: no Flutter, drift, Riverpod or `dart:io` (AD-1); never persisted (AD-2); never sums across currencies or directions (AD-4).
- State: `InsightsTotals` (in `lib/state/insights/insights_provider.dart`) gains `TimeRange range` and `List<CategoryBreakdown> breakdowns`; `insightsTotalsProvider` also watches `categoriesProvider` and computes breakdowns in the same derivation (leading currency = `defaultCurrency`). While categories are loading, breakdowns are empty; a categories error surfaces as the provider's error.
- Chart (`lib/ui/screens/insights/category_chart.dart`, `CategoryChart`): heading `insightsChartSpent` / `insightsChartReceived` with the ISO code appended via `insightsChartCurrency` only when that direction has more than one currency; then the one-line summary in `body` ink-secondary: `insightsSummarySpent(category, range, amount)` / `insightsSummaryReceived(...)`, where `range` is an ICU select over `week` / `month` / `year` ("Food is your biggest spend this month, ₹4,850"; "Salary is your biggest income this month, ₹50,000"); then one bar row per category.
- Bar row: category icon (`CategoryIcons.resolve(iconKey).regular`, tinted with the category color), name in `body` `inkPrimary`, amount in `moneyRow` `inkPrimary` (no sign), and beneath them a bar whose width is `total / largest total` of that chart (minimum visible width 4dp), radius `AppRadius.xs`, fill = `CategoryPalette.resolve(colorToken)` for the brightness. Category color is used only for the bar fill and the icon tint, never for text. No legend, no axes.
- Each bar row is one TalkBack button, label `insightsBarSemantics(name, amount)` ("Food, ₹4,850"), in chart order, ≥ 48dp tall; tap opens the drill-down. Visual children are excluded from semantics.
- Drill-down (user decision 2026-10-24, Option A): the listed rows always add up to the tapped bar. Push onto the Insights tab navigator `AllTransactionsScreen(categoryId:, range:, direction:, currency:, rangeLabel:, initialStatus: LedgerStatusFilter.counted)` with the bar's breakdown direction and currency. `LedgerQuery` gains optional `TimeRange? range` (half-open, on `occurredAt`), `TransactionDirection? direction` and `String? currency` (matched against `amount.currency`, never `converted`), all matched in `matchesLedgerQuery` and part of `==`/`hashCode`/`toString`. `AllTransactionsScreen` gains optional `range`, `direction`, `currency`, `rangeLabel` (shown as a `meta` line under the header when given) and `initialStatus` (default `all`); existing callers are unchanged. The user can still change the status chip.
- The drill-down's label always names its scope: `insightsDrillDownLabel(dates, direction, currency)` = "{dates} · {direction} · {currency}", e.g. "Oct 15 – Nov 14 · Spent · INR", where `dates` is the Insights subtitle and `direction` is `insightsSpent` / `insightsReceived`.
- Copy: new keys prefixed `insights*` in `app_en.arb` with descriptions; run `flutter gen-l10n`. 200% text scale on a 360dp phone must not overflow and tap-target guidelines pass.

**Never:** No pie chart, legend, axes, charting package or animation. No drill-down filter that its label does not name. No change to Story 5.1's totals, empty state or switch, to Home, or to the schema. No overall health (Story 5.3).

## I/O & Edge-Case Matrix

| Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----------|--------------|---------------------------|----------------|
| Sort | Food ₹4,850, Travel ₹4,850, Bills ₹9,000 debits | Bills, Food, Travel (tie by name) | — |
| Split | INR + USD debits, INR credits; default INR | breakdowns: debit INR, debit USD, credit INR | — |
| Leading currency | default USD, INR + USD debits | debit USD before debit INR | — |
| Not counted / out of range | review, ignored rows; row before range start; row at `range.end` | excluded | — |
| Converted row | USD row with INR `converted` | counted in the USD breakdown at its USD amount | — |
| Unknown / archived category | row with a missing category id; row in an archived category | missing skipped; archived included | — |
| No data for a direction | only debits | no credits chart (no heading, no empty bars) | — |
| Empty range | nothing counted | no chart; 5.1 empty state only | — |
| Drill-down | tap Food (₹4,850) in Month | All transactions titled "Food", label "Oct 15 – Nov 14 · Spent · INR", Counted selected, rows sum to ₹4,850 | — |
| Drill-down, mixed category | Food this Month: INR debits ₹4,850, an INR credit (refund) ₹500, a USD debit $10, a review INR debit | tap Spent · INR Food → only the counted INR debits (sum ₹4,850); tap Received Food → only the ₹500 credit; tap Spent · USD Food → only the $10 row | — |

</intent-contract>

## Code Map

- `lib/domain/ledger/rules/totals.dart` -- `totalsFor`: the pattern to mirror (counted + range check, `Money.+`, leading-currency ordering in `_ordered`).
- `lib/domain/ledger/rules/counted.dart` -- `isCounted`. `lib/domain/ledger/model/category.dart` -- `Category` (`id`, `name`, `iconKey`, `colorToken`, archived). `lib/domain/ledger/model/transaction.dart:67` -- `categoryId` is non-null.
- `lib/domain/ledger/model/ledger_query.dart` + `lib/domain/ledger/rules/ledger_filter.dart` -- add `range` to the value type (`==`, `hashCode`, `toString`) and to `matchesLedgerQuery`.
- `lib/state/insights/insights_provider.dart` -- 5.1's `InsightsTotals` / `insightsTotalsProvider` (family per `RangeKind`, not auto-disposed, `retry: null`); extend, don't fork.
- `lib/state/categories/categories_provider.dart:20` -- `categoriesProvider` (`StreamNotifierProvider<…, List<Category>>`, archived included).
- `lib/ui/screens/insights/insights_screen.dart` -- 5.1 screen: add the charts after the totals sections (only in the non-empty branch); compute `rangeLabel` with the same `_subtitle` logic.
- `lib/ui/screens/all_transactions/all_transactions_screen.dart:32` -- constructor (`categoryId` already supported, title becomes the category name); `_status` initial value; `LedgerQuery` built in `build`.
- `lib/ui/theme/category_palette.dart:97` -- `CategoryPalette.resolve(token).resolve(brightness)`; `lib/ui/theme/category_icons.dart:112` -- `CategoryIcons.resolve(key).regular`; `lib/ui/theme/app_tokens.dart:29` -- `AppRadius.xs` (chart bars only). `lib/ui/screens/budgets/budgets_screen.dart:138-175` -- icon + name row idiom.
- `lib/ui/widgets/transaction_row.dart` -- `formatMoney(money, locale)`.
- Tests to copy: `test/domain/ledger/totals_test.dart` (domain), `test/state/insights/insights_provider_test.dart`, `test/ui/screens/insights_screen_test.dart` (real shell harness, `put` helper), `test/ui/screens/all_transactions_screen_test.dart`, `test/domain/ledger/ledger_filter_test.dart`.

## Tasks & Acceptance

**Starting point:** [spec-5-2-attempt-1.patch](spec-5-2-attempt-1.patch) is the reviewed first attempt (everything here except the direction/currency drill-down filter, its label and the extra tests below). Apply it from the repo root with `git apply --exclude=lib/domain/ledger/model/category_breakdown.dart --exclude=lib/domain/ledger/rules/category_totals.dart --exclude=lib/ui/screens/insights/category_chart.dart --exclude=test/domain/ledger/category_totals_test.dart BudgetBmad/_bmad-output/implementation-artifacts/spec-5-2-attempt-1.patch` (those four files are already on disk with the patch's content; if they are missing, apply without the excludes), then make the changes below.

**Execution:**
- `lib/domain/ledger/model/category_breakdown.dart` -- `CategoryTotal`, `CategoryBreakdown` value types.
- `lib/domain/ledger/rules/category_totals.dart` -- `categoryTotals` as specified.
- `lib/domain/ledger/model/ledger_query.dart`, `lib/domain/ledger/rules/ledger_filter.dart` -- optional `range`, `direction` and `currency` filters.
- `lib/state/insights/insights_provider.dart` -- add `range` and `breakdowns` to `InsightsTotals` (equality, `toString`), watch `categoriesProvider`, compute breakdowns.
- `lib/ui/screens/insights/category_chart.dart` -- `CategoryChart(breakdown, kind, showCurrency, onTapCategory)` with public keys (`chartKey(direction, currency)`, `barKey(direction, currency, categoryId)`, `summaryKey(direction, currency)`).
- `lib/ui/screens/insights/insights_screen.dart` -- render a `CategoryChart` per breakdown after the totals; bar tap pushes the drill-down with the breakdown's direction and currency and the `insightsDrillDownLabel` label.
- `lib/ui/screens/all_transactions/all_transactions_screen.dart` -- `range`, `direction`, `currency`, `rangeLabel`, `initialStatus` parameters.
- `lib/l10n/app_en.arb` + `flutter gen-l10n` -- `insightsChartSpent`, `insightsChartReceived`, `insightsChartCurrency`, `insightsSummarySpent`, `insightsSummaryReceived`, `insightsBarSemantics`, `insightsDrillDownLabel`.
- `test/domain/ledger/category_totals_test.dart` -- every matrix row at rule level.
- `test/domain/ledger/ledger_filter_test.dart` -- range filter (start inclusive, end exclusive, null = everything); direction filter; currency filter on `amount.currency` (a USD row with INR `converted` does not match INR); a combination test whose in-range rows include a review row and another category, so status, category and range each exclude something.
- `test/state/insights/insights_provider_test.dart` -- breakdowns and `range` present; renaming a category re-derives; a category archived after its rows were added still appears in `breakdowns`; a failing categories stream (override `categoryRepositoryProvider`'s watch) makes the provider an `AsyncError` with that error.
- `test/ui/screens/insights_screen_test.dart` -- chart ACs, summary text, TalkBack labels/order, colors (bar fill = category color; texts not), omitted charts, drill-down sums for the mixed-category matrix row (each of the three bars), drill-down label text, 200% scale.
- `test/ui/screens/all_transactions_screen_test.dart` -- `range` + `direction` + `currency` + `initialStatus` + `rangeLabel`; default constructor unchanged.

**Acceptance Criteria:**
- Given counted INR debits in Food, Travel and Bills this Month, when Insights renders, then a "Spent by category" chart lists one bar per category in descending total, each with the category icon, name and amount beside its bar, no legend and no pie.
- Given that chart, when it renders, then "Bills is your biggest spend this month, ₹9,000" sits above the bars.
- Given INR and USD debits and INR credits, when Insights renders, then three charts appear (Spent · INR, Spent · USD, Received), each with its own summary.
- Given TalkBack, when the user moves through a chart, then each bar is one button read "Food, ₹4,850", in descending order.
- Given the user taps the Spent · INR Food bar in Month, when All transactions opens, then its title is Food, its label reads "Oct 15 – Nov 14 · Spent · INR", the Counted chip is selected, and the listed rows are exactly the counted INR Food debits in that range, summing to the bar's amount, even when Food also has credits or other-currency rows.
- Given only credits in the range, when Insights renders, then no Spent chart (heading, summary or bars) is shown.
- Given 200% text scale on a 360dp phone, when Insights shows three charts, then nothing overflows and tap-target guidelines pass.

## Spec Change Log

### 2026-10-24 — Intent gap resolved by the user (Option A)
- **Trigger:** the first review pass found that a bar's drill-down lists refunds and other-currency rows, so the rows did not add up to the bar as the epic AC promises. The run halted with `intent gap`.
- **Amended:**
  - The intent contract: the drill-down now also filters by the bar's direction and currency, and its label names both ("Oct 15 – Nov 14 · Spent · INR"). The `Never` clause now forbids unlabeled filters instead of forbidding direction and currency filters.
  - A mixed-category matrix row was added, and the drill-down AC, tasks and design note were updated.
  - The redo also carries the reviewers' test gaps: a categories error, archived categories, and the status exclusion in the range-filter combination test.
- **Avoided:** a drill-down whose list silently disagrees with the bar the user tapped.
- **KEEP:** everything else in the first attempt passed review. That is the `categoryTotals` rule and model, the provider wiring, `CategoryChart` (keys, layout, semantics, colours) and the l10n keys. Re-apply [spec-5-2-attempt-1.patch](spec-5-2-attempt-1.patch) and change only what this entry names.

## Review Triage Log

### 2026-10-24 — Review pass
- verdicts: 28 findings — high 0, medium 7, low 14, false 7, maybe-false 0
- attempted change saved as [spec-5-2-attempt-1.patch](spec-5-2-attempt-1.patch) (applies to baseline `8ccc4a90d15789a627399e0ffc496f73e68f4c40` with `git apply`); code reverted.
- findings:
  - `[low]` `[reject]` (intent) TalkBack gets per-bar buttons rather than a separate list — the buttons read "Food, ₹4,850" in descending order, which is the list; moot under the intent gap.
  - `[false]` `[reject]` (intent) Category colour also tints the icon, though the AC says "only for the bar fill" — DESIGN.md explicitly allows category colours as icon tints; the AC's "only" contrasts with text and fills, not icons.
  - `[medium]` `[intent_gap]` (intent) Drill-down rows do not add up to the bar when the category has both directions or several currencies — see the open question below.
  - `[false]` `[reject]` (intent) `categoryTotals` takes extra `categories` / `leadingCurrency` parameters — needed for names, name tie-break and currency order; still rows + range as the AC asks.
  - `[false]` `[reject]` (intent) Motion / focus order / contrast DoD not exercised — no animation added, `InkWell` gives press feedback, focus follows the single column, colours are existing tokens.
  - `[medium]` `[intent_gap]` (intent) Provider loading/error branches untested — real gap; would be patched, moot under the intent gap.
  - `[false]` `[reject]` (intent) No bookkeeping in the diff — the spec and sprint status live outside the reviewed diff by design.
  - `[medium]` `[intent_gap]` (edge) Drill-down lists refunds / other-currency rows the bar excluded — same root as the intent row above.
  - `[low]` `[reject]` (edge) `CategoryChart` throws on an empty breakdown — only `categoryTotals` builds breakdowns and it never yields empty ones.
  - `[low]` `[reject]` (edge) Summary names one category when two tie for the top — deterministic name order; the copy stays true ("is your biggest spend") within a tie.
  - `[low]` `[reject]` (edge) Charts pop in if categories load after the ledger — categories are loaded at startup by Home and onboarding; negligible.
  - `[false]` `[reject]` (edge) Rows in unknown categories make chart sums lower than totals — `categoryId` is a foreign key and only unreferenced categories can be deleted, so every counted row's category exists.
  - `[false]` `[reject]` (edge) `initialStatus` ignored on rebuild — no caller rebuilds the route with a different value; it is an initial value by contract.
  - `[medium]` `[intent_gap]` (verification-gap) A categories error reaching `insightsTotalsProvider` is untested — moot under the intent gap; carry into the redo.
  - `[medium]` `[intent_gap]` (verification-gap) Archived categories in breakdowns only tested at the domain, not the provider — moot under the intent gap; carry into the redo.
  - `[medium]` `[intent_gap]` (blind) Drill-down totals can disagree with the tapped bar — same root as the intent row above.
  - `[medium]` `[intent_gap]` (blind) Provider loading/error behaviour untested — same root as the verification-gap categories-error row.
  - `[low]` `[intent_gap]` (blind) Range-filter test never exercises the status filter (all rows manual) — trivial test fix; moot under the intent gap.
  - `[low]` `[reject]` (blind) Empty-breakdown assumption in `CategoryChart` — same as the edge row; unreachable.
  - `[low]` `[reject]` (blind) `'week'/'month'/'year'` literals in `ui/` — ICU select keys, not user text; tested per kind for the debit summary.
  - `[low]` `[reject]` (blind) `FittedBox` shrinks long amounts at 200% — the same accepted pattern as Story 5.1 totals; amounts stay readable.
  - `[false]` `[reject]` (blind) TalkBack order not verified — semantics traversal follows the column's child order, which the tests assert visually.
  - `[low]` `[reject]` (blind) Category tint only tested in light mode — `resolve(brightness)` is the shared palette path, covered by palette tests.
  - `[low]` `[reject]` (blind) `range` and `rangeLabel` are independent parameters — the one caller passes both; guarding adds surface.
  - `[low]` `[reject]` (blind) Drill-down range frozen at push time — expected for a pushed list; rare.
  - `[low]` `[reject]` (blind) Range label indent hard-codes `BackHeader` geometry — cosmetic.
  - `[low]` `[reject]` (blind) Provider rebuilds on any categories change — categories change rarely; rename must re-derive.
  - `[low]` `[reject]` (blind) Summary copy with a single category reads oddly — the AC prescribes the sentence.

### 2026-10-24 — Review pass (after the Option A redo)
- verdicts: 29 findings — high 0, medium 1, low 17, false 11, maybe-false 0
- findings:
  - `[medium]` `[patch]` (verification-gap) Breakdown order by the default currency is never checked at the provider (INR leads alphabetically anyway) — added `breakdowns` currency-order assertions before and after `setDefaultCurrency('USD')`.
  - `[low]` `[reject]` (verification-gap) Empty untracked `test/domain/ledger/ledger_filter_test.dart.new` — not part of the diff and never run; left for the human to delete (agent deletions are blocked).
  - `[false]` `[reject]` (intent) Drill-down applies four filters where the epic names two — the user chose this (Option A, Spec Change Log); the label names every filter.
  - `[false]` `[reject]` (intent) `categoryTotals` signature differs from the epic's — carried: extra params are needed for names and currency order.
  - `[low]` `[reject]` (intent) TalkBack gets per-bar buttons, not a separate list — carried: the ordered buttons are the list.
  - `[false]` `[reject]` (intent) Icon also tinted with the category colour — carried: DESIGN.md allows icon tints.
  - `[false]` `[reject]` (intent) "this month" for a budget period — matches the epic's own example and the Month chip.
  - `[false]` `[reject]` (intent) No spec / sprint-status / commit in the diff — carried: bookkeeping is outside the reviewed diff.
  - `[low]` `[reject]` (intent) Totals show before charts while categories load — carried: categories load at startup; negligible.
  - `[false]` `[reject]` (blind) Rows in unknown categories make bars sum below the hero total — carried: `categoryId` is a foreign key and only unreferenced categories can be deleted.
  - `[low]` `[reject]` (blind) Charts briefly missing while categories load — carried, as above.
  - `[low]` `[reject]` (blind) A categories error hides totals that could still show — the spec makes it the provider's error; categories come from the same local DB, so a partial screen buys little.
  - `[low]` `[reject]` (blind) Any category change restarts the ledger stream — carried: categories change rarely and a rename must re-derive.
  - `[low]` `[patch]` (blind) `InsightsTotals.breakdowns` defaults to `const []`, so a forgetful caller shows no charts — made it `required`.
  - `[low]` `[reject]` (blind) `FittedBox` shrinks long amounts at 200% — carried: the accepted Story 5.1 pattern.
  - `[low]` `[reject]` (blind) Bar TalkBack label omits direction and currency — the chart heading ("Spent by category · USD") is a header node read just before its bars.
  - `[false]` `[reject]` (blind) Sort uses signed totals while widths use `abs()` — amounts are validated positive, so totals can never be negative.
  - `[low]` `[reject]` (blind) Summary names one "biggest" category on a tie or with one category — carried: deterministic, and the AC prescribes the sentence.
  - `[low]` `[reject]` (blind) `'week'/'month'/'year'` literals in `ui/` — carried: ICU select keys, tested per kind.
  - `[false]` `[reject]` (blind) Test keys can collide without a separator — `direction.name` is debit/credit and the currency is a fixed 3-letter ISO code, so the concatenation is unambiguous.
  - `[false]` `[reject]` (blind) Import order breaks `directives_ordering` — `flutter analyze` reports no issues.
  - `[false]` `[reject]` (blind) `initialStatus` not re-applied in `didUpdateWidget` — carried: an initial value by contract; no caller rebuilds with a new one.
  - `[low]` `[reject]` (blind) Drill-down label untested for a year-crossing range — it reuses `_subtitle`, whose year-crossing output Story 5.1 tests.
  - `[low]` `[reject]` (blind) Domain gaps: credit-side leading currency, zero-total drop — the shared ordering code is tested on debits; zero totals are unreachable with positive amounts. The provider re-sort part is covered by the patched provider test.
  - `[low]` `[reject]` (blind) Tint only tested in light mode — carried: the shared palette path is covered by palette tests.
  - `[low]` `[reject]` (blind) Stray `.new` file and attempt patch next to the change — the `.new` file is left for the human; the patch is a BMAD artifact referenced by this spec.
  - `[low]` `[reject]` (edge) `CategoryChart` throws on an empty breakdown — carried: unreachable through `categoryTotals`.
  - `[low]` `[reject]` (edge) Name tie-break is case-sensitive — the spec fixes `compareTo` on name; the fix would edit this build's spec, and exact-amount ties with case-only name differences are rare.
  - `[false]` `[reject]` (edge) `initialStatus` ignored on rebuild — carried, as above.

## Auto Run Result

Status: blocked (first run). Resolved 2026-10-24: the user chose Option A; see the Spec Change Log.
Blocking condition: intent gap

**Unresolved question:** When the user taps a category bar, should All transactions also be limited to that bar's **direction and currency**, so the rows always add up exactly to the bar?
- **Option A (as the epic's "so the rows add up to the bar's amount" implies):** filter by category, range, direction and currency, with Counted preselected. The list always matches the bar. Direction and currency are hidden filters, unless the screen shows them (for example in the range line: "Oct 15 – Nov 14 · Spent · INR").
- **Option B (what this spec chose):** filter by category and range only, with Counted preselected. Refunds or other-currency rows in that category also show, signed, so the list can differ from the bar.

**Evidence:** The epic AC is "All transactions opens filtered to that category and the selected range, with the Counted filter preselected, so the rows add up to the bar's amount". It names the filters, but the stated purpose holds only under A when a category mixes directions or currencies. The spec's `Never` clause ("No hidden direction or currency filter on the drill-down") locks in B. Three of the four reviewers flagged the mismatch.

**Saved attempt:** [spec-5-2-attempt-1.patch](spec-5-2-attempt-1.patch) holds the full implementation (Option B), with analyze clean and 1826 tests passing. The only failures were the 4 known environment-only `release_tag_test` cases. Re-apply it with `git apply` before amending, or use it as a starting point.

**Redo notes:** Whichever option is chosen, also add the provider tests for a categories error and for archived categories, and put a review row in the range-filter combination test.

## Design Notes

- The drill-down filters by category, range, direction and currency (plus the visible Counted chip), so its rows always add up to the bar; the label names the direction and currency so the narrowing is never hidden.
- The summary uses the range word ("this week / this month / this year"); "month" stays the budget period, like the Month chip.
- Example summary placeholder: `"insightsSummarySpent": "{category} is your biggest spend {range, select, week{this week} month{this month} year{this year} other{this period}}, {amount}"`.

## Verification

**Commands:**
- `flutter gen-l10n` -- expected: regenerates `lib/l10n/app_localizations*.dart` without errors
- `flutter analyze` -- expected: No issues found
- `flutter test` -- expected: all pass, except the known environment-only `test/tool/release_tag_test.dart` CLI cases (deferred in Story 5.1)

### Second run (after Option A)

Status: done

**Summary:** Insights now shows a category breakdown under the 5.1 totals. There is one directly labeled horizontal-bar chart per direction and currency: a heading, plus " · ISO" when a direction has several currencies. A one-line summary sits above each chart ("Bills is your biggest spend this month, ₹9,000"). Each bar row shows the category icon, name and amount, with a `rounded.xs` bar in the category colour. Each row is one TalkBack button ("Food, ₹4,850"). Tapping a bar opens All transactions limited to that category, range, direction and currency, with Counted selected. Its label names that scope ("Oct 15 – Nov 14 · Spent · INR"), so the rows always add up to the bar.

**Files changed:**
- `lib/domain/ledger/model/category_breakdown.dart` (new): `CategoryTotal` and `CategoryBreakdown` value types.
- `lib/domain/ledger/rules/category_totals.dart` (new): the pure `categoryTotals` rule.
- `lib/domain/ledger/model/ledger_query.dart`, `lib/domain/ledger/rules/ledger_filter.dart`: optional `range`, `direction` and `currency` filters.
- `lib/state/insights/insights_provider.dart`: `InsightsTotals.range` and a required `breakdowns`. The provider now watches categories, and a categories error becomes the provider's error.
- `lib/ui/screens/insights/category_chart.dart` (new): `CategoryChart`.
- `lib/ui/screens/insights/insights_screen.dart`: the charts and the drill-down push.
- `lib/ui/screens/all_transactions/all_transactions_screen.dart`: optional `range`, `direction`, `currency`, `rangeLabel` and `initialStatus`.
- `lib/l10n/app_en.arb` and the regenerated `app_localizations*.dart`: 7 `insights*` keys.
- Tests:
  - new `test/domain/ledger/category_totals_test.dart`;
  - additions to `ledger_filter_test.dart`, `insights_provider_test.dart`, `all_transactions_screen_test.dart` and `insights_screen_test.dart`. These include the mixed-category drill-down, archived categories, a categories error, and the breakdown order with a USD default.

**Review findings:**
- **Pass 1:** stopped on an intent gap (the drill-down's sum). The user chose Option A.
- **Pass 2:** 29 findings: high 0, medium 1, low 17, false 11.
  - **Patched, 2:** a medium (the default-currency order test) and a low (`breakdowns` made required).
  - **Deferred:** none.
  - **Rejected, 27:** each with its reason in the Review Triage Log.

**Follow-up review recommended: false.** This pass patched 1 medium and 1 low, with no high.

**Verification:**
- `flutter gen-l10n`: clean.
- `flutter analyze`: no issues.
- `flutter test`: 1837 passed, 4 failed. All 4 are the known environment-only `test/tool/release_tag_test.dart` CLI cases, deferred in Story 5.1.
- The matrix audit is complete. It includes the mixed-category drill-down row, which every bar exercises.

**Residual risks:**
- An empty untracked file, `test/domain/ledger/ledger_filter_test.dart.new`, was left by the implementer. Agent deletions are blocked, so the working tree isn't clean until a human deletes it.
- Tied category names sort case-sensitively.
- With a single category, the summary still says "biggest".
