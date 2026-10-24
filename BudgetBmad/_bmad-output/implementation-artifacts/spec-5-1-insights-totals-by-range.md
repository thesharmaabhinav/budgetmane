---
title: 'Story 5.1: Insights totals by range'
type: 'feature'
created: '2026-10-24'
status: 'done'
baseline_revision: 'bfdfb17c9c971d0f6a54644202e70d0c46e2c038'
review_loop_iteration: 0
followup_review_recommended: true
context:
  - '{project-root}/_bmad-output/implementation-artifacts/epic-5-context.md'
warnings: ['oversized']
deferred:
  - summary: >-
      The four CLI cases in test/tool/release_tag_test.dart fail locally because the spawned `dart` is a separate WinGet Dart SDK that cannot load the Flutter-built build-hook kernel.
    evidence: |-
      `flutter test test/tool/release_tag_test.dart` fails with "Can't load Kernel binary: Invalid SDK hash" while building assets for package:objective_c (hook exit 253, "Running build hooks failed."). The dart.exe used is C:\Users\abhin\AppData\Local\Microsoft\WinGet\Packages\Google.DartSDK_...\dart-sdk\bin\dart.exe, not Flutter's bundled Dart. Story 5.1 touches no file under tool/ and no pubspec; every other test (1800) passes.
    location: >-
      test/tool/release_tag_test.dart
    severity: low
---

<intent-contract>

## Intent

**Problem:** The nav pill reserves an Insights slot (`TabOrder.insights = 30`) but no tab exists, so the user can only see this period's totals on Home and cannot look at a week or a year (FR32, UX-DR27, UX-DR33).

**Approach:** Register an Insights tab whose screen has a Week / Month / Year switch (default Month), a subtitle with the range's real local dates, and counted debit and credit totals per currency in `money-hero`, computed in `lib/state/insights/` with the existing `rangeFor` and `totalsFor` rules; with nothing counted in the range it shows the shared "no transactions" empty state.

## Boundaries & Constraints

**Always:**
- Ranges come only from `rangeFor(RangeKind.week | period | year, now, periodStartDay:, clock:)`; "now" is `clockTickProvider` so the range rolls at local midnight. Month = `RangeKind.period` (budget period from `periodStartDay`), not the calendar month.
- Totals come only from `totalsFor(ledger, range, leadingCurrency: defaultCurrency)` (uses `isCounted`; review/ignored excluded; per currency; leading currency first). Never sum across currencies or directions.
- Subtitle: first local date and last local date (`range.endUtcMs - 1`) formatted with `DateFormat.MMMd(localeName)`; when the two dates fall in different years, both use `DateFormat.yMMMd(localeName)`. Joined by a new `insightsRange` ("{start} – {end}") key.
- Debits section, then Credits section, each a label (`insightsSpent` / `insightsReceived`) over one line per currency in `AppTypography.moneyHero`: debits via `ledgerAmountDebit` in `colors.debit`, credits via `ledgerAmountCredit` in `colors.credit`. A direction with no amounts is omitted. Each section is one TalkBack node: `insightsTotalsSemantics(label, amounts)`.
- Empty state (no counted rows in range, including an empty ledger): `insightsEmpty` = "Nothing logged yet. Add one, or let your bank SMS land here.", an Add `SecondaryButton` (`ledgerAdd`, opens `showTransactionSheet`) and, only while `smsCaptureAvailableProvider` is `SmsCaptureOff`, a "Turn on SMS capture" `SecondaryButton` (`smsCaptureTurnOn`, calls `turnOnSmsCapture`).
- Switch: three `LedgerFilterChip`s (reused; mutually exclusive, selected = ember ring + bold) labeled `insightsWeek`, `insightsMonth`, `insightsYear`. Selection lives in a Riverpod notifier so it survives tab switches within a session.
- All new copy in `app_en.arb` with `insights*` keys and descriptions; run `flutter gen-l10n`. Layout holds at 200% text scale on a 360dp-wide phone; all tap targets ≥ 48dp and labeled.
- AD-1 layering: `ui/` imports only `domain/**/model/`, `state/`, Flutter, l10n (the architecture test enforces it).

**Never:** No category breakdown/chart (Story 5.2), no overall health (Story 5.3), no drill-down into All transactions. No charting or new package. No schema change, no persisted totals. No edits to `TotalsSlot`, Home, or the shell beyond the one `registerInsights(r)` call and `TabId.insights`.

## I/O & Edge-Case Matrix

| Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----------|--------------|---------------------------|----------------|
| Month default | now 2026-10-18 IST, periodStartDay 15 | Month selected; subtitle "Oct 15 – Nov 14" | — |
| Month crossing year | now 2026-12-20, periodStartDay 15 | "Dec 15, 2026 – Jan 14, 2027" | — |
| Week | now Sun 2026-10-18 | "Oct 12 – Oct 18" (Monday start); only rows in that week count | — |
| Year | now 2026-10-18 | "Jan 1 – Dec 31"; rows from 2025 excluded | — |
| Mixed currencies | counted INR + USD debits, INR credit | Spent: "−₹…", "−$…" lines; Received: "+₹…"; no cross-currency sum | — |
| Not counted | only review/ignored rows in range | Empty state | — |
| Capture state | capture available / off | Turn-on button hidden / shown | Capture loading or error: hidden |
| Load failure | ledger stream errors | `insightsLoadFailed` text instead of totals | not retried |

</intent-contract>

## Code Map

- `lib/ui/shell/registrations.dart` -- `TabOrder.insights` (30) already exists; add `TabId.insights = 'insights'` and `registerInsights(r)` after `registerInbox(r)`.
- `lib/ui/screens/budgets/register_budgets.dart` -- pattern for a tab registration file (`r.addTab(TabOrder.x, TabEntry(...))`). Icons: `PhosphorIconsRegular.chartBar` / `PhosphorIconsFill.chartBar`.
- `lib/state/ledger/ledger_provider.dart:54` -- `periodTotalsProvider`: the pattern to mirror (watch clock, settings `periodStartDay`/`defaultCurrency`, `transactionRepositoryProvider.watchAll()`, `retry: (_, _) => null`).
- `lib/domain/time/rules/ranges.dart` -- `rangeFor`; `lib/domain/ledger/rules/totals.dart` -- `totalsFor`; `lib/domain/ledger/model/period_totals.dart` -- `PeriodTotals` (`isEmpty`).
- `lib/state/clock_tick_provider.dart` -- `clockTickProvider` ("now" that ticks at midnight); tests use `test/support/still_clock_tick.dart`.
- `lib/state/budget/budget_detail_provider.dart:12` -- `LocalDates(first, last)`; `lib/state/budget/budget_views_provider.dart:224-234` -- `_localDate`/`_localDates` show how to turn a `TimeRange` into local dates via `localWallClock` (copy the logic, it is private).
- `lib/ui/screens/home/totals_slot.dart` -- Home's totals widget: reuse its sign/color/semantics idiom, `formatMoney` from `lib/ui/widgets/transaction_row.dart`.
- `lib/ui/screens/home/recent_slot.dart:206-230` -- empty-state idiom (message + `Wrap` of `SecondaryButton`s, capture-off check).
- `lib/ui/widgets/sms_capture_card.dart:120` -- `turnOnSmsCapture(context, ref)`.
- `lib/ui/screens/all_transactions/all_transactions_screen.dart:239` -- public `LedgerFilterChip` to reuse for the switch.
- `lib/ui/screens/budgets/budgets_screen.dart:55-70` -- tab root layout (`ListView`, `ShellInsets.scroll`, title in `AppTypography.title` with `Semantics(header: true)`).
- `test/ui/shell/app_shell_test.dart:406-410` -- asserts registered tab ids; must gain `TabId.insights` between inbox and you.
- `test/ui/screens/home_totals_test.dart` -- harness to copy (FixedClock in IST, `openTestDatabase`, `markOnboarded`, `restore` rows). `test/support/fake_sms_channels.dart` -- `fakeSmsChannelOverrides` for capture off/available.

## Tasks & Acceptance

**Execution:**
- `lib/state/insights/insights_provider.dart` -- add `insightsRangeProvider` (`NotifierProvider<InsightsRangeNotifier, RangeKind>`, default `RangeKind.period`, `select(kind)`), `InsightsTotals` (kind, `LocalDates dates`, `bool crossesYear`, `PeriodTotals totals`; value equality), and `insightsTotalsProvider` (`StreamProvider.autoDispose.family<InsightsTotals, RangeKind>`, no retry) computing range + totals + local dates from the ledger on every emission -- the derived, never-stored source for the screen.
- `lib/ui/screens/insights/insights_screen.dart` -- `InsightsScreen` (ConsumerWidget): title, switch, subtitle, totals sections or empty state or error; public test keys (`switchKey(kind)`, `subtitleKey`, `debitsKey`, `creditsKey`, `emptyKey`, `addKey`, `turnOnKey`, `errorKey`).
- `lib/ui/screens/insights/register_insights.dart` -- `registerInsights(r)` adding the tab at `TabOrder.insights`, label `insightsTab`.
- `lib/ui/shell/registrations.dart` -- `TabId.insights`, call `registerInsights(r)`.
- `lib/l10n/app_en.arb` + `flutter gen-l10n` -- `insightsTab`, `insightsTitle`, `insightsWeek`, `insightsMonth`, `insightsYear`, `insightsRange`, `insightsSpent`, `insightsReceived`, `insightsTotalsSemantics`, `insightsEmpty`, `insightsLoadFailed`.
- `test/state/insights/insights_provider_test.dart` -- I/O matrix rows at provider level: default kind, week/period/year ranges and dates, `crossesYear`, counted-only, per-currency, rows outside the range excluded.
- `test/ui/screens/insights_screen_test.dart` -- widget tests for every AC and matrix row via the real shell (tap the Insights tab), including capture off/available, money-hero style and colors, switching ranges, and a 200% text scale / tap-target guideline check.
- `test/ui/shell/app_shell_test.dart` -- add `TabId.insights` to the expected tab ids.

**Acceptance Criteria:**
- Given the app is onboarded, when the user taps the Insights tab in the nav pill (order Home · Budgets · Inbox · Insights · You), then the Insights screen shows Week / Month / Year chips with Month selected.
- Given Month is selected and periodStartDay is 15, when it renders on 2026-10-18, then the subtitle reads "Oct 15 – Nov 14", and on 2026-12-20 it reads "Dec 15, 2026 – Jan 14, 2027".
- Given Insights is open, when the user taps Week or Year, then that chip is selected and the subtitle and totals switch to the Monday-start week or the calendar year.
- Given counted INR and USD rows plus review and ignored rows in range, when totals render, then Spent and Received show one `money-hero` line per currency with "−" in `debit` and "+" in `credit`, and the review/ignored amounts are not included.
- Given no counted rows in the range, when Insights renders, then it shows the empty message with Add (opens the transaction sheet) and "Turn on SMS capture" only while capture is off.
- Given 200% text scale on a 360dp phone, when Insights renders with totals or the empty state, then nothing overflows and tap-target guidelines pass.

## Spec Change Log

## Review Triage Log

### 2026-10-24 — Review pass
- verdicts: 24 findings — high 0, medium 7, low 13, false 4, maybe-false 0
- findings:
  - `[low]` `[patch]` (edge) Subtitle and body vanish while `insightsTotalsProvider` loads; autoDispose family means every chip tap shows a blank frame — fixed by dropping `.autoDispose` so visited kinds keep their value.
  - `[false]` `[reject]` (edge) Load error sticks without a Retry — by design: "not retried" is the spec rule and the sibling `periodTotalsProvider` pattern (a local DB that failed once is not expected to recover).
  - `[low]` `[reject]` (edge) "Nothing logged yet" shows when other ranges have rows — the story AC prescribes this exact copy for "no counted transactions in the range"; changing it contradicts the intent.
  - `[low]` `[reject]` (edge) Year subtitle "Jan 1 – Dec 31" has no year — the AC adds years only when the range crosses a year and the spec fixes this output; Year is always the current year.
  - `[low]` `[reject]` (edge) Empty state duplicates RecentSlot's block instead of a shared widget — copy intentionally differs; about 20 lines, extraction adds surface for no user-visible gain.
  - `[low]` `[reject]` (intent) Subtitle is month-first ("Oct 15") vs the epic example "15 Oct" — follows the locale like every other date in the app; the epic string is an example; fixing would edit the spec.
  - `[false]` `[reject]` (intent) Motion / focus order / contrast DoD untouched — no animation is added; focus follows the single ListView order; colours are existing `debit`/`credit`/ink tokens already contrast-tested by theme tests.
  - `[medium]` `[patch]` (intent) Midnight rollover never exercised — same root as the verification-gap rollover finding; fixed by a real-tick provider test.
  - `[medium]` `[patch]` (intent) Real stream-error path not exercised — same root as the verification-gap error finding; fixed by the overflow test.
  - `[false]` `[reject]` (intent) Week only tested in IST / not on a Monday — the week rule is the unchanged `rangeFor`, covered by its own domain tests.
  - `[low]` `[reject]` (intent) Capture "loading" state untested — same `.value is SmsCaptureOff` check as the tested error case (value null); negligible.
  - `[low]` `[patch]` (blind) No loading placeholder; chip taps make the layout jump — same root as the first edge finding; fixed by the same change.
  - `[low]` `[reject]` (blind) Empty copy wrong when rows sit in review — AC mandates the copy; Home's review prompt and the Inbox badge already point to review rows.
  - `[medium]` `[patch]` (blind) Error test overrides the provider, real path untested — fixed by the overflow test (shared root with the verification-gap error finding).
  - `[medium]` `[patch]` (blind) Reactivity to tick, `periodStartDay` and `defaultCurrency` untested — fixed by the rollover and settings tests.
  - `[low]` `[reject]` (blind) `LocalDates` imported from the budget feature and `_localDate` copied — the spec chose this deliberately; a cross-feature refactor is out of proportion for 4 lines.
  - `[low]` `[reject]` (blind) `LedgerFilterChip` imported from the All transactions screen file — reuse is spec-mandated and it is already public; moving it is a refactor of Epic 1 code.
  - `[low]` `[reject]` (blind) Range recomputed on every ledger emission — negligible cost (a few date calculations per emission).
  - `[low]` `[reject]` (blind) Range chips have no group label for TalkBack — each chip is labeled, selected and in a mutually exclusive group; a group label needs new copy and rarely matters.
  - `[false]` `[reject]` (blind) 200% test covers only Month; cross-year subtitle could overflow — the subtitle is a wrapping `Text` in a ListView; it cannot overflow horizontally.
  - `[low]` `[reject]` (blind) Provider test `read()` helper stacks listeners — tests pass deterministically; style only.
  - `[medium]` `[patch]` (verification-gap) Midnight rollover of the Insights range is not tested — added a real `clockTickProvider` test moving Sunday → Monday.
  - `[medium]` `[patch]` (verification-gap) Leading currency and live `defaultCurrency`/`periodStartDay` changes not tested — added a USD-leads and live `periodStartDay` change provider test.
  - `[medium]` `[patch]` (verification-gap) Real provider's error path and `retry: null` not tested — ported the ledger provider's overflow-surfaces-not-retried test to `insightsTotalsProvider`.

## Design Notes

- Date order follows the locale like every other date in the app (`DateFormat.MMMd` → "Oct 15" in `en`); the epic's "15 Oct" is an example of real dates, not a format mandate. Year only appears when the two dates differ in year, so Year mode reads "Jan 1 – Dec 31".
- The empty state uses `insightsEmpty` rather than Home's shorter `ledgerRecentEmpty`, because Insights must say the full UX-DR33 sentence.
- `insightsTotalsProvider` is a family per `RangeKind` so 5.2 can reuse the same range and ledger read; keep its value small (no row lists).

## Verification

**Commands:**
- `flutter gen-l10n` -- expected: regenerates `lib/l10n/app_localizations*.dart` without errors
- `flutter analyze` -- expected: No issues found
- `flutter test` -- expected: all tests pass (known flaky wall-clock benchmarks may need a solo re-run)

## Auto Run Result

Status: done

**Summary:** Added the Insights tab (nav order Home · Budgets · Inbox · Insights · You). It has a Week / Month / Year switch (Month = budget period, the default, kept for the session), a subtitle with the range's local dates (years on both dates when they differ), and counted Spent / Received totals per currency in `money-hero` ("−" in `debit`, "+" in `credit`, default currency first). With nothing counted in the range it shows the UX-DR33 empty state with Add, plus "Turn on SMS capture" only while capture is off. A read failure shows `insightsLoadFailed`.

**Files changed:**
- `lib/state/insights/insights_provider.dart` (new): `insightsRangeProvider` (selected range) and `insightsTotalsProvider` (family per `RangeKind`, not auto-disposed, no retry; built from `rangeFor` + `totalsFor` and the midnight `clockTickProvider`).
- `lib/ui/screens/insights/insights_screen.dart` (new): the screen; reuses `LedgerFilterChip`, `formatMoney`, `turnOnSmsCapture`.
- `lib/ui/screens/insights/register_insights.dart` (new): registers the tab at `TabOrder.insights` with the chartBar icons.
- `lib/ui/shell/registrations.dart`: `TabId.insights` and the `registerInsights(r)` call.
- `lib/l10n/app_en.arb` and the regenerated `app_localizations*.dart`: 11 `insights*` keys.
- `test/state/insights/insights_provider_test.dart` (new, 11 tests): ranges, dates, year crossing, counted-only, per currency, live re-derive, midnight rollover, leading currency and live `periodStartDay`, overflow surfaced and not retried.
- `test/ui/screens/insights_screen_test.dart` (new, 13 tests): every AC through the real shell, capture off / available / error, Add, load error, 200% text scale on 360dp.
- `test/ui/shell/app_shell_test.dart`: expected tab ids include `insights`.

**Review findings:** 24 findings (high 0, medium 7, low 13, false 4).
- **Patched (4 entries):** blank frame on range switch (low: dropped `autoDispose`); midnight rollover test (medium); leading-currency and live-settings test (medium); real error path and no-retry test (medium).
- **Deferred:** 1 item, the environment-only `release_tag_test` failure (not caused by this story).
- **Rejected:** 15, each with its reason in the Review Triage Log. They cover: copy and date format the AC or spec prescribes; Year subtitle without a year; the by-design no-retry error; the shared empty-state extraction; the `LocalDates` and `LedgerFilterChip` coupling; per-emission range cost; the chip group label; the test-helper style; DoD items with nothing to act on; and inherited week-rule coverage.

**Follow-up review recommended: true.** Patched entries by verdict: high 0, medium 3, low 1. The rollover test triggers the tick with `ClockTickNotifier.refresh()`, not the scheduled midnight `Timer`. So the live Insights screen re-deriving at a real local midnight (the timer path plus the rebuilt stream keeping its previous value) has not been verified end to end.

**Verification:**
- `flutter gen-l10n`: clean.
- `flutter analyze`: no issues.
- `flutter test`: 1800 passed, 4 failed. All 4 are the `test/tool/release_tag_test.dart` CLI cases; see the deferred item: an "Invalid SDK hash" from a separate WinGet Dart SDK, unrelated to this diff.
- The matrix audit is complete: every I/O row has a passing test.

**Residual risks:**
- The subtitle is month-first ("Oct 15 – Nov 14") because it follows the locale, not the epic's "15 Oct" example.
- The first tap on a range not yet visited still loads for a frame.
- The release-tag CLI tests need a matching Dart SDK on PATH to run locally.
