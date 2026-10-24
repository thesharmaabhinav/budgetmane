# Epic 5 Context: Insights

<!-- Generated from planning artifacts. Regenerate with compile-epic-context if planning docs change. -->

## Goal

Add the Insights tab: the user switches between Week, Month and Year to see counted debit and credit totals per currency, a directly labeled horizontal-bar category breakdown (with a one-line summary and a TalkBack list) that drills into All transactions, and the overall health figure. It turns the ledger into an at-a-glance view of where money went, without ever mixing currencies or counting unreviewed rows. Ships as `v0.5`. This epic is the first cut if time runs short: Story 5.1 alone is a shippable Insights tab, and overall health already appears on Home.

## Stories

- Story 5.1: Insights totals by range
- Story 5.2: Category breakdown
- Story 5.3: Overall health on Insights

## Requirements & Constraints

- Totals show debits and credits **separately**, as per-currency lists of `Money`. Never sum across currencies or directions.
- Only counted transactions contribute: use the shared `isCounted` predicate (status `auto` or `manual`). Review and ignored rows never change any total or insight; approving a row changes them on the next render.
- Ranges: Week starts Monday (local time); Month is the **budget period** (driven by `periodStartDay`), not the calendar month; Year is the calendar year. The subtitle shows the real dates ("15 Oct – 14 Nov"), with years on both dates when the range crosses a year.
- Category breakdown: per currency and per direction, each category total as `Money`, sorted by total descending, then category name ascending.
- Overall health is the single cross-budget number: the mean `hpRatio` over active budgets. Hidden when there are no active budgets. A negative value displays as 0% with the "Debt" band label, matching Home.
- Empty state (no counted transactions in range): "Nothing logged yet. Add one, or let your bank SMS land here." with Add, plus "Turn on SMS capture" only when capture is off. A direction or currency with no data has its chart omitted (no empty axes).
- Definition of done for every UI story: motion rules (at most two simultaneous animations, interruptible), all copy through l10n with keys prefixed `insights*`, TalkBack labels and `Semantics` on custom widgets, color never the only signal (−/+ signs, text band labels), layouts hold at 200% font scale, focus order follows reading order, text contrast at least 4.5:1.
- No charting package: charts are built from Flutter widgets and design tokens (keeps the pinned stack and the no-network dependency policy intact).

## Technical Decisions

- **Layers:** all totals, category totals and health maths live in pure `domain/**/rules/` (e.g. `domain/ledger/rules/category_totals.dart`); `ui/` imports only `domain/**/model/`, `state/`, Flutter and l10n, never rules. The architecture test enforces this.
- **Derived only:** totals, breakdowns and health are recomputed from the ledger on every read and never persisted; providers may memoize in memory only. No schema change is expected in this epic.
- **Ranges** come from the existing `domain/time/rules/ranges.dart` (`week`, `period`, `year`); use an injected `Clock`, never `DateTime.now()` in domain. Calendar boundaries are device-local; `occurredAt` is UTC epoch ms; ranges are half-open (`start ≤ occurredAt < end`).
- **Money:** `Money(int amountMinor, String currency)`; arithmetic across currencies throws. Group by currency before summing.
- **Overall health** must be read from the shared `overallHealth(snapshot)` via `gameSnapshotProvider` (the only snapshot); never compute a separate ratio. Bands come from the shared `hpRatio`: ≥ 0.4 healthy, 0 to < 0.4 low, < 0 debt.
- **State:** Insights providers go under `lib/state/insights/**`; screens under `lib/ui/screens/insights/**`. Register the tab through Epic 1's tab registry (add files, don't edit other epics' code).
- **Drill-down** adds optional range and category filter arguments to the existing All transactions screen, with the Counted status filter preselected so rows add up to the bar amount.

## UX & Interaction Patterns

- Nav pill tab order: Home · Budgets · Inbox · Insights · You. Week / Month / Year switch defaults to Month.
- Totals: one line per currency in `money-hero` typography (tabular figures), debits with "−" in `debit` color, credits with "+" in `credit` color.
- Chart: horizontal bars (not a pie, since there are eight or more categories), one bar per category, each directly labeled with category icon, name and amount; no detached legend. Bars use `rounded.xs` (reserved for chart bars). Category color is used only for the bar fill and never without the name/icon; category text never uses category color.
- Separate charts for debits and credits, and for each currency. A one-line summary above each chart, e.g. "Food is your biggest spend this month, ₹4,850".
- TalkBack gets the same data as a list of "Food, ₹4,850" items in descending order.
- Tapping a bar opens All transactions filtered to that category and range.
- Overall health block: percentage in `display`, colored by band (hp-healthy / hp-low / hp-debt) with a text band label; updates on the next render when budgets change.
- Tone: friendly coach copy, plain words for money; no shame language or red "over budget" alarms.

## Cross-Story Dependencies

- Stories 5.1 and 5.2 need only Epic 1 (range rules, ledger, `isCounted`, All transactions, tab registry). Story 5.2 builds on 5.1's screen, range selection and providers.
- Story 5.3 depends on Epic 2's Game-open milestone (`overallHealth`, `hpRatio`, `gameSnapshotProvider`) and must match Home's overall-health rendering (Story 2.7).
- The empty state's "Turn on SMS capture" action depends on Epic 3's capture-state signal; shown only when capture is off.
- Shared hot spots: `lib/l10n/app_en.arb` (use `insights*` keys, regenerate with `flutter gen-l10n`), and the All transactions screen (owned by Epic 1; extend with optional arguments only).
