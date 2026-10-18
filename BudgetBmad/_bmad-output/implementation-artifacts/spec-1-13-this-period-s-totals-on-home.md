---
title: "Story 1.13: This period's totals on Home"
type: 'feature'
created: '2026-10-18'
status: 'done'
baseline_revision: 'f6018303c0980516907d7b3e9906fc47a8c1a48a'
review_loop_iteration: 0
followup_review_recommended: false
context:
  - '{project-root}/_bmad-output/implementation-artifacts/epic-1-context.md'
  - '{project-root}/_bmad-output/implementation-artifacts/spec-1-12-all-transactions.md'
warnings: ['oversized']
deferred: []
---

<intent-contract>

## Intent

**Problem:** Home has no totals: the user can't see what went out and came in this period, and the empty-ledger state has no Add action of its own.

**Approach:** A pure totals rule sums counted transactions in the current `period` range into per-currency debit and credit lists; a `periodTotalsProvider` feeds a new Home `totals` slot ("THIS PERIOD", a Spent column and a Received column, one line per currency). The empty-ledger message in the `recent` slot gains an Add button.

## Boundaries & Constraints

**Always:**
- Counted = existing `isCounted(t)` (`lib/domain/ledger/rules/counted.dart`, AD-5); its tests already cover all four statuses — keep them.
- `totals.dart` is pure (AD-1/AD-2): input = transactions + `TimeRange` + leading currency; a row counts iff `isCounted(t)` and `range.contains(t.occurredAt)`. Sums `t.amount` (the original currency, never `converted`), grouped by `amount.currency`, with `Money.+` only (never across currencies, AD-4).
- Currency order in each list: the default currency first, then ISO codes ascending. Zero-total currencies never appear.
- Range = `rangeFor(RangeKind.period, clock.nowUtcMs(), periodStartDay: settings.periodStartDay, clock: clock)`, computed in `state/`, re-evaluated on every ledger emission and whenever `periodStartDay` or `defaultCurrency` changes. Nothing persisted.
- Totals slot: `labelCaps` "THIS PERIOD" header (`Semantics(header)`), then a Spent column and a Received column side by side; each line is `ledgerAmountDebit`/`ledgerAmountCredit` of `formatMoney` in `AppTypography.moneyRow` (tabular) coloured `colors.debit`/`colors.credit`. A column with no amounts is omitted. Each column is one `Semantics` node read as e.g. "Spent this period: ₹450, $12.99".
- Ledger has rows but nothing counted this period → slot shows `ledgerTotalsEmpty` "Nothing counted this period.". Ledger empty → totals slot renders nothing (the `recent` slot's empty state speaks).
- Empty ledger: `recent` slot keeps `ledgerRecentEmpty` copy and adds a `SecondaryButton` labelled with the existing `ledgerAdd` ("Add transaction") that calls `showTransactionSheet(context)`.
- Layout holds at 200% text scale; tap targets ≥48dp; no string literals in `ui/`; theme tokens only.

**Never:**
- A schema change, new dependency, stored total, or SQL aggregate.
- Summing or converting across currencies; using `converted` in totals.
- An SMS action or SMS wording (Epic 3); editing `lib/ui/shell/**` (register through `registerTransactions`).
- A clock-tick timer for period rollover while the app stays open (Story 2.5's clock tick).

## I/O & Edge-Case Matrix

| Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----------|--------------|---------------------------|----------------|
| Mixed currencies | counted INR debits 450+300, USD debit 12.99, INR credit 2000; default INR | debits `[₹750, $12.99]`, credits `[₹2,000]` | N/A |
| Excluded statuses | review + ignored rows in period | not in totals | N/A |
| Out of range | counted row before period start / at range end | excluded (half-open range) | N/A |
| Leading currency | default USD, rows in EUR, INR, USD | order USD, EUR, INR | N/A |
| Converted present | USD row with converted ₹1,080 | adds $12.99 to USD only | N/A |
| Nothing counted | rows exist, none counted in period | `ledgerTotalsEmpty` | N/A |
| Empty ledger | no rows | totals slot empty; recent shows message + Add button | N/A |
| Period day change | `periodStartDay` 1 → 15 | totals re-derived for new range | N/A |
| Overflow / stream error | sum exceeds int64 or repository throws | slot shows `ledgerTotalsLoadFailed` "Couldn’t work out this period’s totals." | provider error, `retry: null` |

</intent-contract>

## Code Map

- `lib/domain/ledger/rules/counted.dart` -- `isCounted`; reuse unchanged. `test/domain/ledger/counted_test.dart` already covers the four statuses.
- `lib/domain/time/rules/ranges.dart` -- `rangeFor(RangeKind.period, utcMs, periodStartDay:, clock:)`; `TimeRange.contains` is half-open (`lib/domain/time/model/time_range.dart`).
- `lib/domain/money/model/money.dart` -- `Money.+` throws `CurrencyMismatchError`/`MoneyOverflowError`.
- `lib/domain/ledger/model/period_totals.dart` (new) -- `PeriodTotals({List<Money> debits, List<Money> credits})`, unmodifiable lists, `==`/`hashCode`, `isEmpty`.
- `lib/domain/ledger/rules/totals.dart` (new; shared file named by the epic) -- `PeriodTotals totalsFor(Iterable<Transaction> ledger, TimeRange range, {required String leadingCurrency})`.
- `lib/data/repositories/transaction_repository.dart` -- `watchAll()` (Story 1.12); reuse, no change.
- `lib/state/ledger/ledger_provider.dart` -- add `periodTotalsProvider`: `StreamProvider<PeriodTotals?>` with `retry: (_, _) => null`; watches `clockProvider`, `transactionRepositoryProvider`, `settingsProvider.select(periodStartDay)` and `.select(defaultCurrency)`; maps `watchAll()` → `null` when the ledger is empty, else `totalsFor(...)` with the range computed at each emission. Not autoDispose-sensitive (Home keeps it alive).
- `lib/ui/screens/home/totals_slot.dart` (new) -- `TotalsSlot` `ConsumerWidget`; layout per Always; padding `EdgeInsets.only(top: AppSpacing.s6)` like `recent_slot.dart`; keys `TotalsSlot.emptyKey`, `errorKey`, `debitsKey`, `creditsKey`. Format with `formatMoney` from `lib/ui/widgets/transaction_row.dart:20` and `l10n.localeName`.
- `lib/ui/screens/home/register_transactions.dart` -- also register `HomeSlot.totals` → `const TotalsSlot()`.
- `lib/ui/screens/home/recent_slot.dart:200` -- empty branch: message + `SecondaryButton` (`lib/ui/widgets/buttons/secondary_button.dart`) with key `RecentSlot.addKey`, left-aligned.
- `lib/l10n/app_en.arb` -- new `ledgerThisPeriod` "This period", `ledgerSpent` "Spent", `ledgerReceived` "Received", `ledgerTotalsEmpty` "Nothing counted this period.", `ledgerTotalsLoadFailed` "Couldn’t work out this period’s totals.", `ledgerTotalsSemantics` "{label} this period: {amounts}"; then `flutter gen-l10n`.
- Tests: `test/support/test_database.dart`, `fixed_clock.dart`, `test/ui/shell/shell_harness.dart`; patterns in `test/state/ledger/ledger_provider_test.dart`, `test/ui/screens/home_recent_test.dart`, `test/ui/screens/all_transactions_screen_test.dart` (200% scale + tap-target guideline checks).

## Tasks & Acceptance

**Execution:**
- [x] `lib/domain/ledger/model/period_totals.dart`, `lib/domain/ledger/rules/totals.dart` -- value type + pure rule.
- [x] `test/domain/ledger/totals_test.dart` -- every matrix row except UI rows, using a fixed clock range.
- [x] `lib/state/ledger/ledger_provider.dart` -- `periodTotalsProvider`; `test/state/ledger/ledger_provider_test.dart` covers in-memory DB rows, empty ledger → null, `setPeriodStartDay` re-derives, error surfaces.
- [x] `lib/l10n/app_en.arb` -- keys above; run `flutter gen-l10n`.
- [x] `lib/ui/screens/home/totals_slot.dart`, `register_transactions.dart`, `recent_slot.dart` -- slot, registration, empty-ledger Add button.
- [x] `test/ui/screens/home_totals_test.dart` (new) + `home_recent_test.dart` update -- widget tests for the ACs below.

**Acceptance Criteria:**
- Given counted INR and USD rows this period, when Home renders, then the totals slot (directly above the `recent` slot) shows "−₹750" and "−$12.99" on separate lines under Spent in `debit` colour and "+₹2,000" under Received in `credit` colour, in tabular figures.
- Given only review/ignored or out-of-period rows, when Home renders, then the totals slot shows "Nothing counted this period.".
- Given an empty ledger, when Home renders, then the recent slot shows "Nothing logged yet. Add one." with an Add transaction button that opens the transaction sheet, and the totals slot shows nothing.
- Given Home with totals, when the user adds a row through the sheet, then totals update without restart.
- Given Home with totals, when `periodStartDay` changes, then totals re-derive for the new period.
- Given the totals slot at text scale 2.0 with `androidTapTargetGuideline` and `labeledTapTargetGuideline`, when checked, then they pass with no overflow.
- Given `flutter analyze` and `flutter test`, when run, then zero issues and all pass (incl. `architecture_test.dart`).

## Spec Change Log

## Review Triage Log

### 2026-10-18 — Review pass
- verdicts: 25 findings — high 0, medium 2, low 17, false 6, maybe-false 0
- findings:
  - `[low]` `[reject]` (edge) Totals stay on the old period if a boundary passes while Home is open and nothing is written — Real, but it happens at most once a period and only with no write; the fix is a timer or lifecycle hook (new state). Story 2.5's clock tick owns it, as recorded in Design Notes.
  - `[false]` `[reject]` (edge) Totals use default settings when settings never loaded — `main()` awaits `SettingsNotifier.load()` before `runApp`; a failed load means the app never starts on unloaded settings.
  - `[low]` `[reject]` (edge) An error after data replaces valid totals with the error message — Only an int64 overflow or a broken local DB can raise it; same accepted trade-off as Story 1.12 triage #7.
  - `[low]` `[reject]` (edge) `toUpperCase()` on the header ignores locale — The app ships English only; same pattern as the RECENT header; revisit when a second locale is added.
  - `[medium]` `[patch]` (verification-gap) The "not retried" provider test passes without `retry: null` — Patched: the test now asserts the state is a final `AsyncError` and not loading.
  - `[false]` `[reject]` (blind) Regenerated l10n files are missing from the diff — They were excluded from the review diff by path filter on purpose; they are modified in the tree, `flutter gen-l10n` gives no further change, and analyze/test pass against them.
  - `[low]` `[patch]` (blind) `@ledgerAdd` description says TalkBack only, but it is now a visible button label — Patched: description covers both uses; l10n regenerated.
  - `[low]` `[reject]` (blind) TalkBack sentence splices a heading and joins amounts with a literal `', '` — English-only v0.1; same separator pattern already in `settings_sheet_parts.dart`; the fix adds keys and a separator scheme for no current user.
  - `[low]` `[reject]` (blind) No refresh on app resume after rollover — Same root as the first edge finding; Story 2.5.
  - `[medium]` `[patch]` (blind) The "not retried" test can't fail — Same defect as the verification-gap row; patched there.
  - `[low]` `[reject]` (blind) No test for recovery after an error — No defect shown; recovery is the normal stream re-emission already exercised by "follows writes".
  - `[low]` `[patch]` (blind) No credit-only column test — Patched: widget test for Received alone, no Spent column.
  - `[low]` `[patch]` (blind) `PeriodTotals` doc claims invariants its constructor does not enforce — Patched: doc now says `totalsFor` builds the lists that way.
  - `[low]` `[reject]` (blind) The 200% test can't catch amounts wrapping mid-number — Wrapping inside a half-width column at 200% is acceptable layout, not overflow; forcing single-line adds scale-down logic.
  - `[low]` `[reject]` (blind) The slot pops in after the first emission and shifts Recent — A local drift read lands within a frame or two; same accepted trade-off as Story 1.12 triage #13.
  - `[low]` `[reject]` (blind) Tests match literal copy instead of `l10n` keys — The literals deliberately pin the spec's exact copy; no harm named.
  - `[low]` `[reject]` (blind) "Directly above" placement is checked with `<=` only — Slot order is the fixed `HomeSlot` enum and `reviewPrompt` is empty in Epic 1; a stricter check adds nothing today.
  - `[low]` `[reject]` (blind) Header uppercasing ignores locale — Same as the edge row; English only.
  - `[false]` `[reject]` (intent) Empty-ledger copy omits "or read your SMS" from the epic AC — Story 1.10's human decision 4 fixed v0.1's copy as "Nothing logged yet. Add one." because SMS doesn't exist yet; showing an SMS promise with no SMS action would be the defect. Epic 3 swaps the copy with its action.
  - `[false]` `[reject]` (intent) `isCounted` is not touched by this diff — It already exists from Story 1.12 with tests for all four statuses; the epic AC is met.
  - `[low]` `[reject]` (intent) Real overflow is never driven through to the rendered message — The provider test covers overflow → error and the widget test covers error → message; the join adds no new behaviour.
  - `[low]` `[reject]` (intent) Period-day change is driven via the notifier, not the Settings screen — The Settings screen's path to `setPeriodStartDay` is tested in Story 1.8.
  - `[low]` `[reject]` (intent) Tap-target checks at 200% run over a slot with no tap targets — They guard the Home screen as a whole, incl. the new Add button; the overflow check covers the slot.
  - `[false]` `[reject]` (intent) Sprint status, task checkboxes and verification record are missing — Workflow bookkeeping done at finalize: tasks ticked, sprint status set to `review`, results recorded under Auto Run Result.
  - `[false]` `[reject]` (intent) Existing tests narrowed to `RecentSlot` and the shell probe moved to `reviewPrompt` — Required side effects of filling the `totals` slot; assertions keep their meaning.

## Design Notes

- **Empty-ledger copy:** the epic AC quotes the UX string "Nothing logged yet. Add one or read your SMS." with "the SMS action added by Epic 3". Story 1.10's human decision 4 already fixed v0.1's copy as "Nothing logged yet. Add one." because there is no SMS feature yet; this story keeps that copy and adds only the Add action. Epic 3 swaps the copy when it adds the SMS action.
- **Spent/Received columns** follow `mockups/key-home.html`'s "This period" card; the AC's "−"/"+" signs win over the mock's unsigned amounts.
- **Rollover while open:** the range is recomputed on each ledger emission or settings change; a period boundary passing with no write refreshes on the next one. Story 2.5's clock tick closes this.

## Verification

**Commands:**
- `flutter gen-l10n` -- expected: regenerates without errors.
- `flutter analyze` -- expected: "No issues found!"
- `flutter test` -- expected: all pass.

## Auto Run Result

**Summary:** Home now shows this period's counted debit and credit totals per currency in a new `totals` slot ("THIS PERIOD", Spent and Received columns, one signed line per currency, never summed across currencies). Totals come from a pure `totalsFor` rule over the `period` range and are recomputed on every ledger emission and on `periodStartDay`/`defaultCurrency` changes; nothing is stored. The empty-ledger message in the `recent` slot gains an Add transaction button.

**Files changed:**
- `lib/domain/ledger/model/period_totals.dart` (new) -- read-only debit/credit `Money` lists, value equality.
- `lib/domain/ledger/rules/totals.dart` (new) -- `totalsFor`: counted + in-range rows, original `amount` per currency, default currency first then ISO order, zero totals dropped.
- `lib/state/ledger/ledger_provider.dart` -- `periodTotalsProvider` (`null` for an empty ledger, `retry: null`).
- `lib/ui/screens/home/totals_slot.dart` (new) -- `TotalsSlot` with columns, empty and error states, per-column TalkBack sentence.
- `lib/ui/screens/home/register_transactions.dart` -- registers `HomeSlot.totals`.
- `lib/ui/screens/home/recent_slot.dart` -- empty-ledger `SecondaryButton` that opens the transaction sheet.
- `lib/l10n/app_en.arb` + regenerated `app_localizations*.dart` -- six new keys; `@ledgerAdd` description updated.
- Tests: new `test/domain/ledger/totals_test.dart`, `test/ui/screens/home_totals_test.dart`; extended `ledger_provider_test.dart`, `home_recent_test.dart`; `transaction_sheet_test.dart` and `app_shell_test.dart` narrowed/moved because the totals slot now shows amounts and owns the `totals` slot.

**Review findings:** 25 findings (high 0, medium 2, low 17, false 6). Patched: 1 medium entry (the "not retried" test could not fail; reported by two layers) and 3 low (`@ledgerAdd` description, credit-only test, `PeriodTotals` doc). Deferred: none. Rejected: 15 low and 6 false, each with its reason in the Review Triage Log (period rollover while open → Story 2.5; locale-aware caps and list separator → English-only v0.1; empty-ledger SMS copy → Story 1.10 human decision 4; and others).

**Follow-up review recommended:** false -- patched counts: high 0, medium 1, low 3; no high and fewer than two medium.

**Verification:** `flutter gen-l10n` gives no further change; `flutter analyze` "No issues found!"; `flutter test` 498 passed (467 before this story at 1.12's close, 497 before review patches). Matrix audit: every I/O matrix row has a passing domain, provider or widget test.

**Residual risks:**
- Totals keep the old period if a boundary passes while Home is open and nothing is written (Story 2.5's clock tick).
- The empty-ledger copy deliberately differs from the epic AC ("…or read your SMS") per Story 1.10's human decision; Epic 3 should swap it when it adds the SMS action.
- The TalkBack totals sentence joins amounts with a literal `', '` (existing pattern) and the header uses locale-insensitive `toUpperCase()`; revisit when a second locale ships.
