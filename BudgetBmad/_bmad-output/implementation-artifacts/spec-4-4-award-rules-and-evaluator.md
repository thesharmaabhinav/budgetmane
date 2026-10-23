---
title: 'Story 4.4: Award rules and evaluator'
type: 'feature'
created: '2026-10-23'
status: 'done'
baseline_revision: 'bcd1264025f68f95b97a41fdd23dda094adc8094'
review_loop_iteration: 0
followup_review_recommended: false
context:
  - '{project-root}/_bmad-output/implementation-artifacts/epic-4-context.md'
warnings: ['oversized']
deferred: []
---

<intent-contract>

## Intent

**Problem:** The 18 catalog awards have ids and thresholds (Story 4.2) but no conditions, and nothing ever writes `award_unlocks`. FR29–FR30 need awards that unlock by themselves and stay unlocked, so Stories 4.5–4.6 can celebrate and show them.

**Approach:**
- Add a pure `eligibleAwards(snapshot, totalXp)` in `lib/domain/game/rules/awards.dart`, built only on `terms.dart` terms plus one new ratio term.
- Add an `AwardRepository`, the only writer of `award_unlocks`.
- Add an `AwardEvaluator` notifier in `lib/state/award_evaluator.dart`. It is the single award listener on `gameSnapshotProvider` and inserts unlocks for newly satisfied ids. It has a nesting pause/resume API, and `bootstrap` keeps it listened.

## Boundaries & Constraints

**Always:**

- **New term, `survivalHpRatio`** (in `lib/domain/game/rules/terms.dart`, next to `survivalHp`):
  - It is `hpRatio(survivalHp, survivalMax)` for a period: the AD-7 `hpRatio` over the same grace-cut ledger and survival max that `survivalHp` uses.
  - It has the same precondition and `StateError` as `survivalHp`.
  - It is negative iff `survivalHp < 0`. Share the cut-and-max computation with `survivalHp` rather than copying it.
  - No existing term changes behaviour.
- **`Set<String> eligibleAwards(GameSnapshot snapshot, int totalXp)`** (`lib/domain/game/rules/awards.dart`):
  - It returns satisfied ids in `GameCatalog.awardIds` order (a `LinkedHashSet` or similar), judged at `snapshot.nowUtcMs`.
  - Every threshold comes from `GameCatalog`.
  - Conditions:
    - `first-log`: some transaction `isCounted`.
    - `first-budget`: `budgets` is non-empty, whether active or ended.
    - `first-sms`: some transaction is `isCounted` and `isImported`.
    - `log-streak-N`: `logStreak(snapshot) ≥ N`.
    - `level-N`: `level(totalXp) ≥ N`. A negative `totalXp` throws `ArgumentError`, as `level` does.
    - `period-streak-N`: `periodStreak` is at least N for some budget.
    - For the next three, walk each budget's periods newest to oldest, from `budgetPeriodAt(now, or endedAt − 1)` back through `budgetPeriodAt(start − 1)`, and look only at periods that are `isFinal`:
      - `survivor`: some period `isSurvived`.
      - `untouched`: some survived period has `survivalHpRatio ≥ GameCatalog.untouchedMinHpRatio`.
      - `comeback`: some survived period p has a previous period q (`budgetPeriodAt(p.start − 1)`, non-null) with `survivalHpRatio(q) < 0`.
    - `full-house`: walk windows as `totalXp` does, from the window of the earliest `startedAt` up to the window containing now. Some window must be `isFinal` and have at least `fullHouseMinEligible` `isEligible` budgets. Every one of those budgets must have its period at `window.start` be `isSurvived`.
  - It throws `StateError` when a needed limit version is missing, like the terms it calls.
- **Money ban:** `awards.dart` never reads `Money` or amounts. It must not contain `Money`, `amountMinor`, `netSpend`, `maxHp(` or `hp(`, the same ban that `xp.dart` has. Per-budget input filtering (as in `xp.dart`'s `_BudgetInputs`) is allowed.
- **Model:** `lib/domain/game/model/award_unlock.dart` has a `final class AwardUnlock` with `awardId` (String), `unlockedAt` (int, UTC ms) and `seenAt` (int?). It has value `==`, `hashCode` and `toString`.
- **`AwardRepository`** (`lib/data/repositories/award_repository.dart`), built from `AppDatabase`:
  - `Future<List<AwardUnlock>> all()`.
  - `Future<void> unlock(Iterable<String> ids, int unlockedAt)` inserts one row per id with `seenAt` null, using `InsertMode.insertOrIgnore` in one transaction.
  - An already-unlocked id is a no-op that keeps its original `unlockedAt`.
  - An id not in `GameCatalog.awardIds` throws `ArgumentError`, and nothing is written.
  - Storage exceptions become `DataError` through `_guard`, as in `SettingsRepository`.
  - There is no delete, update or `seenAt` method in this story.
- **Provider:** `lib/state/game/award_repository_provider.dart` defines `awardRepositoryProvider`, built over `databaseProvider`.
- **`AwardEvaluator`** (`lib/state/award_evaluator.dart`): `awardEvaluatorProvider = NotifierProvider<AwardEvaluator, void>`.
  - **Listening:** `build()` calls `ref.listen(gameSnapshotProvider, …, fireImmediately: true)`. An emission that is `AsyncData`, while not paused, schedules an evaluation. Loading and error states are ignored.
  - **An evaluation:**
    1. Read the unlocked ids. Stop if all catalog ids are already unlocked.
    2. Compute `eligibleAwards(s, totalXp(s, s.nowUtcMs))` on the latest snapshot.
    3. Call `unlock(fresh ids, ref.read(clockProvider).nowUtcMs())` only when some id is fresh. `unlockedAt` is the real clock, not `s.nowUtcMs`.
  - **Errors:** a `StateError` from the rules or a `DataError` from the repository is caught. It is logged with `debugPrint` under `kDebugMode`, and the next emission retries.
  - **Disposal:** after every `await`, stop if `!ref.mounted`.
  - **One at a time:** evaluations never overlap. Emissions during a running evaluation collapse into one rerun on the latest snapshot.
  - **Pause and resume:**
    - `Future<void> pause()` increments a counter and returns a future that completes when any in-flight evaluation has finished. It returns a completed future when none is running.
    - `void resume()` is ignored at 0. Otherwise it decrements the counter, and when the counter reaches 0 it schedules exactly one evaluation.
    - While paused, emissions and pending reruns do nothing.
- **Startup:** `bootstrap` in `lib/main.dart` keeps the evaluator listened for the app's lifetime (`container.listen(awardEvaluatorProvider, (_, _) {})`), after settings load. Update its doc comment.
- **Single caller:** in `lib/`, only `award_evaluator.dart` and `main.dart` reference `awardEvaluatorProvider`, and only `award_repository.dart` references the `awardUnlocks` table outside `lib/data/db/`. A test enforces both.

**Never:**

- Don't revoke, delete or update unlocks, and don't write `seenAt` (Story 4.5 owns `seenAt`).
- Don't change the schema: the `award_unlocks` table already exists with `awardId` as its primary key.
- Don't add UI, l10n, celebrations or haptics, and don't change `totalXp`'s or any existing term's behaviour.
- Don't persist XP, level or streaks (AD-2).
- Don't call the evaluator from any notifier, command or repository.

## I/O & Edge-Case Matrix

All rows use IST, `periodStartDay` 1, a limit of 3000 and budgets started Mar 1 unless noted.

| Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----------|--------------|---------------------------|----------------|
| Fresh | no rows, no budgets, XP 0 | `{}` | none |
| First log / budget / SMS | one manual counted row; one ended budget; one `paste` row; a `review` `sms` row only | `first-log`; `first-budget`; `first-sms`; nothing from the review row | none |
| Log streak | streak 6, then 7 | not `log-streak-7`, then `log-streak-7` | none |
| Level | XP 999, then 1000 | not `level-5`, then `level-5` | none |
| Survivor in grace | April spend 2000, now May 3 23:59 | no `survivor` (pending) | none |
| Debit in grace | a debit of 2000 created May 2, occurred Apr 30; now May 4 | no `survivor`, ever | none |
| Survivor final | April spend 2000, now May 4 00:00 | `survivor`; no `untouched` (ratio 1/3) | none |
| Untouched | April spend 1500 (ratio 0.5) | `survivor` and `untouched`; with spend 1501, `survivor` only | none |
| Partial first period | started Apr 10, spend 0 | no `survivor` (not on boundary) | none |
| Comeback | March ends HP −500, April survives (carry off) | `comeback`; with April not survived, none | none |
| Period streak | Feb, Mar and Apr survived, now May 4 | `period-streak-3`; with now May 3 23:59 (April pending), none | none |
| Full house | 3 eligible, all survived April | `full-house`; with 2 eligible, or 3 eligible and 1 failed, none | none |
| Sticky | `level-5` unlocked, then XP drops to 900 | the row stays; no delete | none |
| Re-emit | same satisfied ids emitted twice | one row per id; `unlockedAt` unchanged | none |
| Missing limit | rules throw `StateError` | no write, no crash; the next emission retries | logged |
| Paused | `pause` ×2, emit, `resume` ×1 | no evaluation | none |
| Resume | then `resume` ×1, and a stray `resume` | exactly one evaluation, then the stray is ignored | none |

</intent-contract>

## Code Map

- `lib/domain/game/rules/terms.dart` -- `survivalHp` (about line 130), the private `_survivalMax`, `isSurvived`, `isFinal`, `periodStreak`, `window`, `isEligible`, `logStreak` and `isImported`. Add `survivalHpRatio` here by reusing the survival cut and max. `hpRatio` is in `lib/domain/budget/rules/hp_ratio.dart`.
- `lib/domain/game/rules/xp.dart` -- `totalXp(snapshot, nowUtcMs)`. Its window walk (lines 60–95) and `_closeXp` are the pattern for `full-house`; `_BudgetInputs` is the per-budget filter pattern. Don't modify it.
- `lib/domain/game/rules/period_status.dart` -- the `pastPeriods` walk (`at(endedAt − 1)` or the current period, then `before(p)`): the pattern for the per-budget period walk.
- `lib/domain/game/rules/level.dart` -- `level(totalXp)`.
- `lib/domain/game/model/catalog.dart` -- `awardIds`, `logStreakAwards`, `periodStreakAwards`, `levelAwards`, `untouchedMinHpRatio` and `fullHouseMinEligible`.
- `lib/domain/game/model/game_snapshot.dart` -- `transactions` (counted only), `budgets`, `limits`, `resets`, `settings.periodStartDay`, `nowUtcMs` and `clock`.
- `lib/domain/budget/rules/budget_period.dart` -- `budgetPeriodAt`.
- `lib/data/db/tables/award_unlocks.dart` -- `AwardUnlocks` (`AwardUnlockRow`, `AwardUnlocksCompanion`), with primary key `awardId`. It already exists in schema v2.
- `lib/data/repositories/settings_repository.dart` -- the repository shape: `_guard`, `DataError`, and a batch inside `_db.transaction`.
- `lib/state/budget/budget_repository_provider.dart` and `lib/state/sms/sender_repository_provider.dart` -- the repository provider pattern.
- `lib/state/sms/sms_sender_mirror_provider.dart` -- the `Notifier<void>` that is kept listened from `bootstrap`, with `kDebugMode` logging.
- `lib/state/clock_tick_provider.dart:63` and `lib/state/settings/settings_provider.dart:36` -- `ref.mounted` guards after `await`.
- `lib/state/game_snapshot_provider.dart` -- `gameSnapshotProvider` (`Provider<AsyncValue<GameSnapshot>>`).
- `lib/main.dart:63-83` -- `bootstrap`'s `container..listen(...)` block.
- `lib/state/backup/restoring_provider.dart` -- for context only: Epic 6 will pause the evaluator around a restore. Don't wire it here.
- **Tests:**
  - `test/domain/game/xp_test.dart:22-90` -- `budget`, `limit`, `tx` and `snap` helpers (IST `FixedClock`), and the money-ban test at line 809.
  - `test/domain/game/terms_test.dart` -- term-test style.
  - `test/state/game_snapshot_provider_test.dart` -- a `ProviderContainer` with an in-memory DB and `MutableClock`.
  - `test/support/test_database.dart`, `fixed_clock.dart` and `still_clock_tick.dart`.
  - `test/architecture_test.dart` -- the `scanLib` style for source-scan tests.
  - `test/main_test.dart` -- the bootstrap tests, which must still pass.

## Tasks & Acceptance

**Execution:**

- `lib/domain/game/rules/terms.dart` -- add `survivalHpRatio`, sharing the survival computation. The awards need the closing ratio and the closing sign without reading `Money`.
- `lib/domain/game/model/award_unlock.dart` -- the `AwardUnlock` model.
- `lib/domain/game/rules/awards.dart` -- `eligibleAwards` with doc comments per condition.
- `lib/data/repositories/award_repository.dart` -- `AwardRepository` (`all`, `unlock`).
- `lib/state/game/award_repository_provider.dart` -- `awardRepositoryProvider`.
- `lib/state/award_evaluator.dart` -- `AwardEvaluator` and `awardEvaluatorProvider`, with serialized evaluation and pause/resume.
- `lib/main.dart` -- keep the evaluator listened in `bootstrap`, and update its doc.
- **Tests:**
  - `test/domain/game/terms_test.dart` -- `survivalHpRatio`: 1/3, 0.5, negative, a max of 0, and cut-ledger use.
  - `test/domain/game/awards_test.dart` -- one unlocking and one not-yet-unlocking test per award id (all 18), the matrix's rule rows, and the grace-window debit test.
    - Add a money-ban source scan of `awards.dart`.
    - Add a performance test: the `xp_test` 3-year, 10-budget, 10,000-row dataset in under 5 s.
  - `test/data/repositories/award_repository_test.dart` -- insert, re-insert keeping `unlockedAt`, an unknown id throwing with nothing written, and `all()`.
  - `test/state/award_evaluator_test.dart` -- the evaluator over an in-memory DB, with `gameSnapshotProvider` overridden by a test-controlled snapshot and a fixed `clockProvider`. Check:
    - a newly satisfied id is inserted with the clock's now;
    - re-emission doesn't duplicate rows or change them;
    - sticky after the condition turns false;
    - a `StateError` snapshot is survived;
    - loading and error emissions are ignored;
    - nested pause/resume runs exactly once, and a stray resume is ignored;
    - `pause()` awaits an in-flight evaluation;
    - no work after dispose.
  - `test/architecture_test.dart` (or a new `test/state/award_single_writer_test.dart`) -- the single-caller and single-writer source scans.

**Acceptance Criteria:**

- Given the running app (`bootstrap`), when a counted transaction is added through `TransactionRepository`, then a `first-log` row appears in `award_unlocks` without any caller touching the evaluator. Cover this in `test/main_test.dart` or the evaluator test with the real `gameSnapshotProvider`.
- Given the existing tests, when the story is done, then they pass, including `test/main_test.dart` and `test/architecture_test.dart`.
- Given `flutter analyze`, when run, then there are no issues.

## Spec Change Log

## Review Triage Log

### 2026-10-23 — Review pass
- verdicts: 28 findings — high 0, medium 0, low 24, false 4, maybe-false 0
- findings:
  - `[low]` `[patch]` (verification-gap) `untouched` and `comeback` are never tested on a survived period older than the newest survived one, so a loop that stopped at the first survived period would still pass. Fixed: two tests where only an older survived period qualifies.
  - `[low]` `[patch]` (verification-gap) The evaluator's `DataError` branch has no test. Fixed: a one-shot `DataError` from the repository, then a later emission unlocks.
  - `[low]` `[reject]` (intent) The grace-window debit is tested only on `eligibleAwards`, not through the evaluator. The evaluator passes the rule's result through unchanged and never filters ids, so a second test at that surface would prove nothing new.
  - `[low]` `[reject]` (intent) Stickiness is tested with `first-log`, not with a `level-5` XP drop. The evaluator never deletes or updates any row, whatever the id, so the property is the same.
  - `[low]` `[reject]` (intent) The full chain is tested end to end only for `first-log` (`main_test`). Each half is covered: rules to ids in `awards_test`, and ids to rows in `award_evaluator_test`.
  - `[low]` `[reject]` (intent) "Single caller" is enforced by a static source scan, not the runtime call graph. That is the codebase convention for layer rules (`architecture_test`).
  - `[low]` `[reject]` (intent) The catalog prose becomes operational definitions that the tests check against themselves. The translations are spec decisions recorded in the Boundaries section; changing them would mean editing the spec.
  - `[low]` `[reject]` (intent) No per-award case runs through the evaluator. Same reasoning as the end-to-end finding.
  - `[false]` `[reject]` (intent) `sprint-status.yaml` and the spec's status are not in the diff. The workflow updates the spec at finalize, and the sprint sync is a BMAD step, not app work.
  - `[low]` `[patch]` (edge) A `DomainError` from the rules escapes the unawaited `_run` as an uncaught error. Fixed: `on DomainError` is logged like the others, with a test.
  - `[low]` `[patch]` (edge) `AwardRepository._guard` rethrows `DomainError`, which the evaluator didn't catch. Same root cause and fix as the previous finding.
  - `[false]` `[reject]` (edge) Unlocks are written after dispose or pause. `ref.mounted` is checked after `all()`; `unlock` follows synchronous work only; and `pause()` by design waits for the in-flight evaluation.
  - `[low]` `[reject]` (edge) `comeback` counts a partial first period, or a reset-cut period, that closed below 0. The spec defines q as any non-null previous period, and the catalog says "the period right after one that closed with HP < 0". Changing that would mean editing the spec.
  - `[false]` `[reject]` (edge) A budget that ends or resets mid-window blocks `full-house`. That is the epic's rule: an eligible budget stays in the denominator, and a mid-window end makes it "not survived".
  - `[low]` `[reject]` (edge) The single-writer scan can miss an identifier inside string interpolation. That pattern never appears for a table accessor, and the fix would add parsing complexity.
  - `[low]` `[reject]` (edge) The bootstrap test uses the real clock and expects exactly `['first-log']`. A fresh database with one row can satisfy only `first-log`, and `bootstrap` builds its own container, so `clockProvider` can't be overridden there.
  - `[false]` `[reject]` (edge) `awards.dart` calls `budgetPeriodAt`, `isCounted` and `level` outside `terms.dart`. The spec names these exact functions in its condition definitions; they are the shared domain definitions, not new terms.
  - `[low]` `[patch]` (blind) `DomainError` is not caught in `_evaluate`. Same as the edge-case finding; fixed there.
  - `[low]` `[reject]` (blind) `comeback` can unlock from a partial first period. Same as the edge-case finding: it is a spec decision.
  - `[low]` `[patch]` (blind) The money-ban token `hp(` is case-sensitive and misses `survivalHp(`. Fixed: `survivalHp(` is banned too.
  - `[low]` `[reject]` (blind) Nothing restricts `awardRepositoryProvider` to the evaluator. Story 4.5 must use the repository to write `seenAt`, so that restriction would be wrong; the spec restricts the evaluator and the table.
  - `[low]` `[patch]` (blind) The `DataError` path and a pause arriving while a rerun is pending have no tests. Fixed: both tests added.
  - `[low]` `[reject]` (blind) No award rule test passes resets. Reset handling lives in `budgetPeriodAt` and the terms, which `terms_test` and `xp_test` cover; awards adds no reset logic.
  - `[low]` `[reject]` (blind) The 5 s performance threshold is flaky and loose. It mirrors the existing `xp_test` budget, which has been stable.
  - `[low]` `[reject]` (blind) The bootstrap test polls in real time. Same as the edge-case finding; the 5 s bound only caps a wait that ends at the first write.
  - `[low]` `[patch]` (blind) `survivalHpRatio`'s doc omits the [-1, 1] clamp. Fixed: the doc states it.
  - `[low]` `[reject]` (blind) Each emission re-reads `award_unlocks` and recomputes `totalXp`. The cost is noted in Design Notes, and a cache would add invalidation state for little gain.
  - `[low]` `[reject]` (blind) `unlock` doesn't return early on an empty `ids`, and `all()` is unordered. An empty batch is a harmless no-op, and ordering belongs to the consumers in Stories 4.5 and 4.6.

## Design Notes

- **Ratio, not Money:** `untouched` reads the closing ratio and `comeback` reads the closing sign. A new term in `terms.dart` keeps the awards file free of `Money`, as AD-8 requires. It uses survival values, which are judged on the grace-cut ledger, so a back-dated row created after grace never unlocks anything (AD-8 Grace).
- **Literal streaks:** `period-streak-N` and `log-streak-N` read the current `periodStreak` and `logStreak`, exactly as the catalog states, not a historic best. A streak is visible to the evaluator for at least a day (log) or a period (budget) before it can break, so any app open in that time unlocks it, and unlocks are sticky.
- **`unlockedAt` from the real clock:** `snapshot.nowUtcMs` changes only on clock ticks. Using it could date an unlock before `awardsShelfOpenedAt` and hide the "NEW" badge. Rules still judge at `snapshot.nowUtcMs`.
- **Cost:** each emit now runs `totalXp` twice, once for the header and once for the evaluator, plus `eligibleAwards`. The early exit once all 18 are unlocked bounds it. Measuring on a device stays deferred, as in Story 4.3.

## Verification

**Commands:**
- `flutter analyze` -- expected: No issues found.
- `flutter test` -- expected: all pass except the 4 known `test/tool/release_tag_test.dart` CLI failures, which also fail on the baseline.

## Auto Run Result

Status: done

**Summary:** Awards now unlock automatically and permanently.

- `eligibleAwards(snapshot, totalXp)` judges all 18 catalog awards on read. It is built on the `terms.dart` terms plus a new `survivalHpRatio`, never reads `Money`, and counts only final periods and windows, so nothing unlocks during grace.
- `AwardEvaluator` is kept listened from `bootstrap`. On each loaded snapshot it inserts the newly satisfied ids through `AwardRepository`, the only writer of `award_unlocks`, stamped with the real clock.
- Unlocks are sticky.
- Evaluations never overlap.
- Pause and resume nest, for Epic 6's restore.

**Files changed:**
- `lib/domain/game/rules/terms.dart` -- `survivalHpRatio`, sharing a private `_survival` with `survivalHp`, whose behaviour is unchanged.
- `lib/domain/game/model/award_unlock.dart` -- the `AwardUnlock` model.
- `lib/domain/game/rules/awards.dart` -- `eligibleAwards` and its period and full-house walks.
- `lib/data/repositories/award_repository.dart` -- `all()` and `unlock(ids, unlockedAt)`, with insert-or-ignore and `ArgumentError` on an unknown id.
- `lib/state/game/award_repository_provider.dart` -- `awardRepositoryProvider`.
- `lib/state/award_evaluator.dart` -- `AwardEvaluator` and `awardEvaluatorProvider`.
- `lib/main.dart` -- `bootstrap` keeps the evaluator listened.
- **Tests:**
  - `test/domain/game/awards_test.dart` (new) -- all 18 ids, the matrix rows, the grace debit, older qualifying periods, performance and the money ban.
  - `test/data/repositories/award_repository_test.dart` (new).
  - `test/state/award_evaluator_test.dart` (new).
  - `test/state/award_single_writer_test.dart` (new).
  - `test/domain/game/terms_test.dart` -- `survivalHpRatio`.
  - `test/main_test.dart` -- end to end: after the real `bootstrap`, adding a transaction unlocks `first-log`.

**Review findings (28):**
- **Patched (7 low findings in 5 entries):**
  - `DomainError` is now caught in the evaluator (3 findings);
  - tests for an older qualifying `untouched`/`comeback` period;
  - tests for the evaluator's `DataError` path and a pause with a rerun pending (2 findings);
  - `survivalHp(` added to the money ban;
  - the clamp documented on `survivalHpRatio`.
- **Deferred:** none.
- **Rejected as low (17):**
  - grace tested only at the rule surface;
  - stickiness tested with `first-log`, not `level-5`;
  - only `first-log` tested end to end;
  - a static single-caller scan;
  - catalog prose translated by spec decisions;
  - no per-award test through the evaluator;
  - `comeback` counts a partial or reset-cut previous period, a spec decision (2 findings);
  - string interpolation in the scan;
  - the bootstrap test's real clock (2 findings);
  - `awardRepositoryProvider` left open, because Story 4.5 needs it for `seenAt`;
  - no award tests with resets;
  - the 5 s performance threshold;
  - the per-emit recompute cost;
  - an empty `unlock` and unordered `all()`.
- **Rejected as false (4):**
  - the BMAD bookkeeping is not in the diff;
  - a write after dispose or pause;
  - a mid-window end blocking `full-house` (that is the epic's rule);
  - `awards.dart` using non-`terms.dart` functions (the spec names them).

**Follow-up review recommended:** false. The pass patched no high or medium entry, only 5 low ones.

**Verification:**
- `flutter analyze`: no issues.
- `flutter test`: 1637 pass. Only the 4 known `test/tool/release_tag_test.dart` CLI tests fail, and they fail on the baseline too.
- The matrix audit found every row covered by a passing test. The "Sticky" row is covered with `first-log` turning false instead of a `level-5` XP drop; the behaviour is the same, because rows are never deleted.

**Residual risks:**
- Each snapshot emit now runs `totalXp` a second time, plus `eligibleAwards`, until all 18 awards are unlocked. On-device cost is still unmeasured, as in Stories 4.2 and 4.3.
- `period-streak-*` and `log-streak-*` read the current streak. A streak that grows and breaks while the app is never opened won't unlock.
- `comeback` counts a partial first period or a reset-cut period that closed below 0 as "the period before".
- The evaluator and bootstrap tests wait on the event queue or by polling, so they depend on timing.
