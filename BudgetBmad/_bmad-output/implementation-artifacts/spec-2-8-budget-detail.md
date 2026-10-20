---
title: 'Story 2.8: Budget detail'
type: 'feature'
created: '2026-10-20'
status: 'done'
baseline_commit: '7a62d85112f2427cfa59dbda09dd66f219d2239c'
review_loop_iteration: 0
followup_review_recommended: false
context:
  - '{project-root}/_bmad-output/implementation-artifacts/epic-2-context.md'
  - '{project-root}/_bmad-output/planning-artifacts/ux-designs/ux-BudgetMane-2026-10-15/DESIGN.md'
warnings: ['oversized']
deferred: []
---

<intent-contract>

## Intent

**Problem:** Users see a bar's HP, but not how it got there: no period dates, no carry explanation, no past periods, and no sign of transactions that deal no damage because they lack a rate. Taps on bars lead nowhere useful.

**Approach:**
- **Budget detail screen:** pushed from a Budgets-tab card or a Home health-card bar. It shows:
  - HP, period, streak and band
  - carry, with its toggle
  - the past periods, with status chips
  - "Not counted yet"
- **Data:** all of it is derived in state from the game snapshot through pure rules.
- **Needs-rate chip:** added to the shared `TransactionTile`.

## Boundaries & Constraints

**Always:**
- **Navigation:** `BudgetDetailScreen.route(budgetId)` is a `MaterialPageRoute`, pushed with `Navigator.of(context)` onto the current tab's navigator.
  - **Budgets tab:** `BudgetCard` gains an optional `onTap`, which makes it a button with an `InkWell` at `rounded.xl`. `BudgetsScreen` passes the push.
  - **Home:** `HealthCard`'s single `_open` call site now pushes the detail instead of selecting the Budgets tab. `ShellNavigation` stays in place.
- **Screen layout:** `BackHeader` with the category name, then the sections below in order. The page scrolls in a `ListView` with `ShellInsets.scroll` padding. No Edit limit, Reset or End yet (Story 2.9).
  1. **Header:**
     - `budgetDetailPeriod`: "HP · Oct 15 – Nov 14", in `meta`.
     - HP in `AppTypography.moneyHero`, `inkPrimary`. Debt reads "−₹1,200".
     - The summary line: `budgetDetailSummary` "left of {maxHp} · {days}" when HP ≥ 0, or `budgetDetailDebtSummary` "in debt · max HP {maxHp} · {days}". `{days}` is the existing `budgetDaysLeft` or `budgetLastDay`.
     - The band label `budgetBandLabel` (Healthy / Low / Debt) as text.
     - A Phosphor `Fire` icon with `budgetDetailStreak`, a plural with 0: "No periods survived yet" / "1 period survived" / "{n} periods survived".
     - Then the existing `HealthBar`.
  2. **Carry:**
     - When `carried > 0`: `budgetCarriedFrom` "{amount} carried from {start} – {end}.", using the previous period's first and last local dates.
     - A `Switch` row labelled `budgetCarry`, with `budgetCarryHint` beneath it, always shown. Toggling calls the new `BudgetsNotifier.setCarryPenalty(budgetId, value)`, which calls `BudgetRepository.setCarryPenalty`. The bar updates through the snapshot on the next render.
     - A `DataError` shows `budgetCarrySaveFailed` inline under the switch.
  3. **Past periods:**
     - The `budgetPastPeriods` caps header, then one row per closed period, newest first.
     - **Row title:** `budgetPeriodRange` "{start} – {end}".
     - **Row meta:** `budgetPastPeriodMeta` "Limit {limit} · {spent} spent".
     - **Status chip:** a `StatusChip`.
     - With no closed periods: `budgetPastPeriodsEmpty` "No past periods yet."
  4. **Not counted yet:**
     - Shown only when non-empty: the `budgetNotCounted` caps header, then a `TransactionTile` per row, newest first.
     - A tap opens the edit sheet (`showTransactionSheet(context, editing: item)`), with the deleted snackbar as on Home. There is no swipe-delete.
- **Period status:** a pure rule `periodStatus(...)` in `lib/domain/game/rules/period_status.dart`, built on `terms.dart`, returns `PeriodStatus { survived, debt, partial, inGrace }`, checked in this order:
  1. `inGrace` if not `isFinal`.
  2. `survived` if `isSurvived`.
  3. `debt` if `hp < 0` or `survivalHp < 0`.
  4. `partial` otherwise.
- **Past periods rule:** `pastPeriods(budget, {limits, resets, ledger, periodStartDay, clock, nowUtcMs, memo})` in the same file walks back from the period before the current one (via `budgetPeriodAt(start − 1)`) until null.
  - For an active budget, it returns `PastPeriod{TimeRange period, Money limit, Money netSpend, Money hp, PeriodStatus status}`, newest first.
  - `hp` is `maxHp − netSpend` with carry.
  - `PeriodStatus` and `PastPeriod` live in `domain/budget/model/`.
- **StatusChip** (`lib/ui/widgets/status_chip.dart`): a `rounded.full` pill on `surfaceRaised2`, with `inkPrimary` text in `meta` and a leading Phosphor glyph:
  - Survived: `CheckCircle`, `hpHealthy`
  - Debt: `WarningCircle`, `hpDebt`
  - Partial: `CircleHalf`, `inkSecondary`
  - In grace: `HourglassMedium`, `inkSecondary`
  - Labels: `budgetStatusSurvived`, `budgetStatusDebt`, `budgetStatusPartial`, `budgetStatusInGrace`.
- **Detail data:** `budgetDetailProvider` is a `Provider.family<AsyncValue<BudgetDetail?>, String>` in `lib/state/budget/budget_detail_provider.dart`.
  - **Fields:** the budget's `BudgetCardData` (as `budgetCardsProvider` builds it), `carriedFrom` (the previous period's first and last local dates, or null when nothing is carried), the current period's first and last local dates, `List<PastPeriodItem>` (a `PastPeriod` plus its local first and last dates), and `List<TransactionListItem> notCounted`.
  - **Not counted:** the snapshot's counted rows in the budget's category where `needsRate(t, budget)` holds and `startedAt ≤ occurredAt` (and `< endedAt` when set).
  - **Null case:** the provider yields null when the budget is missing, ended or has no current period. The screen then shows `budgetDetailUnavailable`.
  - **Errors:** an error passes through, and the screen shows `budgetLoadFailed`.
  - **Derivation:** a public `deriveBudgetDetail` in `budget_views_provider.dart` does the work, reusing `_SnapshotIndex` and its memo. Local dates come from `localWallClock`, in state only.
- **Needs-rate chip:**
  - **Provider:** `needsRateCurrencyProvider` (`Provider.family<String?, Transaction>`, in `lib/state/budget/`) yields the budget's currency when `t.categoryId` has an active budget and `needsRate(t, budget)` holds, else null. It ignores status.
  - **Tile:** `TransactionTile` gains `String? needsRateCurrency`. When it is set, a `review-chip` shows under the meta line: `budgetNeedsRate` "Needs rate", in `review` on `reviewSoft`, `rounded.full`. The row's semantics label becomes `budgetSemanticsWithNote(rowSentence, budgetNeedsRateHint(currency))`, where the hint is "Needs a rate to count toward your {currency} budget.".
  - **Callers:** `RecentSlot`, `AllTransactionsScreen` and the detail list pass it.
- **UI rules:**
  - No string literals in `ui/`; new keys start with `budget` and have descriptions. Run `flutter gen-l10n`.
  - `ui/` imports only `domain/**/model/`, `state/`, Flutter and `l10n/`. The UI formats dates with `DateFormat.MMMd(locale)` from the local `DateTime`s it receives.
  - `hp-*` colors only appear on bars and chip glyphs.
  - Contrast ≥ 4.5:1 for chip text in light, dark and amoled.
  - Layouts hold at 200% text.

**Never:**
- No Edit limit, Reset, End or ended-budget detail (Story 2.9), and no damage animation (Story 2.11).
- No schema change, and no change to the rules in `hp.dart`, `max_hp.dart`, `net_spend.dart`, `budget_period.dart` or `terms.dart`.
- No stored derived values (AD-2), and no new color tokens.

## I/O & Edge-Case Matrix

Dates are IST; "now" is 2026-10-20 09:00 with `periodStartDay` 1 unless stated.

| Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----------|--------------|---------------------------|----------------|
| Open from Budgets | tap the Food card | detail pushed on the Budgets tab: "HP · Oct 1 – Oct 31", "₹3,200", "left of ₹8,000 · 12 days left", "Healthy", streak text | none |
| Open from Home | tap the Food bar in the health card | detail pushed on the Home tab (the Budgets tab is not selected) | none |
| Debt header | limit 5000, spend 6200 | "−₹1,200", "in debt · max HP ₹5,000 · 12 days left", "Debt" | none |
| Carry shown | carry on, September closed at −1,200 against 8000 | "₹1,200 carried from Sep 1 – Sep 30."; the switch is on | none |
| Toggle carry | switch off | `setCarryPenalty(id, false)`; the carried line disappears and max HP returns to the limit | `DataError` shows `budgetCarrySaveFailed` |
| Survived | Sep fully in life, final, spend ≤ limit | row "Sep 1 – Sep 30", "Limit ₹8,000 · ₹7,420 spent", Survived chip | none |
| Debt period | Sep spend over the limit | Debt chip | none |
| Partial | the budget started 10 Sep, Sep closed with HP ≥ 0 | Partial chip | none |
| Reset-ended | a reset on 20 Sep; the 1–20 Sep part closed with HP ≥ 0 | Partial chip for that part | none |
| In grace | now 2026-10-02 10:00, Sep just closed | In grace chip | none |
| No past periods | the budget started this period | "No past periods yet." | none |
| Not counted | a USD Food debit with no INR converted, in the budget's life | listed under "Not counted yet" with the Needs rate chip; it adds no damage | none |
| Converted counts | a USD debit converted to INR | not listed; it counts | none |
| Chip anywhere | the same USD row on Home recent and All transactions | a "Needs rate" chip; semantics end with "Needs a rate to count toward your INR budget." | none |
| No budget, no chip | a USD row in a category with no active budget | no chip | none |
| Unavailable | the budget is ended while detail is open | `budgetDetailUnavailable` | none |
| Load failure | the snapshot errors | `budgetLoadFailed` | error shown |
| Text scale 2.0 | detail with all sections | no overflow | none |

</intent-contract>

## Code Map

- `lib/domain/game/rules/terms.dart` -- `graceEnd`, `isFinal(period, now, clock)`, `startedOnBoundary`, `endedOnBoundary`, `survivalHp(...)` (throws `StateError` on a missing limit), `isSurvived(...)`, and `periodStreak` (its walk-back pattern via `budgetPeriodAt(p.startUtcMs - 1)` is the one to copy). Read-only.
- `lib/domain/budget/rules/`:
  - `budget_period.dart` (`budgetPeriodAt`)
  - `max_hp.dart` (`maxHp`, `carriedPenalty`, `MaxHpMemo`)
  - `net_spend.dart` (`netSpend`, `needsRate`, `countedAmount`)
  - `hp.dart` (`hp`)
  - `period_limit.dart` (`periodLimit`)
  - `display.dart` (`hpBandOf`, `daysLeftInPeriod`)
  - All read-only.
- `lib/domain/budget/model/budget_view.dart`, `budget_card_data.dart` and `hp_band.dart` -- follow their `==`/`hashCode`/`toString` style for `PastPeriod`.
- `lib/state/budget/budget_views_provider.dart` -- `deriveBudgetViews`, `_viewOf`, `_SnapshotIndex` (`ledgerByCategory`, `limitsByBudget`, `resetsByBudget`, `memo`) and `_indexOf`. Add `deriveBudgetDetail` here so it shares the index.
- `lib/state/budget/budgets_provider.dart` -- `BudgetsNotifier` (add `setCarryPenalty`), `budgetCardsProvider` (copy its `BudgetCardData` construction and error/loading combination).
- `lib/data/repositories/budget_repository.dart:202` -- `setCarryPenalty(budgetId, bool)`, which throws `DataError` on an ended or missing budget.
- `lib/state/game_snapshot_provider.dart` -- `GameSnapshot` (`budgets`, `limits`, `resets`, `transactions` (counted only), `periods`, `settings`, `clock` and `nowUtcMs`).
- `lib/state/transactions/transactions_provider.dart:30` -- `TransactionListItem(transaction, localOccurredAt)`; reuse it for not-counted rows.
- `lib/domain/time/rules/local_time.dart` -- `localWallClock(utcMs, clock)`, for local dates in state.
- `lib/ui/widgets/transaction_row.dart` -- `TransactionTile`, `formatMoney`; add `needsRateCurrency` and the chip.
- `lib/ui/screens/home/recent_slot.dart:117` and `lib/ui/screens/all_transactions/all_transactions_screen.dart:121` -- the tile call sites; `_edit` and `showDeletedSnackbar` are the edit-tap pattern.
- `lib/ui/screens/home/health_card.dart` -- `_TappableBar._open` (the single call site to retarget).
- `lib/ui/widgets/budget_card.dart` and `lib/ui/screens/budgets/budgets_screen.dart` -- add the card tap.
- `lib/ui/widgets/headers/back_header.dart` -- `BackHeader(title:)` for pushed screens; `lib/ui/screens/all_transactions/all_transactions_screen.dart` is a pushed-screen example.
- `lib/ui/widgets/health_bar.dart` -- reuse it unchanged in the header.
- `lib/ui/theme/` -- `app_typography.dart` (`moneyHero`, `meta`, `labelCaps`), `app_colors.dart` (`surfaceRaised2`, `review`, `reviewSoft`, `hp*` and `ink*`), `app_tokens.dart`.
- `lib/l10n/app_en.arb` -- existing `budgetBandLabel`, `budgetDaysLeft`, `budgetLastDay`, `budgetCarry`, `budgetCarryHint`, `budgetLoadFailed`, `budgetSemanticsWithNote` and `ledgerRowSemantics`.
- Tests:
  - `test/ui/screens/budgets_screen_test.dart` and `home_health_test.dart` -- the harness: `MutableClock`, `stillClockTickOverride()`, `budget()`/`spend()`, `settle()`.
  - `test/ui/screens/home_health_test.dart` -- the test "tapping the Food bar selects the Budgets tab" must change to expect the detail.
  - `test/domain/game/` -- the terms tests' fixtures, for the rule tests.
  - `test/support/contrast.dart`.

## Tasks & Acceptance

**Execution:**
- `lib/domain/budget/model/period_status.dart` and `past_period.dart` -- the models.
- `lib/domain/game/rules/period_status.dart` -- `periodStatus` and `pastPeriods`; tests in `test/domain/game/period_status_test.dart` covering every status, newest-first order, a reset split and carry-adjusted hp.
- `lib/state/budget/budget_views_provider.dart` -- `deriveBudgetDetail`.
- `lib/state/budget/budget_detail_provider.dart` -- `BudgetDetail`, `PastPeriodItem` and `budgetDetailProvider`.
- `lib/state/budget/needs_rate_provider.dart` -- `needsRateCurrencyProvider`.
- `lib/state/budget/budgets_provider.dart` -- `BudgetsNotifier.setCarryPenalty`.
- Provider tests: `test/state/budget/budget_detail_provider_test.dart` (detail fields, carriedFrom, not-counted filter, null when ended, error) and `test/state/budget/needs_rate_provider_test.dart`.
- `lib/ui/widgets/status_chip.dart` -- `StatusChip(status)`.
- `lib/ui/widgets/transaction_row.dart` -- `needsRateCurrency` and the chip. Update `recent_slot.dart` and `all_transactions_screen.dart` to pass it.
- `lib/ui/screens/budget_detail/budget_detail_screen.dart` -- `BudgetDetailScreen` with `route(budgetId)` and keys (`heroKey`, `summaryKey`, `bandKey`, `streakKey`, `carriedKey`, `carrySwitchKey`, `carryErrorKey`, `pastEmptyKey`, `pastRowKey(startUtcMs)`, `notCountedKey`, `unavailableKey`, `errorKey`).
- `lib/ui/widgets/budget_card.dart`, `lib/ui/screens/budgets/budgets_screen.dart` and `lib/ui/screens/home/health_card.dart` -- the taps.
- `lib/l10n/app_en.arb` plus the regenerated `app_localizations*.dart` -- the new `budget*` keys named above.
- Widget tests:
  - `test/ui/screens/budget_detail_screen_test.dart` -- every matrix row through `BudgetManeApp(registrations: buildRegistrations())`, plus chip contrast and 200% scale.
  - `test/ui/widgets/status_chip_test.dart`.
  - Chip tests for `TransactionTile` on Home and All transactions.
  - Update the Home bar-tap test.

**Acceptance Criteria:**
- Given `test/architecture_test.dart` and `test/ui/widgets/ui_scan_test.dart`, when they run, then they pass.
- Given a pushed detail, when the user presses back, then the tab returns to the screen it came from.
- Given the change, when `flutter analyze` and `flutter test` run, then there are zero issues and all tests pass.

## Spec Change Log

## Review Triage Log

### 2026-10-20 — Review pass
- verdicts: 29 findings — high 0, medium 2, low 24, false 3, maybe-false 0
- findings:
  - `[low]` `[patch]` verification-gap: deleting a row opened from "Not counted yet" isn't tested for the deleted snackbar — Patched: a widget test deletes from the sheet and expects the snackbar.
  - `[low]` `[patch]` verification-gap: nothing checks the carry switch is disabled while a save is in flight — Patched together with the carry-state fix: a test with a blocking notifier shows the switch disabled, a single call, and no flip back.
  - `[low]` `[patch]` verification-gap: no test shows a throwing rule in `budgetDetailProvider` becoming `AsyncError` — Patched: a provider test with a missing limit version.
  - `[low]` `[patch]` verification-gap: the tappable BudgetCard's button role is not asserted — Patched: a semantics assertion (button, tap action, merged label).
  - `[low]` `[reject]` intent: the chip shows "Needs rate" and the full sentence only in TalkBack — DESIGN.md (285) and EXPERIENCE.md (111) give the visible label as "Needs rate"; the sentence is the explanation, and TalkBack reads it.
  - `[low]` `[reject]` intent: dates render as "Sep 1 – Sep 30", not the epic example's "15 Sep" — The format is `DateFormat.MMMd` for the locale; in English it comes out month-first. The epic's string is an example, not a format spec.
  - `[medium]` `[patch]` intent: "period streak" shown as "N periods survived", which contradicts the chips after a broken run — Patched with the blind row below. Note: this deviates from the intent-contract's literal copy ("No periods survived yet" / "N periods survived") to match the epic's "period streak", which `periodStreak` (consecutive) measures.
  - `[low]` `[reject]` intent: "Not counted yet" covers counted rows in the budget's life, while the chip ignores status and life — Both follow the intent-contract. The chip matches the epic AC literally ("any row … active budget and `needsRate`"). The list scope is the recorded design note.
  - `[false]` `[reject]` intent: the toggle is always shown and goes through the notifier — Always showing it is a superset of "when carry applies", needed to turn carry on. The notifier only delegates to `BudgetRepository.setCarryPenalty`, and the success path is tested against the DB.
  - `[low]` `[reject]` intent: the wider Debt rule is tested only at domain level — The rule is pure, and its status reaches the chip through the same path as the other statuses, which are tested on screen.
  - `[low]` `[reject]` intent: the chip must be passed at each call site — All three tile call sites pass it. Making the tile a Consumer would put state into a shared presentational widget.
  - `[false]` `[reject]` intent: sprint status is not updated — By repo convention, sprint status changes in a separate chore PR.
  - `[low]` `[reject]` blind: the chip disagrees with the not-counted list for review and pre-start rows — Same as the intent row; the code follows the contract and the epic AC.
  - `[low]` `[reject]` blind: a past row can read "Survived" with spend over the limit when a backdated row was created after grace — This follows AD-8 (survival is frozen at grace end, while the ledger figures are live). It needs a backdated entry made more than 3 days after the period closed. Choosing which spend to show is a product decision, so it is listed under residual risks.
  - `[medium]` `[patch]` blind: the streak text is wrong after a streak breaks — Patched: `budgetDetailStreak` now reads "No streak yet" / "N periods survived in a row".
  - `[low]` `[patch]` blind: the carry switch flips back for a frame after a successful save — Patched: the requested value shows until the snapshot's `carryPenalty` matches it.
  - `[low]` `[patch]` blind: an `Error` in `_setCarry` leaves the switch disabled for good — Patched: the state is reset in `finally`.
  - `[low]` `[reject]` blind: `periodStatus` recomputes HP and survival per period — The cost runs only on the detail screen and grows with the budget's period count (36 over 3 years). `survivalHp` takes no memo, and `terms.dart` is read-only in this story.
  - `[low]` `[reject]` blind: circular import between the views and detail providers — Dart allows it and analyze is clean. It keeps the shared `_SnapshotIndex` private, as the spec intends.
  - `[low]` `[reject]` blind: `BudgetDetail` has no `==` — The snapshot only re-emits on a data change, so an equality check would save little.
  - `[low]` `[reject]` blind: the loading state is blank — It lasts only the first frames, and `TotalsSlot` and `HealthCard` do the same.
  - `[low]` `[patch]` blind: dead code — Patched: `_notCounted` uses `detail.card.category`. The `endedAt` clause stays because the spec requires it and it guards future ended-budget detail (2.9).
  - `[low]` `[reject]` blind: the days-left ternary is duplicated in the card and the detail — Two call sites of one threshold already named in the ARB. Story 2.11 reworks the card.
  - `[low]` `[reject]` blind: missing tests (categories error, unknown category, carried-debt negative HP case) — Partly covered by the patched provider test. The rest are rare paths; negative HP from carry is covered in `max_hp` tests.
  - `[false]` `[reject]` blind: the spec is missing from the diff — The spec is the claims file and is kept out of the review diff on purpose. Sprint status is a separate PR.
  - `[low]` `[reject]` edge: chip on rows before `startedAt` — Same as the chip rows above.
  - `[low]` `[patch]` edge: the switch flips back before the snapshot re-emits — Same patch as the blind row.
  - `[low]` `[patch]` edge: an `Error` leaves the switch disabled — Same patch as the blind row.
  - `[low]` `[reject]` edge: past periods are O(n²) per rebuild with carry on — Same as the blind performance row.

## Design Notes

**Debt versus Partial.** The epic defines Debt as "closed with HP < 0" and Partial as "HP ≥ 0 but can't count as survived". A final period that spans the whole calendar period with HP ≥ 0 can still fail survival when `survivalHp < 0`: the limit was raised mid-period, so survival used the lower one. Debt covers both measures (`hp < 0 || survivalHp < 0`), because the period failed on spending. Partial is kept for structural reasons only: a partial first period, or one ended by a reset.

**Not-counted scope.** These are rows within the budget's life, because a rate on any of them changes this budget's numbers (current or past periods, live). Rows from before `startedAt` never count toward this budget, so "not counted yet" would be untrue for them.

**Detail data in state.** `BudgetDetail` holds `TransactionListItem`s (a state type), so it lives in `lib/state/`. `PastPeriod` and `PeriodStatus` are pure and live in `domain/budget/model/`.

## Verification

**Commands:**
- `flutter gen-l10n` -- expected: regenerates `lib/l10n/app_localizations*.dart` with no errors
- `flutter analyze` -- expected: No issues found
- `flutter test` -- expected: all tests pass (put Flutter's `bin` first on PATH: `/c/Users/abhin/flutter/bin`)

## Auto Run Result

Status: done

**Summary:**
- **Budget detail screen:** opened by tapping a Budgets-tab card or a Home health-card bar, and pushed onto the current tab. Back returns to where you came from. It shows:
  - **Header:** the period dates ("HP · Oct 1 – Oct 31"), HP in `moneyHero`, the "left of ₹8,000 · 12 days left" summary (or the debt variant), a band label, the period streak with a flame, and the health bar.
  - **Carry:** "₹1,200 carried from Sep 1 – Sep 30." when debt is carried, and an always-visible carry switch with its consequence. Saves go through `BudgetsNotifier.setCarryPenalty`. The switch holds the requested value until the snapshot catches up, and a failure shows inline.
  - **Past periods:** newest first, each with limit and spend and a status chip: Survived, Debt, Partial or In grace.
  - **"Not counted yet":** counted rows in the budget's life that need a rate. A tap opens the edit sheet.
- **Rules:** new pure rules `periodStatus` and `pastPeriods` (`domain/game/rules/period_status.dart`).
- **Needs-rate chip:** a "Needs rate" review chip on transaction rows (Home recent, All transactions, detail) whose category's active budget can't count them. TalkBack adds "Needs a rate to count toward your INR budget."
- **Tappable Budget card:** now read by TalkBack as one button node. Fixing this moved HealthBar's TalkBack sentence into `HealthBar.semanticsLabel`; the spoken text is unchanged.

**Files changed:**
- **Domain:**
  - `lib/domain/budget/model/period_status.dart` and `past_period.dart`: new models.
  - `lib/domain/game/rules/period_status.dart`: status and past-period rules.
- **State:**
  - `lib/state/budget/budget_views_provider.dart`: `deriveBudgetDetail`.
  - `budget_detail_provider.dart`: `BudgetDetail`, `PastPeriodItem`, `LocalDates` and the family provider.
  - `needs_rate_provider.dart`: the chip provider.
  - `budgets_provider.dart`: `setCarryPenalty`.
- **UI:**
  - `lib/ui/screens/budget_detail/budget_detail_screen.dart`: the screen.
  - `lib/ui/widgets/status_chip.dart`: the status chip.
  - `transaction_row.dart`: the chip.
  - `budget_card.dart`: tap plus merged semantics.
  - `health_bar.dart`: semantics helper.
  - `budgets_screen.dart`, `health_card.dart`, `recent_slot.dart` and `all_transactions_screen.dart`: wiring.
- **Strings:** `lib/l10n/app_en.arb` and the regenerated `app_localizations*.dart`.
- **Tests:**
  - new: rule tests, provider tests, `status_chip_test`, `budget_detail_screen_test`
  - updated: `home_health_test` (the bar tap now opens the detail) and `budget_card_test`.

**Review findings:** 29 in total: 0 high, 2 medium, 24 low and 3 false.
- **Patched:**
  - streak wording (medium; the two medium rows are one entry)
  - carry-switch state: no flip back, the `finally`, disabled while saving
  - not-counted category lookup
  - four test gaps: deleted snackbar, pending save, throwing rule, card button semantics
- **Deferred:** none.
- **Rejected:** 18 (15 low, 3 false). Reasons are in the Review Triage Log.

**Deviation to confirm:** `budgetDetailStreak` reads "No streak yet" / "N periods survived in a row" rather than the intent-contract's literal "No periods survived yet" / "N periods survived". `periodStreak` counts consecutive periods, and the epic asks for "the period streak".

**Follow-up review recommendation:** false. One medium entry was patched; the others were low.

**Verification:** `flutter gen-l10n` clean, `flutter analyze` no issues, `flutter test` all 845 passed (Flutter 3.47.7 `bin` first on PATH). Every I/O matrix row is covered by a test that ran.

**Residual risks:**
- A past period can read "Survived" while its row shows spend over the limit. This happens when a backdated row was entered more than 3 days after the period closed: AD-8 freezes survival at grace end, while the shown spend is live.
- The chip appears on review rows and rows dated before the budget started (per the epic AC), while "Not counted yet" lists only counted rows in the budget's life.
- `periodStatus` recomputes survival per period without a memo, which costs more for long carry-on histories. It only runs on the detail screen.
