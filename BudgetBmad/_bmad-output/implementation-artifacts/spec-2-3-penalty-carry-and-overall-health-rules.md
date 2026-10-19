---
title: 'Story 2.3: Penalty carry and overall health rules'
type: 'feature'
created: '2026-10-19'
status: 'done'
baseline_commit: '8aec3003cddc864131312c41caad12661aecfb43'
review_loop_iteration: 0
followup_review_recommended: false
context:
  - '{project-root}/_bmad-output/implementation-artifacts/epic-2-context.md'
warnings: ['oversized']
deferred:
  - summary: >-
      Max HP and overall health cost (periods walked) x (whole ledger) per budget. The memo caches max HP but not net spend, so carriedPenalty and the fold rescan the ledger on every call.
    evidence: |-
      maxHp calls netSpend over the full ledger once per period on the chain. carriedPenalty's _debtOf calls netSpend again, even when the memo is full.
      At the NFR scale (10,000 transactions, 10 budgets, 3 years) that is roughly 36 x 10,000 row checks per budget per emit. That may or may not fit the 50ms budget.
      To settle it: Story 2.5's benchmark against NFR6. If it is too slow, pre-filter the ledger by categoryId once per budget, or memoize netSpend per (budgetId, period.start) alongside max HP.
    location: >-
      lib/domain/budget/rules/max_hp.dart (maxHp fold, _debtOf); lib/domain/budget/rules/overall_health.dart
    severity: medium (unverified)
---

<intent-contract>

## Intent

**Problem:** Story 2.2 gives a period's limit and net spend, but a budget with `carryPenalty` must shrink the next period's bar by the previous period's debt, live from the ledger. Home also needs one cross-budget "overall health" figure.

**Approach:** Add pure rules in `lib/domain/budget/rules/`:
- `carriedPenalty` and `maxHp`, which walk back through earlier periods using Story 2.2's `budgetPeriodAt`, `periodLimit`, `netSpend` and `hp`, with an optional per-snapshot memo;
- `overallHealth`, the mean `hpRatio` of active budgets at "now".

## Boundaries & Constraints

**Always:**
- **Max HP:**
  - With carry off: `maxHp(Pₙ) = limit(Pₙ)`.
  - With carry on: `maxHp(Pₙ) = max(0, limit(Pₙ) − carried(Pₙ))`, where `carried(Pₙ) = max(0, −hp(Pₙ₋₁))` and `hp(Pₙ₋₁) = maxHp(Pₙ₋₁) − netSpend(Pₙ₋₁)`.
  - A surplus never adds HP.
- **Where the carry chain stops:** `carried(Pₙ) = 0` when `Pₙ` is the budget's first period (`Pₙ.start == startedAt`) or began with a reset (one of the budget's resets has `at == Pₙ.start`). Such a period's own debt still carries into the next period.
- **Previous period:** `Pₙ₋₁` is `budgetPeriodAt(budget, resets, Pₙ.start − 1, …)`.
- **Live values:** everything is recomputed from the arguments on every call, so ledger edits and the current `carryPenalty` value apply to past periods too. Nothing is persisted.
- **Memo:** `maxHp` and `carriedPenalty` take an optional memo keyed by `(budgetId, period.start)`. With a memo, each period's max HP is computed at most once per memo. A memo is valid for one set of inputs only, which means one snapshot.
- **No recursion depth:** the walk back must be iterative, collecting the chain back to its stop period and then folding forward, so a long history can't overflow the stack.
- **Overall health:** `overallHealth` is the mean of `hpRatio(hp, maxHp)` at `now`, over budgets with `endedAt == null` that have a period containing `now`. It returns a value in [−1, 1], or `null` when no budget qualifies.
- **Layers and money:** follow AD-1 (`domain/` only) and AD-4 (`Money`; never mix currencies). Rules that need local time take a `Clock`.

**Never:**
- No persisted or cached state outside the caller-owned memo. No snapshot type or provider (Story 2.5), no survival, grace or streak terms (Story 2.4), and no UI or schema change.
- Don't change Story 2.2's rules except to call them.

## I/O & Edge-Case Matrix

The calendar boundary is the 1st, the clock is IST, and the budget is INR on `food` with a limit of 8000, started Mar 10 (a partial first period).

| Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----------|--------------|---------------------------|----------------|
| Carry off | carry false, March spend 9000 | max HP for April is 8000 | none |
| Debt carried out of a partial first period | carry on, March [Mar 10, Apr 1) spend 9000 | March max HP 8000, HP −1000; April carried 1000, max HP 7000 | none |
| Carry over three periods | add April spend 7500 | April HP −500; May carried 500, max HP 7500 | none |
| Surplus never adds HP | March spend 3000 | April max HP 8000, carried 0 | none |
| Debt larger than the limit | March spend 20000 | April carried 12000, max HP 0; April HP = −April spend | none |
| Reset between periods | March debt 1000, reset at Apr 1 00:00 | April begins with a reset: carried 0, max HP 8000 | none |
| Reset mid-period | reset at Apr 12; March debt 1000 | [Apr 1, Apr 12) carried 1000; [Apr 12, May 1) carried 0, and its own debt carries into May | none |
| Live correction | delete the March debit and recompute | April carried 0 | none |
| Carry toggled | same ledger, carry on and then off | 7000, then 8000 | none |
| Memo | with a memo, call May twice | identical results; March and April are each computed once (memo holds one entry per period) | none |
| Overall health | ratios 0.4 and −1 for two active budgets, plus one ended budget | −0.3 (the ended budget is excluded) | none |
| No active budgets | none, or only ended budgets | null | none |

</intent-contract>

## Code Map

- `lib/domain/budget/rules/budget_period.dart` -- `budgetPeriodAt(budget, resets, utcMs, {periodStartDay, clock}) → TimeRange?`. Periods also end at the next reset. Use `period.start − 1` to find the previous period.
- `lib/domain/budget/rules/period_limit.dart` -- `periodLimit(budget, limits, period) → Money?`. Null only with inconsistent inputs; treat that as a programming error (`StateError`).
- `lib/domain/budget/rules/net_spend.dart` -- `netSpend(budget, period, ledger) → Money`, which is already floored at 0.
- `lib/domain/budget/rules/hp.dart` -- `hp(maxHp, netSpend)`. `lib/domain/budget/rules/hp_ratio.dart` -- `hpRatio(hp, maxHp) → double`.
- `lib/domain/budget/model/*.dart` -- `Budget{carryPenalty, startedAt, endedAt, isActive}`, `BudgetLimit`, `BudgetReset{budgetId, at}`.
- `lib/domain/time/model/time_range.dart` -- `TimeRange(startUtcMs, endUtcMs)` with value equality.
- `test/domain/budget/rules_chain_test.dart` -- fixture style for chaining the rules (`FixedClock`, `ist`, `localMs`).

## Tasks & Acceptance

**Execution:**
- `lib/domain/budget/rules/max_hp.dart`:
  - `typedef MaxHpMemo = Map<(String, int), Money>`.
  - `Money carriedPenalty(Budget budget, TimeRange period, {required Iterable<BudgetLimit> limits, required Iterable<BudgetReset> resets, required Iterable<Transaction> ledger, required int periodStartDay, required Clock clock, MaxHpMemo? memo})`, which returns 0 when carry is off or at a stop period.
  - `Money maxHp(...)` with the same parameters.
  - An iterative walk back, with doc comments citing AD-7.
- `lib/domain/budget/rules/overall_health.dart` -- `double? overallHealth(Iterable<Budget> budgets, {required Iterable<BudgetLimit> limits, required Iterable<BudgetReset> resets, required Iterable<Transaction> ledger, required int periodStartDay, required Clock clock, required int nowUtcMs, MaxHpMemo? memo})`. Story 2.5's snapshot will call it with its own fields.
- `test/domain/budget/max_hp_test.dart` -- every carry and memo row of the matrix. The memo test also checks that the memo contains exactly one entry per period walked.
- `test/domain/budget/overall_health_test.dart` -- the overall-health rows, plus a budget with no period at `now` being skipped.

**Acceptance Criteria:**
- Given a carry chain of 60 consecutive monthly periods, when `maxHp` is computed for the last one, then it returns without a stack overflow and matches a hand-computed value.
- Given the change, when `flutter analyze` and `flutter test` run, then there are zero issues and all tests pass, including `test/architecture_test.dart`.

## Spec Change Log

## Review Triage Log

### 2026-10-19 — Review pass
- verdicts: 25 findings — high 0, medium 0, low 16, false 7, maybe-false 2
- findings:
  - `[low]` `[patch]` blind: maxHp/carriedPenalty don't check that `period` is a real budget period, so a range that isn't a period poisons the memo — Patched: both doc comments now state that `period` must come from `budgetPeriodAt` for the same inputs. Every caller derives periods that way.
  - `[low]` `[reject]` blind: the 60-period test doesn't prove the walk is iterative — The code is a plain `while` loop followed by a forward fold, as inspection shows. A chain of thousands of periods only adds test time.
  - `[low]` `[patch]` blind: the `isActive` filter in overallHealth is never exercised — Patched together with the verification-gap finding: added an ended budget whose `endedAt` is after now.
  - `[low]` `[patch]` blind: the overall-health tests never involve carry — Patched: added a carry-on budget whose March debt shrinks April's max HP.
  - `[low]` `[reject]` blind: one budget with no limit makes the whole Home figure throw — Unreachable, because Story 2.1's `create` always writes the first limit at `startedAt`. The StateError is the intended loud failure for a programming error.
  - `[low]` `[patch]` blind: missing max-HP cases (limit change mid-chain, another budget's reset, and others) — Patched the two that pin real behaviour (see the verification-gap findings). Credits, period start day 31, a shared memo across budgets, and the truncated end period reuse code that Story 2.2 already tests.
  - `[maybe-false]` `[defer]` blind: cost is periods times ledger size without a memo — Deferred as medium (unverified). Story 2.5's NFR6 benchmark will settle it.
  - `[maybe-false]` `[defer]` blind: carriedPenalty rescans the ledger even with a full memo — Same root cause and same deferred entry.
  - `[low]` `[patch]` blind: overallHealth takes both `clock` and `nowUtcMs` — Patched: the doc now says `nowUtcMs` is the instant and `clock` gives only the local zone.
  - `[low]` `[reject]` blind: the memo doc doesn't call out reusing the memo across a carry toggle — The doc already says to drop the memo when the budgets change, and `carryPenalty` is a budget field.
  - `[low]` `[patch]` edge: the memo key ignores `period.end` — Same precondition doc patch as the first blind finding.
  - `[low]` `[patch]` edge: a period start that isn't a boundary overlaps the previous period — Same precondition doc patch.
  - `[low]` `[patch]` edge: a period after `endedAt` is treated as a stop period — Same precondition doc patch.
  - `[low]` `[reject]` edge: periodStartDay isn't validated when carry is off — Callers get periods from `budgetPeriodAt`, which validates it first (Story 2.2). A second guard adds nothing reachable.
  - `[low]` `[reject]` edge: one bad budget throws away overall health — Same as the blind finding above.
  - `[low]` `[patch]` verification-gap: the `isActive` filter is untested — Patched: an ended budget with `endedAt` after now leaves the mean at −0.3, and on its own gives null.
  - `[low]` `[patch]` verification-gap: no test changes the limit within a chain — Patched: 8000 then 5000 from Apr 1 gives April max HP 4000 and May carried 600 / max HP 4400.
  - `[low]` `[patch]` verification-gap: another budget's reset not stopping the chain is untested — Patched: a reset of 'other' at Apr 1 leaves April carried 1000 / max HP 7000.
  - `[false]` `[reject]` intent: the "once per emit" memo guarantee depends on a future caller — The spec assigns snapshot wiring to Story 2.5. This story supplies the memo mechanism, which is tested.
  - `[false]` `[reject]` intent: an argument list instead of `overallHealth(snapshot)` — The snapshot type doesn't exist yet. Story 2.5 calls this rule with its own fields, with the same meaning.
  - `[false]` `[reject]` intent: "active" is narrowed to budgets that have a period at now — The extra case only arises when the clock is set back before `startedAt`. Skipping it matches "active budgets only" and is tested.
  - `[false]` `[reject]` intent: iterative instead of "computed recursively" — The recurrence is the same and so are the results. Iteration only avoids stack depth.
  - `[false]` `[reject]` intent: a reset that doesn't line up with a period start — Story 2.2's `budgetPeriodAt` starts a period at every reset, so every reset of the budget is some period's start.
  - `[false]` `[reject]` intent: nothing visible to the user — This is a developer story limited to `domain/budget/rules`. The UI comes in Stories 2.6 and 2.7.
  - `[false]` `[reject]` intent: smaller points (memo invalidation tested only without a memo; analyze not run) — Invalidation is the caller's documented duty. `flutter analyze` and `flutter test` ran: see Verification.

## Design Notes

**Iterative fold.** The rule walks back from `Pₙ` through `budgetPeriodAt(start − 1)` until it reaches a stop period, the start of the budget, or a memo hit. It then folds forward: `maxHp(stop) = limit`, and for each next period `maxHp = max(0, limit − max(0, −(prevMaxHp − prevNetSpend)))`, storing each result in the memo. With carry off it returns `limit(Pₙ)` without walking.

**Overall health semantics.** Overall health uses "active budgets only" (AD-5). A budget whose `startedAt` is after `now` (the clock was set back) has no current period and is skipped instead of counted as 0.

**Carry toggle.** Because `carryPenalty` is read from the current `Budget`, toggling it changes past periods' max HP too. This is the "live carry" behavior FR24 and FR25 require.

## Verification

**Commands:**
- `flutter analyze` -- expected: No issues found
- `flutter test` -- expected: all tests pass. Put Flutter's `bin` first on PATH.

## Auto Run Result

Status: done

**Summary:**
- Adds `carriedPenalty` and `maxHp` in `lib/domain/budget/rules/max_hp.dart`. They implement live, debt-only penalty carry (AD-7) by walking back through earlier periods iteratively and then folding forward, with an optional memo per snapshot (`MaxHpMemo`, keyed by `(budgetId, period.start)`).
- The carry chain stops at the budget's first period and at any period that began with one of its resets. A surplus never adds HP, and max HP is floored at 0.
- Adds `overallHealth` in `overall_health.dart`: the mean `hpRatio` at now over active budgets that have a period, or null when there are none.
- No state, UI or schema change.

**Files changed:**
- `lib/domain/budget/rules/max_hp.dart` -- `MaxHpMemo`, `carriedPenalty` and `maxHp`.
- `lib/domain/budget/rules/overall_health.dart` -- `overallHealth`.
- `test/domain/budget/max_hp_test.dart` -- every carry and memo row of the matrix, plus a limit change within the chain, another budget's reset, and a 60-period chain.
- `test/domain/budget/overall_health_test.dart` -- mean, ended and not-started budgets, carry affecting the ratio, and null.

**Review findings:**
- 25 findings in total.
- 6 entries were patched, all low:
  - the precondition doc for `period`
  - the doc on `clock` versus `nowUtcMs`
  - a test of the `isActive` filter
  - a test of overall health with carry
  - a test of a limit change within the chain
  - a test that another budget's reset doesn't stop the chain
- 1 entry was deferred, as medium (unverified): the cost of rescanning the ledger, for Story 2.5's 50ms benchmark.
- 7 findings were false and 6 low ones were rejected. The reasons are in the Review Triage Log.

**Follow-up review recommendation:** false. Every patched entry was low: 6 low, 0 medium and 0 high.

**Verification:** `flutter analyze` found no issues. `flutter test` passed all 643 tests, with Flutter's `bin` first on PATH.

**Residual risks:**
- Performance at the NFR scale is untested until Story 2.5 (deferred).
- The memo is correct only if the caller drops it whenever any input changes.
- The spine's AD-6 text still lacks "next reset" (deferred from Story 2.2).
