---
epic: 5
title: 'Insights'
lane: 'Lane B'
status: final
depends_on: 'Stories 5.1–5.2: Epic 1 complete. Story 5.3: Epic 2 🚦 Game-open (Story 2.5).'
index: ../epics.md
---

# Epic 5: Insights

The user switches between Week, Month, and Year to see debit and credit totals per currency, a directly labeled horizontal-bar category breakdown (with a TalkBack list and a one-line summary), and overall health, and drills into All transactions by category.

**Release:** `v0.5`

**Cut line:** this epic shrinks first if time runs short. Story 5.1 alone is a shippable Insights tab.

**FRs covered:** FR32, FR33 (overall health on Insights)
**UX-DRs covered:** 27

**Definition of done for every UI story in this epic:** UX-DR36 (motion), UX-DR38 (voice and l10n — no string literals in `ui/`), UX-DR40 (TalkBack labels), UX-DR42 (`Semantics`), UX-DR43 (color never the only signal), UX-DR44 (200% font scale), UX-DR46 (focus order, sheet focus trap), and UX-DR47 (contrast). l10n keys are prefixed `insights*`.

**Charts** are built from Flutter widgets with design tokens. No charting package is added (keeps the pinned stack and AD-10 intact).

---

### Story 5.1: Insights totals by range

As a user,
I want an Insights tab that shows my debits and credits per currency for this week, month, or year,
So that I can see where my money went over different spans.

**Requirements:** FR32 (totals); AD-5 (Totals, ranges); UX-DR27 (switch, totals, empty state), UX-DR33 (no transactions)
**Shared files:** Insights tab registration, `lib/ui/screens/insights/**`, `lib/state/insights/**`

**Acceptance Criteria:**

**Given** the Insights tab is registered
**When** the user opens it
**Then** it shows a Week / Month / Year switch, defaulting to Month

**Given** Month is selected
**When** it renders
**Then** "Month" means the budget period from `domain/time/rules/ranges.dart`, and the subtitle shows its real dates, for example "15 Oct – 14 Nov"
**And** when the range crosses a year, both dates include the year, for example "15 Dec 2026 – 14 Jan 2027"

**Given** Week or Year is selected
**When** it renders
**Then** Week starts Monday (local time) and Year is the calendar year, with dates in the subtitle

**Given** counted transactions in INR and USD in the range
**When** totals render
**Then** debits and credits are shown separately, one line per currency in `money-hero`, debits with "−" in `debit` and credits with "+" in `credit`, never summed across currencies
**And** review and ignored rows are excluded (shared `isCounted`)

**Given** no counted transactions in the range
**When** Insights renders
**Then** it shows "Nothing logged yet. Add one, or let your bank SMS land here." with Add (plus "Turn on SMS capture" only when capture is off) instead of empty totals

---

### Story 5.2: Category breakdown

As a user,
I want a category breakdown chart for the selected range,
So that I can see my biggest spending areas at a glance and dig into them.

**Requirements:** FR32 (category breakdown); UX-DR27 (chart, summary, TalkBack list, drill-down)
**Shared files:** `lib/domain/ledger/rules/category_totals.dart`, `lib/ui/screens/insights/category_chart.dart`, `lib/ui/screens/all_transactions/**` (adds optional range and filter arguments)

**Acceptance Criteria:**

**Given** a pure `categoryTotals(snapshotOrRows, range)` function
**When** it runs
**Then** it returns, per currency and per direction, each category's total as `Money`, sorted by total descending and then by category name ascending, never mixing currencies or directions

**Given** debits in INR for the range
**When** the chart renders
**Then** it is a horizontal bar chart (not a pie), one bar per category, each labeled directly with the category name and amount, with no detached legend
**And** bars use `rounded.xs`, category color only for the bar fill, and the category icon next to its name

**Given** credits, or another currency
**When** the screen renders
**Then** each direction and each currency gets its own chart

**Given** a chart
**When** it renders
**Then** a one-line summary sits above it, for example "Food is your biggest spend this month, ₹4,850"

**Given** TalkBack is on
**When** the user reaches the chart
**Then** the same data is available as a list of "Food, ₹4,850" items in descending order

**Given** a category bar
**When** the user taps it
**Then** All transactions opens filtered to that category and the selected range, with the Counted filter preselected, so the rows add up to the bar's amount

**Given** no data for a direction or currency
**When** the screen renders
**Then** that chart is omitted, with no empty axes

---

### Story 5.3: Overall health on Insights

As a user,
I want overall health shown on Insights,
So that I can see my spending and my budget health side by side.

**Requirements:** FR32 (overall health on Insights), FR33; AD-5 (overall health); UX-DR27
**Shared files:** `lib/ui/screens/insights/**`
**Depends on:** Epic 2 🚦 Game-open (`overallHealth` and `gameSnapshotProvider`)

**Acceptance Criteria:**

**Given** at least one active budget
**When** Insights renders
**Then** it shows the overall health percentage in `display`, colored by band (healthy, low, debt) with a text band label, read from the shared `overallHealth`
**And** a negative `overallHealth` shows as 0% with the "Debt" band label, matching Home (Story 2.7)

**Given** no active budgets
**When** Insights renders
**Then** the overall-health block is hidden

**Given** a budget changes
**When** the snapshot updates
**Then** the figure updates on the next render
