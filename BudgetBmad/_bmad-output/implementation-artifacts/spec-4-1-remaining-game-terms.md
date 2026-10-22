---
title: 'Story 4.1: Remaining game terms'
type: 'feature'
created: '2026-10-22'
status: 'done'
baseline_revision: 'cf5d89ca43234fb38f7b5926b8f279c9bb5d8665'
review_loop_iteration: 0
followup_review_recommended: false
context:
  - '{project-root}/_bmad-output/implementation-artifacts/epic-4-context.md'
warnings: ['oversized']
deferred:
  - summary: >-
      isDayUnderBudget recomputes the window, the period, the survival max HP and a full-ledger netSpend on every call, so scoring every day of every window costs about days times budgets times ledger.
    evidence: |-
      Each call runs budgetPeriodAt, _survivalMax (memo covers carry only) and netSpend over the full ledger.
      To settle it: include day-under-budget XP in Story 4.2's NFR6 benchmark (10,000 transactions, 10 budgets, 3 years).
      If it is too slow, add a per-window variant that sweeps the ledger once.
    location: >-
      lib/domain/game/rules/terms.dart (isDayUnderBudget)
    severity: medium (unverified)
---

<intent-contract>

## Intent

**Problem:** Story 4.2's XP rules and Story 4.4's award rules both need "window", "eligible budget", "day under budget", "day logged", `logStreak` and `isImported`. If each rule file defines them itself, the definitions will drift apart.

**Approach:** Add these six terms as pure functions to the existing `lib/domain/game/rules/terms.dart`, reusing Stories 2.2–2.4's rules. Leave the period terms' behaviour unchanged, and cover the new terms with fixed-clock unit tests.

## Boundaries & Constraints

**Always:**
- **window:** `window(utcMs, periodStartDay:, clock:)` returns the span from the calendar boundary at or before `utcMs` to the next one, i.e. `periodContaining`.
- **isEligible(budget, window, …):** true iff all of these hold:
  - `startedAt ≤ window.start`, and `endedAt` is null or `> window.start`;
  - `p = budgetPeriodAt(budget, resets, window.start)` satisfies `startedOnBoundary` (so a reset at `window.start` makes it ineligible, while `startedAt == window.start` keeps it eligible);
  - the ledger has at least one `isCounted` debit in `budget.categoryId` whose `occurredAt` is in the window.

  Eligibility does not depend on later resets or `endedAt` inside the window.
- **isDayUnderBudget(budget, dayUtcMs, …):** `dayUtcMs` is any instant on local date d. Let w = `window(dayUtcMs)` and p = the budget's period at `w.start`. The result is false when p is null or `p.end` is before the end of d (local midnight after d), so a reset or end at any time on or before d makes d and every later day of w false. Otherwise it is true iff `netSpend(p.start → end of d) × periodDays ≤ dayMaxHp × elapsedDays`, where:
  - `periodDays` is the number of local dates in w;
  - `elapsedDays` counts local dates from `w.start` through d, inclusive;
  - `dayMaxHp = max(0, min(limit in effect at p.start, periodLimit(p)) − carriedPenalty(p))`, the same survival max HP as `survivalHp` but over the full ledger;
  - the comparison uses `amountMinor` integers through `BigInt`, with no division or rounding.

  With `dayMaxHp` 0, the day is under budget iff `netSpend` is 0. It takes an optional `MaxHpMemo` that it passes on to `carriedPenalty`.
- **isDayLogged(dayUtcMs, ledger, clock):** true iff some `isCounted` row has `createdAt` on the same local date as `dayUtcMs`. It ignores `occurredAt`, `capturedAt` and origin, so imported and auto-added rows count.
- **logStreak(GameSnapshot):** let today be the local date of `snapshot.nowUtcMs`. Start at today if it is logged, else at yesterday. Count consecutive logged local dates backwards from there. Return 0 if neither today nor yesterday is logged. Build one set of logged local dates in a single pass, not one ledger scan per day.
- **isImported(t):** an exhaustive `switch` on `origin`: `sms` and `paste` give true, `manual` gives false.
- **Local dates and AD-1:** local dates come from `localWallClock`/`localMidnightUtcMs`, so DST-safe day counting uses the date, not `ms ÷ 86 400 000` of UTC instants. Stay within AD-1: domain imports only, a `Clock` for the zone, an explicit `now` (from the snapshot for `logStreak`). The answers are bools and counts; `Money` stays internal.
- **Header comment:** update `terms.dart`'s header comment to list the new terms. XP dating is left for Story 4.2.

**Never:**
- Don't change the behaviour or signatures of `graceEnd`, `isFinal`, `startedOnBoundary`, `endedOnBoundary`, `gameTime`, `survivalHp`, `isSurvived` or `periodStreak`. Extracting a private helper they share is allowed.
- Don't add XP, level, catalog, award code, providers, UI, l10n or schema changes.
- Don't create a second terms file, and don't persist or cache streaks (AD-2).

## I/O & Edge-Case Matrix

The boundary is the 1st, the clock is IST, and the budget is INR on `food` with a limit of 3000, carry off, started on the Mar 1 00:00 boundary unless stated. April has 30 days.

| Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----------|--------------|---------------------------|----------------|
| Window | Apr 15 12:00 | Apr 1 00:00 → May 1 00:00 | none |
| Eligible | debit Apr 3 | isEligible(April) true | none |
| No debit | only a credit in April, or a debit in another category | false | none |
| Created mid-window | startedAt Apr 10 | false for April | none |
| Ended at window start | endedAt Apr 1 00:00 | false for April | none |
| Reset at boundary | reset at Apr 1 00:00 | false for April | none |
| Mid-window reset | eligible; reset Apr 12 15:00 | stays eligible; isDayUnderBudget false for Apr 12 and Apr 20 even with no spend; Apr 11 is judged normally | none |
| Pace, on/over | debit 1000 on Apr 10 | Apr 10 true (1000×30 ≤ 3000×10); Apr 9 also true (nothing spent by then); debit 1001 instead makes Apr 10 false | none |
| maxHp 0 | carry on, March overspent so April dayMaxHp is 0 | no April spend: true; any April net spend: false | none |
| Late limit raise | debit 1000 Apr 5 (false: 30000 > 15000); on Apr 20 a 9000 version is added | Apr 5 stays false (min of 3000 and 9000 is 3000) | none |
| Back-dated | createdAt Apr 10, occurredAt Mar 2 | Apr 10 logged; Mar 2 not logged | none |
| Imported | sms/paste row, status auto | isImported true and its createdAt day is logged; manual row: isImported false | none |
| Streak | logged Apr 8, 9, 10; now Apr 10 | 3; now Apr 11 (nothing that day): 3; now Apr 12: 0 | none |
| Review row | only a `review` row created Apr 10 | Apr 10 not logged | none |

</intent-contract>

## Code Map

- `lib/domain/game/rules/terms.dart` -- target file. Holds the period terms from Story 2.4. `survivalHp` (lines ~110–150) has the min-limit-minus-carry logic to share. `_hasResetAt` is reusable. Its imports already cover budget, ledger, time and money.
- `lib/domain/game/model/game_snapshot.dart` -- `transactions` (counted only), `budgets`, `limits`, `resets`, `settings.periodStartDay`, `nowUtcMs`, `clock`. Only `logStreak` takes it; models never import rules.
- `lib/domain/time/rules/calendar_boundaries.dart` -- `periodContaining(utcMs, periodStartDay, clock)` is the window.
- `lib/domain/time/rules/local_time.dart` -- `localWallClock` (local y/m/d) and `localMidnightUtcMs` (DST-safe midnight). Use `DateTime.utc(y, m, d)` differences for day counts.
- `lib/domain/budget/rules/budget_period.dart` -- `budgetPeriodAt`, which returns null before `startedAt` or at/after `endedAt`.
- `lib/domain/budget/rules/net_spend.dart` -- `netSpend(budget, range, ledger)`, by `occurredAt` and floored at 0.
- `lib/domain/budget/rules/max_hp.dart` -- `carriedPenalty`, `MaxHpMemo`.
- `lib/domain/budget/rules/period_limit.dart` -- `periodLimit`. Limit at start = `periodLimit(budget, limits, TimeRange(start, start + 1))`.
- `lib/domain/ledger/rules/counted.dart` -- `isCounted`. `lib/domain/ledger/model/transaction_origin.dart` -- `manual`, `sms`, `paste`.
- `test/domain/game/terms_test.dart` -- existing helpers (`istMs`, `food()`, `tx`, `debit`, `credit`, `limit`) and the `FixedClock` from `test/support/fixed_clock.dart`. Add new groups here.
- `test/architecture_test.dart` -- enforces AD-1 imports. No change is expected.

## Tasks & Acceptance

**Execution:**
- `lib/domain/game/rules/terms.dart` -- add `window`, `isEligible`, `isDayUnderBudget`, `isDayLogged`, `logStreak` and `isImported` with dartdoc in the file's style. Extract a private survival-max helper used by both `survivalHp` and `isDayUnderBudget`, and update the header comment. -- one definition of each term (AD-8).
- `test/domain/game/terms_test.dart` -- add groups for each new term covering every I/O matrix row, plus a DST zone (`steppedZone`) case for `periodDays`/`elapsedDays` and `isDayLogged`. -- the story's required fixed-clock coverage.

**Acceptance Criteria:**
- Given the existing period-term tests, when the story is done, then they pass unchanged.
- Given `flutter analyze` and `flutter test`, when run, then there are zero issues and all tests pass, including `test/architecture_test.dart`.

## Spec Change Log

## Review Triage Log

### 2026-10-22 — Review pass
- verdicts: 21 findings — high 0, medium 3, low 11, false 6, maybe-false 1
- findings:
  - `[false]` `[reject]` (intent) Day max HP is the survival max HP, not the epic's literal `maxHp` — the Design Notes record this choice. Story 4.2 requires that raising a limit never adds XP, and only the survival max HP guarantees that. A test pins it.
  - `[false]` `[reject]` (intent) "Not survived at close" after a mid-window reset or end is not tested in this diff — `isSurvived` already requires `endedOnBoundary`, which is false for a reset or `endedAt` mid-period. Story 2.4's existing tests cover that, and they pass unchanged.
  - `[false]` `[reject]` (intent) The signatures take explicit ledger, limits and clock arguments instead of the epic's shorthand — the spec defines these signatures to match the Story 2.4 terms. Only `logStreak` takes the snapshot, as the epic asks.
  - `[false]` `[reject]` (intent) No evidence that `flutter analyze` and `flutter test` ran — both ran: analyze found no issues and all 85 game tests passed. The 4 failures in the full run are in `test/tool/release_tag_test.dart` and fail identically on the baseline commit.
  - `[low]` `[patch]` (blind) `logStreak` re-implements "day logged" instead of sharing it with `isDayLogged` — one private helper is now used by both.
  - `[low]` `[patch]` (blind) The `window` parameter of `isEligible` shadows the `window()` function — renamed the parameter.
  - `[low]` `[patch]` (blind) `isEligible` repeats the `startedAt`/`endedAt` checks that `budgetPeriodAt` already makes — removed the duplicate early returns.
  - `[low]` `[reject]` (blind) `isEligible` does not assert its window precondition — the existing terms (`startedOnBoundary`, `survivalHp`) state their preconditions without asserting them either. Adding a guard is extra code for a misuse no caller can reach.
  - `[low]` `[patch]` (blind) `isDayUnderBudget` does not say how it relates to eligibility, so a reset at `w.start` still judges days — added dartdoc saying callers combine it with `isEligible`. Grouped with the edge-case finding on reset at the window start.
  - `[low]` `[patch]` (blind) No rule for today or future days — added dartdoc: it does not check whether d has ended, and XP counts d only after it ends (Story 4.2). Grouped with the edge-case finding on future days.
  - `[low]` `[patch]` (blind) The direction rule for "day logged" is neither documented nor tested — the dartdoc now says any direction, and a test shows a credit-only day is logged.
  - `[medium]` `[patch]` (blind) No test uses a `periodStartDay` other than 1 — added a window and pace case with `periodStartDay` 15. Grouped with the verification-gap finding on mid-month windows.
  - `[low]` `[reject]` (blind) `isEligible` tests skip `ignored` and `auto` statuses and an `endedAt` just after the window start — `counted_test.dart` covers status filtering, and the mid-window `endedAt` case already stays eligible. Each extra case adds little.
  - `[low]` `[reject]` (blind) The test helper `row()` hard-codes the amount — cosmetic. Only one test builds its own literal.
  - `[maybe-false]` `[defer]` (blind) `isDayUnderBudget` costs O(days × budgets × ledger) per window — deferred to Story 4.2's benchmark (medium, unverified).
  - `[medium]` `[patch]` (verification) Day counts are untested on windows that don't start on the 1st — added a test with `periodStartDay` 15 (Apr 15 → May 15, on-pace and over-pace on May 3).
  - `[medium]` `[patch]` (verification) No test shows `dayMaxHp` uses the full ledger and not the grace-cut ledger — added a carry case with a back-dated March debit created after March's grace end.
  - `[low]` `[patch]` (edge) A future day passed to `isDayUnderBudget` returns true — documented that it does not check whether d has ended (same fix as the blind-hunter finding above).
  - `[low]` `[patch]` (edge) A reset at the window start judges days with no carry, unlike `isEligible` — documented that callers combine it with `isEligible` (same fix as the blind-hunter finding above).
  - `[false]` `[reject]` (edge) A budget ended mid-window is eligible because of a debit after `endedAt` — eligibility is defined per category over the whole window and does not depend on a later `endedAt`. Ending a budget never changes its eligibility, so ending can't raise the share.
  - `[false]` `[reject]` (edge) A foreign-currency debit with no rate makes a budget eligible — eligibility deliberately reads no currencies (NFR8). A tiny same-currency debit has the same effect, so this is no new exploit.

## Design Notes

- **Day max HP:** "maxHp" in the day-under-budget formula is read as the survival max HP (the lower of the at-start and resolved limits, minus carry). Story 4.2 requires that raising a limit never increases XP. With the plain `maxHp`, raising a limit late would turn past days into under-budget days.
- **Eligibility debits:** eligibility counts debits by `occurredAt`, the same time base as `netSpend`. It ignores currency and amount, so it reads no money (NFR8).
- **Day keys:** a local-date key such as `localWallClock(ms)` truncated to a UTC midnight makes the `logStreak` set and its backwards stepping DST-safe.

## Verification

**Commands:**
- `flutter analyze` -- expected: No issues found.
- `flutter test test/domain/game/` -- expected: all pass.
- `flutter test` -- expected: all pass.

## Auto Run Result

Status: done

**Summary:** Added the remaining game terms to `lib/domain/game/rules/terms.dart`: `window`, `isEligible`, `isDayUnderBudget`, `isDayLogged`, `logStreak` and `isImported`. The period terms behave as before; their survival max HP logic now lives in the private helper `_survivalMax`, which `isDayUnderBudget` also uses. The day max HP is the lower of the at-start and resolved limits, minus carry, so raising a limit late can't make a past day under budget. Day counting uses local dates and is DST-safe.

**Files changed:**
- `lib/domain/game/rules/terms.dart` -- adds the six terms plus the private helpers `_survivalMax`, `_localDate`, `_loggedDate`, `_previousDate` and `_daysBetween`, and updates the header comment.
- `test/domain/game/terms_test.dart` -- new groups for each term. They cover every I/O matrix row, DST (`steppedZone`), `periodStartDay` 15, a credit-only logged day, and the full-ledger carry in `dayMaxHp`.

**Review findings:** 21 in total.
- **Patched:** 3 medium entries (one is two findings grouped) and 9 low findings (four of them grouped into two entries).
  - **Medium:** a `periodStartDay` 15 test, and a test that `dayMaxHp` uses the full ledger.
  - **Low:**
    - one shared "day logged" helper;
    - the `isEligible` parameter renamed to `span`;
    - the duplicate early returns removed;
    - dartdoc on eligibility gating and on days not yet ended;
    - credits now documented and tested as logging a day.
- **Deferred:** 1, the cost of `isDayUnderBudget`, which Story 4.2's benchmark should settle.
- **Rejected as low (3):**
  - the unasserted window precondition, which matches the existing terms' style;
  - extra status and boundary eligibility tests, already covered by `counted_test.dart`;
  - the `row()` helper's fixed amount, which is cosmetic.
- **Rejected as false (6):**
  - four intent-audit items: the day max HP is a documented spec choice; "not survived at close" is covered by Story 2.4; the signatures are as the spec defines; the commands did run;
  - debits after `endedAt` counting toward eligibility, which matches the definition;
  - a foreign-currency debit counting toward eligibility, which is not a new exploit.

**Follow-up review recommended:** false. The patched entries were 0 high, 3 medium and 6 low (9 low findings). Both medium patches only add tests, and those tests pass, so no unverified risk remains to name.

**Verification:**
- `flutter analyze`: no issues.
- `flutter test test/domain/game/ test/architecture_test.dart`: 99 passed.
- Full `flutter test`: 1464 passed and 4 failed. The 4 failures are all in `test/tool/release_tag_test.dart`, where `dart run` fails with "Running build hooks failed." They fail the same way on the baseline commit `cf5d89ca43234fb38f7b5926b8f279c9bb5d8665`, so they come from the environment, not this story.

**Residual risks:**
- `isDayUnderBudget` costs about days × budgets × ledger, which is deferred to Story 4.2's benchmark.
- Story 4.2 must gate day-under-budget XP on `isEligible` and on d having ended, as the dartdoc says.
- The planning docs disagree on whether the grace cut-off uses `createdAt` or `capturedAt ?? createdAt`; this was noted while compiling the epic context. The code follows the existing `gameTime`.
