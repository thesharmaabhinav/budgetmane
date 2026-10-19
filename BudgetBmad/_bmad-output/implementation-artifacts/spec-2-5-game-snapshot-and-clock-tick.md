---
title: 'Story 2.5: Game snapshot and clock tick'
type: 'feature'
created: '2026-10-19'
status: 'done'
baseline_commit: '99448fea4d6317a45bdf73b69977507eceb1f670'
review_loop_iteration: 0
followup_review_recommended: true
context:
  - '{project-root}/_bmad-output/implementation-artifacts/epic-2-context.md'
warnings: ['oversized']
deferred:
  - summary: >-
      The Kotlin time-change EventChannel and BroadcastReceiver have never run. No device or instrumentation test checks that a time or zone change reaches Dart, and the local debug APK build failed for an environment reason (NDK 28.2.13676358 is not installed).
    evidence: |-
      clock_tick_test mocks the channel on the Dart side only. The spec's `flutter build apk --debug --flavor fdroid` check could not run on this machine.
      CI's release-build job compiles the Kotlin, but nothing exercises it at runtime.
      To settle it: once the APK builds, run it on a device and change the time zone in Settings, then confirm the snapshot's now refreshes without a resume.
      The impact is limited: if the channel is broken, the tick still fires at midnight and on resume.
    location: >-
      android/app/src/main/kotlin/com/budgetmane/app/MainActivity.kt; lib/state/time_change_provider.dart
    severity: medium
  - summary: >-
      The 50ms benchmark is a wall-clock test that runs in the normal flutter test suite, so it could fail on a slow or busy CI runner.
    evidence: |-
      The median is about 22ms on the dev host. The GitHub-hosted runner's timing is unknown.
      To settle it: look at the benchmark's timing in the PR's CI run. If it comes close to 50ms, tag it (for example `@Tags(['benchmark'])`) and run it in a separate step, or measure on the reference device.
    location: >-
      test/state/budget_views_benchmark_test.dart
    severity: medium (unverified)
---

<intent-contract>

## Intent

**Problem:** Stories 2.1–2.4 give pure budget and game rules, but nothing feeds them live data. Screens (2.6+) and Epic 4 need one source that holds everything those rules read, re-emits on every ledger or settings change and when the local date rolls over, and derives every budget view fast enough (NFR13, under 50 ms).

**Approach:**
- Add a `GameSnapshot` model and a single `gameSnapshotProvider`. It combines the drift watch streams of transactions, budgets, limits and resets with `settingsProvider` and a "now" tick.
- The tick fires at the next local midnight, because every calendar boundary and grace end is a local midnight. It also fires on app resume and on Android time and timezone broadcasts.
- On top of the snapshot, add derived `BudgetView`s and overall health, computed with one memo per snapshot.

## Boundaries & Constraints

**Always:**
- **GameSnapshot fields:** `transactions` (counted rows only, as full `Transaction` models), `budgets` (active and ended), `limits` (in `(effectiveFrom, rowid)` order), `resets`, `periods`, `settings`, `nowUtcMs` and `clock`.
  - `periods` is `Map<String, TimeRange>`: the current period of each budget that has one at `now`.
  - `clock` is used only for the local time zone.
  - The snapshot is immutable: unmodifiable lists and map.
- **Single builder:** only `lib/state/game_snapshot_provider.dart` calls the `GameSnapshot` constructor. A test scans `lib/` to enforce this.
- **Re-emit triggers:** the snapshot re-emits when any of these happens:
  - a transactions, budgets, budget_limits or budget_resets change, through the drift watch streams;
  - a `settingsProvider` change. Settings writes all go through that notifier.
  - a tick.
- **The tick:** a provider holds the current `now` and schedules a single `Timer` for the next local midnight, computed with `localMidnightUtcMs`. When the timer fires, it updates `now` and schedules the next one.
  - It also refreshes on `AppLifecycleState.resumed`, through an `AppLifecycleListener`, and on each event from the Android time-change stream.
  - It rebuilds, and so reschedules, when `periodStartDay` changes.
  - It cancels its timer and listeners on dispose.
- **Android time changes:** an `EventChannel('budgetmane/time_changes')` in `MainActivity` registers a `BroadcastReceiver` for `ACTION_TIME_CHANGED`, `ACTION_TIMEZONE_CHANGED` and `ACTION_DATE_CHANGED` while it has a listener. It needs no permission.
  - The Dart side reads it through an overridable provider.
  - On platforms without the channel, a `MissingPluginException` is swallowed, so tests and the host stay quiet.
- **Derived views:** `budgetViewsProvider` yields one `BudgetView` per budget in the snapshot. It uses one `MaxHpMemo` per snapshot, and the ledger is grouped by `categoryId` once per snapshot.
  - **Active budget with a current period:** `period`, `limit`, `maxHp`, `netSpend`, `hp`, `hpRatio` and `carried` are filled from the 2.2–2.3 rules, plus `periodStreak` from 2.4.
  - **Otherwise:** the period fields are null, and `periodStreak` is still computed.
  - `overallHealthProvider` yields `overallHealth` for the snapshot.
- **Derived, never stored:** no derived value is written to the database or `shared_preferences` (AD-2). Every provider reads "now" from the tick, never from `DateTime.now()`.
- **Performance:** a benchmark test with 10,000 transactions, 10 budgets (5 with carry on), 3 years of history and periodStartDay 1 builds the snapshot's derived views. It takes the median of 5 runs after one warm-up run, and the median must be under 50 ms on the test host.
  - Allowed optimizations: grouping by category, pre-filtering, and memoization inside `state/budget/`.
  - A rule may also gain an internal fast path, as long as its public results don't change.

**Never:**
- No UI (Budgets tab, Home card or animation are 2.6+), no Epic 4 terms, XP or award evaluator, and no schema change.
- No second snapshot type or builder, and no polling timers. The only scheduled work is the single midnight timer.
- Don't change the semantics of the 2.1–2.4 rules.

## I/O & Edge-Case Matrix

| Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----------|--------------|---------------------------|----------------|
| Fields populated | DB with an sms-origin auto row, a manual row, a review row, an active and an ended budget, two limits, one reset, non-default settings | the snapshot holds both counted rows with createdAt, origin, status, occurredAt, amount, converted and categoryId; leaves out the review row; and holds both budgets, the limits, the reset, the active budget's period, the settings and now | none |
| Ledger change | add a debit in the budget's category | a new snapshot is emitted and the `BudgetView`'s hp drops by the amount | none |
| Budget-table change | `updateLimit`, `reset`, `setCarryPenalty`, `end` | each one re-emits, and the view reflects it | none |
| Settings change | periodStartDay 1 → 15 | re-emits with new periods, and the tick reschedules | none |
| Midnight tick | the clock moves from Mar 31 23:59 to Apr 1 00:00 IST and the timer fires | the view's period becomes April | none |
| Resume after a boundary | the app is paused on Mar 31, the clock moves to Apr 2, then the app resumes | the snapshot `now` is Apr 2 and the period is April | none |
| Time-change event | the stream emits after the clock jumps | re-emits with the new `now` | none |
| Clock set back | a row with createdAt after `now` and occurredAt in the period | still counts toward netSpend and hp | none |
| Overall health | two active budgets and one ended budget | the mean ratio of the active two | none |
| No budgets | an empty budgets table | an empty views list; overall health null | none |
| Benchmark | 10k transactions, 10 budgets, 3 years | median under 50 ms | the test fails if over |
| Single builder | any `GameSnapshot(` call under `lib/` outside the provider file | the scan test fails | none |

</intent-contract>

## Code Map

- **Rules to call:** `lib/domain/budget/rules/`:
  - `budget_period.dart` (`budgetPeriodAt`)
  - `period_limit.dart`
  - `net_spend.dart`
  - `hp.dart`
  - `hp_ratio.dart`
  - `max_hp.dart` (`maxHp`, `carriedPenalty`, `MaxHpMemo`)
  - `overall_health.dart`

  Also `lib/domain/game/rules/terms.dart` (`periodStreak`). Every rule takes `limits`, `resets`, `ledger`, `periodStartDay`, `clock` and `nowUtcMs` as explicit arguments, so map the snapshot fields onto them.
- **Repositories:** `lib/data/repositories/budget_repository.dart`, whose `BudgetRepository(db, uuid, clock)` has `watchBudgets`, `watchLimits` and `watchResets`. No provider exists for it yet; add `budgetRepositoryProvider` under `lib/state/budget/`.
- `lib/data/repositories/transaction_repository.dart` -- `watchAll()`, plus `transactionRepositoryProvider` in `lib/state/transactions/transactions_provider.dart`.
- `lib/domain/ledger/rules/counted.dart` -- `isCounted`, the filter for snapshot transactions.
- `lib/state/settings/settings_provider.dart` -- the `settingsProvider` notifier (`AppSettings`). `lib/state/clock_provider.dart` has `clockProvider` and `SystemClock`.
- `lib/state/ledger/ledger_provider.dart` -- pattern for combining a drift stream with settings and the clock (`periodTotalsProvider`, `retry: (_, _) => null`).
- `lib/domain/time/rules/local_time.dart` -- `localWallClock` and `localMidnightUtcMs`, for scheduling the next local midnight.
- `android/app/src/main/kotlin/com/budgetmane/app/MainActivity.kt` -- currently an empty `FlutterActivity`. Add the EventChannel in `configureFlutterEngine`.
- `test/support/test_database.dart` and `fixed_clock.dart` -- the in-memory DB and clocks. Tests need a mutable clock (see `_MutableClock` in `test/data/repositories/budget_repository_test.dart`).
- `test/architecture_test.dart` -- the import rules. `ui/` may import only `domain/**/model`, so `BudgetView` must live in `domain/budget/model/`.

## Tasks & Acceptance

**Execution:**
- `lib/domain/game/model/game_snapshot.dart` -- the immutable `GameSnapshot` with the fields above.
- `lib/domain/budget/model/budget_view.dart` -- `BudgetView{budget, period?, limit?, maxHp?, netSpend?, hp?, hpRatio?, carried?, periodStreak}`.
- `lib/state/budget/budget_repository_provider.dart` -- `budgetRepositoryProvider` (it uses `clockProvider` and `Uuid`).
- `lib/state/clock_tick_provider.dart` -- the "now" tick notifier described in the Always section. The midnight computation should be a small pure helper so it can be tested directly.
- `lib/state/time_change_provider.dart` -- a `Stream<void>` from the EventChannel. It is overridable, and it swallows `MissingPluginException`.
- `lib/state/game_snapshot_provider.dart` -- `gameSnapshotProvider`, exposing `AsyncValue<GameSnapshot>`, with no retry. It is the only builder.
- `lib/state/budget/budget_views_provider.dart` -- `budgetViewsProvider` and `overallHealthProvider`, plus any private fast-path helpers.
- `android/app/src/main/kotlin/com/budgetmane/app/MainActivity.kt` -- the EventChannel with the BroadcastReceiver. It registers in `onListen` and unregisters in `onCancel`.
- `test/state/game_snapshot_provider_test.dart` -- the field-population, re-emit, settings, clock-set-back and no-budget rows.
- `test/state/clock_tick_test.dart` -- the next-midnight helper (IST and a DST zone), a timer firing (with `fake_async` or `tester.binding` time), resume, the time-change stream, and rescheduling on a periodStartDay change.
- `test/state/budget_views_benchmark_test.dart` -- the benchmark.
- `test/state/snapshot_single_builder_test.dart` -- the scan of `lib/`.

**Acceptance Criteria:**
- Given `flutter analyze` and `flutter test`, when they run, then there are zero issues and every test passes, including the architecture test and the benchmark.
- Given the release manifest, when it is inspected, then no new permission was added for the time-change receiver.

## Spec Change Log

## Review Triage Log

### 2026-10-19 — Review pass
- verdicts: 35 findings — high 0, medium 5, low 23, false 6, maybe-false 1
- findings:
  - `[medium]` `[patch]` blind: the Android receiver leaks when the activity or engine is destroyed (onCancel is never sent) — Patched: `cleanUpFlutterEngine` now calls the handler's `onCancel` and clears the stream handler.
  - `[low]` `[patch]` blind: a PlatformException from invokeMethod('cancel') is unhandled — Patched together with the edge finding: it is now caught.
  - `[low]` `[reject]` blind: the loop in nextLocalMidnightUtcMs has no upper bound — Each iteration moves `localMidnightUtcMs` one local date later, so it returns on the first or second iteration for any real zone.
  - `[low]` `[patch]` blind: _NetSpends duplicates netSpend with no equivalence test — Patched together with the verification-gap finding: carry cases with a credit, another category, a converted row and a boundary row, each checked against netSpend.
  - `[low]` `[patch]` blind: the deferred-overflow path is untested — Patched together with the verification-gap finding.
  - `[low]` `[patch]` blind: the benchmark's "carry non-zero" comment is unchecked, and the benchmark may be flaky — Patched the carry assertion. Flakiness is deferred, with the verification-gap "other" finding.
  - `[low]` `[patch]` blind: the snapshot's error and loading paths are untested — Patched together with the verification-gap finding (an error test).
  - `[low]` `[reject]` blind: every settings change re-derives every view — This costs about 22 ms and happens only on an explicit settings change, which is rare.
  - `[low]` `[reject]` blind: deriveOverallHealth recomputes over the full ledger — It uses the same rules and the shared memo, so the results can't disagree. The benchmark includes this cost and still passes.
  - `[low]` `[reject]` blind: GameSnapshot.clock exposes nowUtcMs — The doc says to use the clock for the zone only. Epic 4's reviews can enforce this, and hiding it would mean a new type with no current misuse.
  - `[low]` `[reject]` blind: duplicate test helpers (MutableClock and istMs) — This is test-only, with no harm.
  - `[low]` `[reject]` blind: tick dispose and resume-reschedule untested; no on-device check of the Kotlin side — The leftover-timer check covers dispose. The device check is deferred (see the verification-gap finding).
  - `[low]` `[patch]` blind: GameSnapshot and BudgetView docs are incomplete — Patched: "no code under lib/", maxHp already has carried debt taken off, and netSpend is floored at 0.
  - `[medium]` `[patch]` edge: the budgets stream can emit before the limits stream after create, so a missing limit throws StateError and the views flash an error — Patched: a budget with no limit version gets a view with no period, and overall health skips it. A test was added.
  - `[low]` `[patch]` edge: a PlatformException on cancel is uncaught — Patched (catch added).
  - `[medium]` `[patch]` edge: the receiver leaks on engine destroy — Same patch as the first blind finding.
  - `[low]` `[reject]` edge: a single-subscription override stream is listened to again on rebuild — Only a test override can do this; the platform stream is broadcast.
  - `[low]` `[reject]` edge: an end-of-stream message closes the controller for good — MainActivity never sends endOfStream.
  - `[low]` `[reject]` edge: AppLifecycleListener throws before the binding is initialized — main() calls ensureInitialized before bootstrap, and the tests run under the binding.
  - `[low]` `[reject]` edge: a stream reload mixes stale and fresh tables — The repositories rebuild only when the database or clock provider changes, which never happens at runtime.
  - `[low]` `[patch]` verification-gap: _NetSpends is only checked on debit rows from one category — Patched: added a credit, another category, a converted row and an Apr 1 00:00 row.
  - `[low]` `[patch]` verification-gap: no test reaches the deferred overflow rethrow — Patched: an overflowing March makes maxHp(April) throw MoneyOverflowError.
  - `[low]` `[patch]` verification-gap: the snapshot and view providers' loading and error states are untested — Patched: an erroring repository stream gives AsyncError, and it stays errored.
  - `[medium]` `[defer]` verification-gap: nothing checks the Kotlin side of the time-change channel — Deferred: it needs a device run, and the midnight and resume ticks are the fallback.
  - `[maybe-false]` `[defer]` verification-gap (other): the benchmark is a wall-clock test inside the suite — Deferred as medium (unverified). The PR's CI timing will settle it.
  - `[false]` `[reject]` intent: the bars re-render is not tested at the UI — The bars don't exist until Story 2.6. The period change is asserted on BudgetView, which the bars will read.
  - `[low]` `[reject]` intent: the benchmark runs on the host, not the reference device, and excludes the provider's budgetPeriodAt — No device is available. budgetPeriodAt is O(resets) per budget, which is negligible.
  - `[false]` `[reject]` intent: "logged on its own createdAt date" is not implemented — "Day logged" is an Epic 4 term (Story 4.1). The HP half is implemented and tested.
  - `[low]` `[reject]` intent: no test checks that nothing derived is written — Nothing in the state layer has a write path for derived values, and the architecture keeps writes in the repositories.
  - `[low]` `[reject]` intent: settings are injected with adopt instead of loaded from storage — `settingsProvider` is the snapshot's input, and SettingsRepository's own tests cover loading.
  - `[false]` `[reject]` intent: settings don't come from drift streams — All settings writes go through settingsProvider, so watching it catches every settings change.
  - `[false]` `[reject]` intent: there is a midnight tick only, not a separate boundary tick — Every calendar boundary and grace end is a local midnight (Design Notes), and resets re-emit through writes.
  - `[medium]` `[defer]` intent: the Kotlin receiver is not exercised by any test — Same deferred entry as the verification-gap finding.
  - `[false]` `[reject]` intent: the domain rule max_hp.dart was changed outside the shared files — The spec allows "a rule may also gain an internal fast path, as long as its public results don't change". The new tests check that equivalence.
  - `[false]` `[reject]` intent: extras (overallHealthProvider, BudgetView, timeChangeProvider and others) — Each one is listed in the spec's tasks.

## Design Notes

**Why a midnight tick is enough.** Calendar boundaries are local 00:00 on `periodStartDay`, clamped. Grace ends are local 00:00. So one timer to the next local midnight re-renders every boundary, grace transition and date change. Resets and ends happen through writes, which already re-emit.

**Counted rows only.** The epic asks for "counted transactions". Every rule uses `isCounted` anyway, so filtering once keeps the snapshot smaller. Status is still carried, for Epic 4.

**Deferred performance items close here.** This story's benchmark settles the deferred cost concerns from Stories 2.3 and 2.4. If the plain rules exceed 50 ms, optimize inside `state/budget/` first, for example by passing each budget only its own category's rows.

## Verification

**Commands:**
- `flutter analyze` -- expected: No issues found
- `flutter test` -- expected: all tests pass, including the benchmark. Put Flutter's `bin` first on PATH.
- `flutter build apk --debug --flavor fdroid` -- expected: builds, which compiles the Kotlin EventChannel.

## Auto Run Result

Status: done

**Summary:**
- `GameSnapshot` (`domain/game/model`) is built only by `gameSnapshotProvider`. It holds the counted transactions, the active and ended budgets, the limits, the resets, the current periods, the settings, now and the clock.
- It re-emits on drift watch streams (transactions, budgets, limits, resets), on settingsProvider changes, and on `clockTickProvider`. The tick fires on a single timer at the next local midnight, on app resume, and on Android time or zone broadcasts (a Kotlin EventChannel). It reschedules when periodStartDay changes.
- `budgetViewsProvider` and `overallHealthProvider` derive a `BudgetView` per budget (period, limit, max HP, net spend, HP, ratio, carried and streak) using one memo per snapshot and the ledger grouped by category.
- `maxHp` gained a one-pass net-spend fast path with identical results. The benchmark median is about 22 ms against the 50 ms limit.

**Files changed:**
- `lib/domain/game/model/game_snapshot.dart` -- the snapshot model.
- `lib/domain/budget/model/budget_view.dart` -- the derived per-budget view.
- `lib/domain/budget/rules/max_hp.dart` -- an internal one-pass net-spend fast path.
- `lib/state/budget/budget_repository_provider.dart` -- `budgetRepositoryProvider`.
- `lib/state/clock_tick_provider.dart` -- the "now" tick and the next-midnight helper.
- `lib/state/time_change_provider.dart` -- the Android time-change stream.
- `lib/state/game_snapshot_provider.dart` -- the single snapshot builder.
- `lib/state/budget/budget_views_provider.dart` -- the derived views and overall health.
- `android/app/src/main/kotlin/com/budgetmane/app/MainActivity.kt` -- the EventChannel and broadcast receiver, cleaned up when the engine is destroyed.
- Tests:
  - `test/state/` -- the snapshot provider, the tick, the benchmark and the single-builder scan.
  - `test/domain/budget/max_hp_test.dart` -- fast-path equivalence and overflow.
  - `test/support/` -- the `MutableClock` and lifecycle helpers.

**Review findings:**
- 35 findings in total: 0 high, 5 medium, 23 low, 6 false and 1 maybe-false.
- 13 rows were patched, in 9 entries:
  - **Medium (2 entries):** the receiver leak when the engine is destroyed, and the error flash while a new budget's limit hasn't arrived.
  - **Low (7 entries):**
    - the cancel PlatformException is now caught;
    - tests for fast-path equivalence, the overflow rethrow, the provider error state and the carry fixture in the benchmark;
    - doc fixes.
- 2 entries deferred:
  - an on-device check of the Kotlin time-change channel (medium);
  - benchmark flakiness on CI (medium, unverified).
- 6 false and 13 low findings were rejected. The reasons are in the Review Triage Log.

**Follow-up review recommendation:** true. Two medium entries were patched on the first pass. The risk that remains unverified: the Kotlin `cleanUpFlutterEngine` fix and the EventChannel have never been compiled or run, because the local APK build is blocked by the missing NDK 28.2.13676358. The PR's CI release build is the first compile.

**Verification:**
- `flutter analyze`: no issues.
- `flutter test`: all 701 tests passed, with Flutter's `bin` first on PATH.
- `flutter build apk --debug --flavor fdroid` failed here for an environment reason: NDK 28.2.13676358 is missing and only NDK 30 is installed. The Kotlin code is not compiled locally.

**Residual risks:**
- The Kotlin code is uncompiled locally (CI will compile it), and the channel's runtime behaviour is unverified (deferred).
- The benchmark could be flaky on CI (deferred).
- An untracked `.claude/settings.json` (tool permissions approved during the implementation run) was left alone and is not committed.
