---
title: 'Story 2.4: Period game terms'
type: 'feature'
created: '2026-10-19'
status: 'done'
baseline_commit: '3c2ebda2c3057fcc74056908b718a686e979aede'
review_loop_iteration: 0
followup_review_recommended: false
context:
  - '{project-root}/_bmad-output/implementation-artifacts/epic-2-context.md'
warnings: ['oversized']
deferred:
  - summary: >-
      periodStreak costs roughly periods squared times the ledger size when carry is on. Each isSurvived re-filters the ledger and runs an uncached carry chain, and the snapshot's MaxHpMemo can't be shared because each period has its own survival ledger.
    evidence: |-
      periodStreak calls isSurvived for each period it walks back through. survivalHp filters the full ledger by createdAt < graceEnd, then carriedPenalty walks the chain over that filtered ledger with no memo.
      graceEnd is also computed three times per period.
      To settle it: include periodStreak for every budget in Story 2.5's NFR6 benchmark (10,000 transactions, 10 budgets, 3 years).
      If it is too slow, one option is to memoize the survival judgement per (budgetId, period.start) for a snapshot. That is safe because the survival ledger depends only on the period.
    location: >-
      lib/domain/game/rules/terms.dart (periodStreak, survivalHp)
    severity: medium (unverified)
---

<intent-contract>

## Intent

**Problem:** Budget screens (2.8) and Epic 4's game rules both need to know when a period counts as "survived", when it is final (the 3-day grace), and how long a budget's streak is. If each defines these itself, they will disagree.

**Approach:** Create `lib/domain/game/rules/terms.dart` with pure functions: `graceEnd`, `isFinal`, `startedOnBoundary`, `endedOnBoundary`, `survivalHp`, `isSurvived` and `periodStreak`. They are built on Stories 2.2 and 2.3's budget rules, and a header comment lists what Epic 4 will add.

## Boundaries & Constraints

**Always:**
- **graceEnd:** `graceEnd(period, clock)` is local 00:00 three local dates after the local date of `period.end`. `isFinal(period, now, clock)` is `now ≥ graceEnd`.
- **Started on a boundary:** true iff `period.start` equals the start of `periodContaining(period.start)` and no reset of this budget has `at == period.start`. If `startedAt` falls on that instant, the period still counts as starting on the boundary. A reset at the instant counts as a reset.
- **Ended on a boundary:** true iff `period.end` equals the end of `periodContaining(period.start)`, no reset of this budget has `at == period.end`, and `endedAt != period.end`. A reset or an `endedAt` at a boundary instant counts as the cause of the end.
- **Survival ledger:** only rows of `ledger` with `createdAt < graceEnd(period)` count toward survival. Edits, deletions and status changes to those rows still apply, because rules read the ledger as it is now.
- **survivalHp:**
  - `survivalLimit` = the lower of the limit in effect at `period.start` (latest version with `effectiveFrom ≤ period.start`) and `periodLimit(period)`.
  - `survivalHp = max(0, survivalLimit − carried) − netSpend(period)`.
  - `carried` is `carriedPenalty(...)`, and both `carried` and `netSpend` are computed over the survival ledger. With carry off, `carried` is 0.
- **isSurvived:** true iff `isFinal`, started on a boundary, ended on a boundary, and `survivalHp ≥ 0`.
- **periodStreak:** start from the latest period of the budget: the one containing `now`, or for an ended budget the one containing `endedAt − 1`. Walk back with `budgetPeriodAt(start − 1)` to the most recent final period. From there, count consecutive survived periods walking backwards. Any non-survived period ends the count, and so does the start of the budget. The result is 0 when no final period exists.
- **Header comment:** `terms.dart` opens with a comment saying that Epic 4 adds day logged, `logStreak`, window, eligible budget, `isImported` and XP dating to the same file.
- **Layers and inputs:** follow AD-1 (`domain/` only). Rules take a `Clock` for local time and an explicit `nowUtcMs`. The answer is a bool or a count; `Money` is used only internally.

**Never:**
- No snapshot type or provider (Story 2.5), and no XP, awards or Epic 4 terms.
- No persisting or caching of survival or streaks, and no UI or schema change.
- Don't change Stories 2.2 and 2.3's rules except to call them.

## I/O & Edge-Case Matrix

The boundary is the 1st, the clock is IST, and the budget is INR on `food` with a limit of 8000, started on the Mar 1 00:00 boundary unless stated. "Created" means `createdAt`; it equals `occurredAt` unless stated.

| Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----------|--------------|---------------------------|----------------|
| Grace end | period ends Apr 1 00:00 | graceEnd Apr 4 00:00; isFinal is false at Apr 3 23:59 and true at Apr 4 00:00 | none |
| Survived | March spend 7000, now Apr 10 | isSurvived true | none |
| Not final yet | March spend 7000, now Apr 2 | false | none |
| Debit on grace day 2 | March debit 2000 on Mar 31, created Apr 2; March spend before that 7000 | false before Apr 4 and false after (debt 1000), so March is never counted as survived | none |
| Back-dated credit after grace | March spend 9000; credit 2000 with occurredAt Mar 20, created Apr 10 | HP is −1000 + 2000 = 1000 (Story 2.2), but isSurvived is false: the credit is outside the survival ledger | none |
| Correction before grace | March debit 9000 created Mar 5, then deleted (removed from the ledger), now Apr 10 | isSurvived true | none |
| Partial first period | started Mar 10 | the March period is not survived (not started on a boundary) | none |
| startedAt on boundary | started Mar 1 00:00 exactly | counts as starting on the boundary | none |
| Reset at a boundary instant | reset at Apr 1 00:00 | March ended by a reset, so not survived; April starts with a reset, so not survived | none |
| Reset mid-period | reset Apr 12 | [Apr 1, Apr 12) is not survived and breaks the streak | none |
| endedAt at a boundary | endedAt May 1 00:00, April under budget | April is not survived (ended by `endedAt`) | none |
| Late limit raise | March limit 5000, raised to 9000 on Mar 28, spend 7000 | survivalLimit 5000, so not survived | none |
| Carry | started Feb 1 00:00, carry on, Feb debt 500, March limit 8000, March spend 7600 | survivalHp = 7500 − 7600 < 0, so not survived | none |
| Streak | Mar and Apr survived, May debt, Jun and Jul survived, now Aug 10 | periodStreak 2 | none |
| Streak skips the non-final period | Jul survived, now Aug 2 | Jul is not final, so the count starts at Jun | none |
| Grace across DST | a zone stepping +1h on Apr 2; period ends Apr 1 local 00:00 | graceEnd is local Apr 4 00:00 in the new offset | none |

</intent-contract>

## Code Map

- `lib/domain/budget/rules/budget_period.dart` -- `budgetPeriodAt(budget, resets, utcMs, {periodStartDay, clock})`. Periods also end at the next reset, and the result is null outside `[startedAt, endedAt)`.
- `lib/domain/budget/rules/period_limit.dart` -- `periodLimit(budget, limits, period)`. Use `periodLimit(budget, limits, TimeRange(start, start + 1))` for the limit in effect at `start`.
- `lib/domain/budget/rules/max_hp.dart` -- `carriedPenalty(budget, period, {limits, resets, ledger, periodStartDay, clock, memo})`, which is 0 at stop periods or with carry off. Pass the survival ledger and no memo.
- `lib/domain/budget/rules/net_spend.dart` -- `netSpend(budget, period, ledger)`, floored at 0.
- `lib/domain/time/rules/calendar_boundaries.dart` -- `periodContaining(utcMs, periodStartDay, clock)`.
- `lib/domain/time/rules/local_time.dart` -- `localWallClock(utcMs, clock)` and `localMidnightUtcMs(y, m, d, clock)`, which handles DST and day rollover. Use these for `graceEnd`.
- `lib/domain/ledger/model/transaction.dart` -- `createdAt` and `occurredAt`.
- `test/support/fixed_clock.dart` -- `FixedClock`, `ist`, `steppedZone(...)` for DST, and `localMs`. `test/domain/budget/max_hp_test.dart` shows the fixture style.

## Tasks & Acceptance

**Execution:**
- `lib/domain/game/rules/terms.dart`, in this order:
  - the header comment
  - `int graceEnd(TimeRange period, Clock clock)`
  - `bool isFinal(TimeRange period, int nowUtcMs, Clock clock)`
  - `bool startedOnBoundary(Budget, Iterable<BudgetReset>, TimeRange, {periodStartDay, clock})` and `bool endedOnBoundary(...)`
  - `Money survivalHp(Budget, TimeRange, {limits, resets, ledger, periodStartDay, clock})`
  - `bool isSurvived(Budget, TimeRange, {limits, resets, ledger, periodStartDay, clock, nowUtcMs})`
  - `int periodStreak(Budget, {limits, resets, ledger, periodStartDay, clock, nowUtcMs})`

  Each doc comment cites AD-8.
- `test/domain/game/terms_test.dart` -- every matrix row, using `FixedClock`, plus `steppedZone` for the DST row.

**Acceptance Criteria:**
- Given `terms.dart`, when it is read, then it holds only the period terms above and its header names the Epic 4 additions.
- Given the change, when `flutter analyze` and `flutter test` run, then there are zero issues and all tests pass, including `test/architecture_test.dart`.

## Spec Change Log

## Review Triage Log

### 2026-10-19 — Review pass
- verdicts: 28 findings — high 0, medium 0, low 18, false 8, maybe-false 2
- findings:
  - `[low]` `[patch]` blind: isSurvived and periodStreak don't document survivalHp's StateError — Patched: added the doc lines.
  - `[false]` `[reject]` blind: survivalHp throws when the first limit is written after startedAt — Story 2.1's `create` writes `startedAt` and the first limit's `effectiveFrom` from the same `now`, so a limit is always in effect at the first period's start.
  - `[low]` `[patch]` blind: the period precondition is unchecked, and the boundary functions don't state it — Patched the docs: the precondition sentence is now on both boundary functions. An assert was not added, which matches Story 2.3's decision.
  - `[low]` `[patch]` blind: the branch where the resolved limit is lower than the start limit is untested — Patched together with the verification-gap finding: a cut from 8000 to 6000 on Mar 20 gives survivalHp −1000.
  - `[low]` `[patch]` blind: the design note's claim (later-created rows never flip survival through carry) is untested — Patched together with the verification-gap finding.
  - `[low]` `[patch]` blind: the `createdAt == graceEnd` edge is untested — Patched together with the verification-gap finding.
  - `[low]` `[patch]` blind: untested paths (the clamp at 0, status changes, period start days other than 1) — Patched the clamp and the status-change correction. Day rollover is already covered by `localMidnightUtcMs` and the calendar tests.
  - `[low]` `[reject]` blind: streak test gaps (what stops the walk, a reset at a boundary inside the streak, carry inside the streak) — Each one goes through `isSurvived`, which is tested directly for all three. The streak only counts consecutive true results.
  - `[false]` `[reject]` blind: ending a budget wipes its streak — This is intended. AD-8 says any non-survived period breaks the streak, including one ended by `endedAt`, and unlocked awards stay sticky (Story 4.4).
  - `[maybe-false]` `[defer]` blind: the streak walk is quadratic — Deferred as medium (unverified), for Story 2.5's NFR6 benchmark.
  - `[low]` `[reject]` blind: survivalHp is public and returns Money, while the spec says Money is internal only — The spec's own task list asks for `survivalHp`, and Epic 4's game rules use `isSurvived` and `periodStreak` (bool and count). Making it private would only make the tests harder to read.
  - `[low]` `[patch]` edge: isFinal's doc implies survival is frozen — Patched: final now means rows created later no longer count, while corrections, carry changes and limit changes still apply.
  - `[false]` `[reject]` edge: a late row from the previous period is ignored for February but shrinks March's survival limit — This is consistent with AD-8. March is judged on every row created before March's grace end, and that row qualifies.
  - `[maybe-false]` `[defer]` edge: share one MaxHpMemo per streak call — It can't be shared, because each period's survival ledger is different. Folded into the same deferred performance entry.
  - `[low]` `[patch]` verification-gap: survival carry is never tested with the survival ledger — Patched: a February debit created Apr 10 leaves March's survivalHp at 400, so March is survived.
  - `[low]` `[patch]` verification-gap: a limit cut mid-period is untested — Patched.
  - `[low]` `[patch]` verification-gap: the clamp at 0 is untested — Patched: Feb spend 17000 and March spend 100 give survivalHp −100.
  - `[low]` `[patch]` verification-gap: exact-zero survival HP and the exact cutoff are untested — Patched: a spend of exactly 8000 is survived, and a row created at graceEnd is excluded.
  - `[low]` `[patch]` verification-gap: `_hasResetAt`'s budgetId filter is untested — Patched: another budget's reset at Apr 1 leaves both boundary checks true.
  - `[false]` `[reject]` intent: loose arguments instead of a snapshot — The snapshot type arrives in Story 2.5, which calls these terms with its own fields. The semantics are the same.
  - `[low]` `[reject]` intent: public Money from survivalHp — Same as the blind finding above.
  - `[false]` `[reject]` intent: what "hp ≥ 0" means — The epic defines survival with `survivalHp`, using the lower of the two limits and the grace-filtered ledger. The diff follows the epic.
  - `[low]` `[patch]` intent: the carry history cutoff is weakly tested — Patched by the late-created February debit test.
  - `[low]` `[patch]` intent: only deletion is tested as a correction — Patched: a status change to ignored on a pre-grace row is now tested.
  - `[false]` `[reject]` intent: no callers — This is a developer story. Story 2.5 (snapshot), Story 2.8 (UI) and Epic 4 will consume it.
  - `[false]` `[reject]` intent: grace as "3 days" versus local dates — The epic's acceptance criteria refine FR31 to "local 00:00 three local dates after", and that is what is implemented.
  - `[false]` `[reject]` intent: endedAt exactly at a boundary — The spec decides that the action at the boundary instant ends the period, consistent with the epic's reset tie rule. It is tested.
  - `[low]` `[reject]` intent: the period's validity is unchecked — Same as the blind precondition finding, handled with documentation only.

## Design Notes

**The survival ledger also drives carry.** AD-8 says a closed period is judged "only on transactions created before `period.end + 3 days`". Filtering the whole ledger once, by `createdAt < graceEnd`, and running the carry chain and `netSpend` over it makes survival fixed once final. Later-created rows, even ones dated into earlier periods, can never flip it. Corrections to rows created earlier still apply, as the epic requires.

**Ties at a boundary instant.** The epic settles `startedAt` (counts as the boundary) and a reset (counts as the reset). By the same rule, an `endedAt` exactly on a boundary counts as ending the budget, matching AD-8's "not a reset or `endedAt`" and its anti-farming purpose.

**Cost.** `periodStreak` evaluates `isSurvived` for each period it walks, and each one may walk a carry chain. That is fine at v1 scale. The performance concern deferred to Story 2.5 covers it.

## Verification

**Commands:**
- `flutter analyze` -- expected: No issues found
- `flutter test` -- expected: all tests pass. Put Flutter's `bin` first on PATH.

## Auto Run Result

Status: done

**Summary:** This adds `lib/domain/game/rules/terms.dart`. Its header says Epic 4 extends the same file, and it holds pure period game terms (AD-8):
- `graceEnd` (local 00:00 three local dates after the period end) and `isFinal`.
- `startedOnBoundary` and `endedOnBoundary`. A `startedAt` on a boundary counts as the boundary; a reset or `endedAt` at a boundary instant counts as that action.
- `survivalHp`: uses the lower of the start limit and the resolved limit, and computes carry and net spend over the rows created before grace ends.
- `isSurvived` and `periodStreak`.

No state, UI or schema change.

**Files changed:**
- `lib/domain/game/rules/terms.dart` -- the period terms.
- `test/domain/game/terms_test.dart` -- every matrix row (including DST grace), streak edges, and the review additions: carry against the survival ledger, a limit cut, the clamp at 0, exact edges, another budget's reset, and a status-change correction.

**Review findings:**
- 28 findings in total. 18 were low, 8 false and 2 maybe-false.
- 14 low findings were patched, in 8 changes: two documentation fixes and six tests.
- 1 entry was deferred, as medium (unverified): the cost of the streak walk, for Story 2.5's benchmark.
- 4 low findings were rejected and 8 were false. The reasons are in the Review Triage Log.

**Follow-up review recommendation:** false. Every patched entry was low: 14 low findings in 8 changes, 0 medium and 0 high.

**Verification:** `flutter analyze` found no issues, and `flutter test` passed all 669 tests, with Flutter's `bin` first on PATH.

**Residual risks:**
- `periodStreak` performance at the NFR scale (deferred).
- Ending a budget always ends its streak, by design: AD-8 counts a period ended by `endedAt` as not survived.
- The spine's AD-6 text still lacks "next reset" (deferred from Story 2.2).
