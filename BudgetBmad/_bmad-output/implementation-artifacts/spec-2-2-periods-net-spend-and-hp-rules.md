---
title: 'Story 2.2: Periods, net spend, and HP rules'
type: 'feature'
created: '2026-10-19'
status: 'done'
baseline_commit: '36501d3d06dbd00f571aac38c924a6d2d4a123e7'
review_loop_iteration: 0
followup_review_recommended: false
context:
  - '{project-root}/_bmad-output/implementation-artifacts/epic-2-context.md'
warnings: ['oversized']
deferred:
  - summary: >-
      The architecture spine's AD-6 still says a period ends at the earliest of {next calendar boundary, endedAt}, but budgetPeriodAt also ends it at the next reset.
    evidence: |-
      The extra end point is required: without it, the periods before and after a reset overlap and the same spends count twice. The epic's Story 2.4 text also expects it ("the period it closes was ended by a reset").
      The spine is binding (AGENTS.md), and only BMAD planning workflows may edit it, so this build can't amend it.
      Run bmad-correct-course (or an architecture update) to add "next reset" to AD-6's period-end list, so later stories that read AD-6 don't build the old rule.
    location: >-
      BudgetBmad/_bmad-output/planning-artifacts/architecture/architecture-BudgetMane-2026-10-15/ARCHITECTURE-SPINE.md (AD-6); lib/domain/budget/rules/budget_period.dart
    severity: medium
---

<intent-contract>

## Intent

**Problem:** Story 2.1 stores budgets, limit versions and resets, but nothing turns them into a period, a limit, a net spend or an HP figure. The health bar (2.6) and the game (2.4, Epic 4) must read exactly the same numbers from one set of pure rules.

**Approach:** Add pure functions in `lib/domain/budget/rules/`:
- the budget period containing an instant
- the limit that applies to a period
- the counted amount of a transaction in a budget's currency, plus `needsRate`
- `netSpend`
- `hp`
- `hpRatio`

Each one takes plain model values and an injected `Clock`, and none touches storage.

## Boundaries & Constraints

**Always:**
- **Layers and money:** follow AD-1 (`domain/` imports only `domain/`) and AD-4 (`Money`, never `double` for money; never sum across currencies).
- **Period:** the budget period containing instant `t` starts at the latest of {calendar period start for `t` (`periodContaining`), the latest of the budget's resets with `at ≤ t`, `startedAt`}. It ends at the earliest of {calendar period end, the earliest of the budget's resets with `at > t`, `endedAt`}. It is `null` when `t < startedAt` or when `endedAt != null && t ≥ endedAt`. Ranges are half-open.
- **Limit:** a period's limit is the version for this budget with the greatest `effectiveFrom < period.end`. Ties on `effectiveFrom` go to the version that comes later in the input order (Story 2.1's repository supplies `(effectiveFrom, rowid)` order).
- **Counted amount:** a transaction contributes `amount` when `amount.currency == budget.currency`, otherwise `converted` when that is in the budget's currency, otherwise nothing. `needsRate(t, budget)` is true exactly when it contributes nothing. It looks only at currency and is never stored.
- **`netSpend`:** sums counted (`isCounted`) transactions with `categoryId == budget.categoryId` and `period.start ≤ occurredAt < period.end`. Debits add and credits subtract. The result is a `Money` in the budget's currency, floored at 0.
- **`hp`:** `hp = maxHp − netSpend`, which may be negative.
- **`hpRatio(Money hp, Money maxHp)`:** returns `clamp(hp/maxHp, −1, 1)` when `maxHp > 0`. When `maxHp == 0` it returns −1 if `hp < 0`, else 0. It lives in `domain/budget/rules/hp_ratio.dart` and is the only ratio function.
- **Clock and inputs:** every rule that needs local time takes a `Clock`. Tests use a fixed clock. Rules ignore resets, limits and transactions that belong to other budgets or categories.

**Never:**
- No penalty carry or carry-aware max HP (Story 2.3), and no survival, grace or streak terms (Story 2.4).
- No snapshot or provider (Story 2.5), no UI, and no persistence or schema change.
- Don't change `isCounted`, `periodContaining` or `totalsFor`; reuse them.

## I/O & Edge-Case Matrix

Calendar boundary on the 1st, IST clock, budget INR on category `food` started 2026-03-10 00:00 local.

| Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----------|--------------|---------------------------|----------------|
| Partial first period | t = 2026-03-20 | [Mar 10, Apr 1) | none |
| Calendar period | t = 2026-04-15 | [Apr 1, May 1) | none |
| Reset mid-period | reset at Apr 12; t = Apr 15 / t = Apr 5 | [Apr 12, May 1) / [Apr 1, Apr 12) | none |
| Reset exactly at t | reset at Apr 12 00:00, t = Apr 12 00:00 | [Apr 12, May 1) | none |
| Ended budget | endedAt Apr 20; t = Apr 15 / t = Apr 20 / t = Mar 1 | [Apr 1, Apr 20) / null / null | none |
| Limit change mid-period | limits 8000 @ Mar 10, 5000 @ Apr 12 | the April period → 5000; the March period → 8000 | none |
| Debits and credit | debits 3000 + 2000, credit 1000 in period | netSpend 4000 | none |
| Credit larger than debits | debit 1000, credit 5000 | netSpend 0 (floored) | none |
| USD with INR converted | USD 10 with converted INR 830 | contributes INR 830; needsRate false | none |
| USD without converted | USD 10, no converted | contributes 0; needsRate true | none |
| Not counted | review or ignored row in period | contributes 0 | none |
| Outside period or category | occurredAt == period.end, or another category | contributes 0 | none |
| Debt HP | maxHp 5000, netSpend 6200 | hp −1200 | none |
| hpRatio | (3200, 8000) / (−12000, 8000) / (−1, 0) / (0, 0) | 0.4 / −1 / −1 / 0 | currency mismatch → `CurrencyMismatchError` |

</intent-contract>

## Code Map

- `lib/domain/budget/model/budget.dart`, `budget_limit.dart`, `budget_reset.dart` -- Story 2.1 models. `Budget{id, categoryId, currency, carryPenalty, startedAt, endedAt?, isActive}`, `BudgetLimit{budgetId, Money limit, effectiveFrom}` (its constructor also requires `budgetCurrency`), `BudgetReset{budgetId, at}`.
- `lib/data/repositories/budget_repository.dart` -- read-only context. `watchLimits` is ordered `(effectiveFrom, rowid)` and `watchResets` is ordered `(at, rowid)`. Rules must not depend on input order except for the limit tie-break.
- `lib/domain/time/rules/calendar_boundaries.dart` -- reuse `periodContaining(utcMs, periodStartDay, clock) → TimeRange`, which already clamps the start day and handles DST.
- `lib/domain/time/model/time_range.dart` -- `TimeRange(startUtcMs, endUtcMs)`, half-open, with `contains`. Use it as the period type.
- `lib/domain/ledger/rules/counted.dart` -- reuse `isCounted`.
- `lib/domain/ledger/model/transaction.dart` -- `amount`, `converted?` (never in the same currency as `amount`), `direction`, `categoryId`, `occurredAt`, `status`.
- `lib/domain/ledger/rules/totals.dart` -- pattern for looping over the ledger. Note that totals use `amount` only, while `netSpend` uses the currency-matching amount.
- `lib/domain/money/model/money.dart` -- `+`, `-` and comparison throw `CurrencyMismatchError` across currencies.
- `test/support/fixed_clock.dart` -- `FixedClock`, `ist`, `localMs(offset, y, m, d)`. `test/domain/time/calendar_boundaries_test.dart` shows the style.

## Tasks & Acceptance

**Execution:**
- `lib/domain/budget/rules/budget_period.dart` -- `TimeRange? budgetPeriodAt(Budget budget, Iterable<BudgetReset> resets, int utcMs, {required int periodStartDay, required Clock clock})`, following the Always rule. It filters resets by `budgetId`.
- `lib/domain/budget/rules/period_limit.dart` -- `Money? periodLimit(Budget budget, Iterable<BudgetLimit> limits, TimeRange period)`. It returns null when no version for this budget has `effectiveFrom < period.end`.
- `lib/domain/budget/rules/net_spend.dart` -- `Money? countedAmount(Transaction t, Budget budget)`, `bool needsRate(Transaction t, Budget budget)` and `Money netSpend(Budget budget, TimeRange period, Iterable<Transaction> ledger)`.
- `lib/domain/budget/rules/hp.dart` -- `Money hp(Money maxHp, Money netSpend)`.
- `lib/domain/budget/rules/hp_ratio.dart` -- `double hpRatio(Money hp, Money maxHp)`. It throws `CurrencyMismatchError` when the currencies differ.
- `test/domain/budget/budget_period_test.dart`, `period_limit_test.dart`, `net_spend_test.dart` and `hp_test.dart` (covering `hp` and `hpRatio`) -- every matrix row, using `FixedClock` in IST. Also test a period start day of 31 in February, a reset belonging to another budget being ignored, and two limit versions at the same `effectiveFrom` resolving to the later one in the input.

**Acceptance Criteria:**
- Given the new files, when `test/architecture_test.dart` runs, then no file under `lib/domain/budget/rules/` imports anything outside `lib/domain/` and the Dart SDK.
- Given the change, when `flutter analyze` and `flutter test` run, then there are zero issues and all tests pass.

## Spec Change Log

## Review Triage Log

### 2026-10-19 — Review pass
- verdicts: 24 findings — high 0, medium 2, low 16, false 6, maybe-false 0
- findings:
  - `[low]` `[reject]` blind: `budgetPeriodAt` returns only a TimeRange, without what opened or closed the period — There's no harm yet. Stories 2.3 and 2.4 can tell a reset or boundary edge by comparing the range ends with resets and `periodContaining`, and Story 2.4 owns the terms.
  - `[medium]` `[defer]` blind: the period-end rule contradicts AD-6 as written, and the spine wasn't updated — Deferred: the spine needs a planning amendment (correct-course). The code follows the spec's Design Notes and epic lines 161, 166 and 181.
  - `[low]` `[reject]` blind: `netSpend`'s running sum can overflow depending on row order — This needs totals near 9.2e18 minor units, which a real user can't reach. The fix only moves where the overflow happens.
  - `[low]` `[patch]` blind: `budgetPeriodAt` skips the `periodStartDay` check on the early return — Patched: the day is validated first, and a test was added.
  - `[low]` `[reject]` blind: `periodLimit` doesn't check the limit's currency against the budget's — Every write path builds `BudgetLimit` with the budget's currency (Story 2.1), so a mismatched version can't reach this rule.
  - `[low]` `[reject]` blind: `hpRatio`'s negative-`maxHp` branch is untested — Story 2.3 floors `maxHp` at 0, so this can't be reached, and the doc already says "not above 0".
  - `[false]` `[reject]` blind: the upper clamp to 1 is untested — `hp = maxHp - netSpend` with `netSpend >= 0`, so `hp <= maxHp` and the ratio never goes above 1.
  - `[low]` `[reject]` blind: `hp` overflow is untested — This is `Money.-`'s own tested overflow, and it's unreachable in practice.
  - `[low]` `[reject]` blind: missing edge tests for resets and boundaries, and for DST — `max` and `min` over the candidates already handle a reset exactly at a boundary or at `startedAt`. DST is covered by `periodContaining`'s own tests.
  - `[low]` `[reject]` blind: credit-direction filters are untested — Debits and credits share the same filter code path, which the debit tests cover.
  - `[low]` `[patch]` blind: no test where a limit change and a reset happen at the same instant — Patched together with the intent finding (d): added `rules_chain_test.dart`.
  - `[low]` `[reject]` blind: test hygiene (a shared id counter, `origin` derived from `status`) — No failure is possible now, and the fixture is local to one file.
  - `[low]` `[patch]` edge: the `periodStartDay` validation is skipped — Same patch as the blind finding.
  - `[low]` `[reject]` edge: `periodLimit` currency guard — Same as the blind finding.
  - `[low]` `[reject]` edge: `netSpend` overflow depends on order — Same as the blind finding.
  - `[false]` `[reject]` edge: `hpRatio` gives 0 for a positive HP when `maxHp` is 0 or less — `hp <= maxHp` always holds, so `hp > 0` with `maxHp <= 0` can't happen.
  - `[false]` `[reject]` edge: only one rule takes a Clock — The Always section says every rule *that needs local time* takes a Clock. The others need none.
  - `[low]` `[patch]` verification-gap: the `periodLimit` tests never use out-of-order input — Patched: added the `[5000@Apr12, 8000@Mar10]` case, which expects 5000.
  - `[low]` `[patch]` verification-gap: no test of a credit before the debits it offsets — Patched: `[credit 1000, debit 3000]` gives 2000.
  - `[medium]` `[defer]` intent (a): the period end diverges from AD-6 — Grouped with the blind spine finding (deferred).
  - `[false]` `[reject]` intent (b): `netSpend` takes three arguments where AD-5 shows two — AD-5 writes it as math notation, and the ledger has to be passed to a pure function. The behaviour is the same.
  - `[false]` `[reject]` intent (c): the clock wording — Same refutation as the edge clock claim.
  - `[low]` `[patch]` intent (d): no test chains the rules — Patched: `rules_chain_test.dart` chains `budgetPeriodAt`, `periodLimit`, `netSpend`, `hp` and `hpRatio`, with a limit change and a reset at the same instant.
  - `[false]` `[reject]` intent (e): no proof of the process steps — `flutter analyze` (no issues) and `flutter test` (622 passed) were run, and the commit is made at finalize.

## Design Notes

**A period also ends at the next reset.** AD-6 lists only the next boundary and `endedAt` as ends. However, a reset starts a new period, and the epic's Story 2.4 talks about "the period it closes was ended by a reset" (epic lines 161, 166, 181). Without the next reset as an end, the period before a reset would overlap the one after it and count the same spends twice. So the end is the earliest of {next boundary, next reset, `endedAt`}.

**Clock set back (deferred from Story 2.1).** Limit resolution keys on `effectiveFrom`, as AD-6 states ("latest version with `effectiveFrom < period.end`"). A limit saved after the device clock was moved back therefore applies by its recorded timestamp. This is accepted v1 behavior, consistent with recording `occurredAt` and `createdAt` from the same clock.

**Signatures stay small.** Rules take the specific inputs, not a snapshot. Story 2.5's snapshot calls them, and Story 2.3 builds `maxHp` on top of `periodLimit`, `budgetPeriodAt` and `netSpend`.

## Verification

**Commands:**
- `flutter analyze` -- expected: No issues found
- `flutter test` -- expected: all tests pass. Put Flutter's `bin` first on PATH, because a WinGet Dart SDK breaks `release_tag_test.dart`.

## Auto Run Result

Status: done

**Summary:** This adds the pure budget rules in `lib/domain/budget/rules/`:
- `budgetPeriodAt` finds the budget period that contains an instant. It starts at the latest of the last calendar boundary, the last reset and `startedAt`. It ends at the earliest of the next boundary, the next reset and `endedAt`. It is null outside the budget's life.
- `periodLimit` returns the version with the greatest `effectiveFrom` before the period's end. A tie goes to the later input.
- `countedAmount` and `needsRate` decide whether a transaction counts toward the budget, by currency only.
- `netSpend` adds counted debits and subtracts counted credits in the budget's category and period, floored at 0.
- `hp` and `hpRatio` work as AD-7 defines them.

No changes to state, UI or the schema.

**Files changed:**
- `lib/domain/budget/rules/budget_period.dart` -- the period containing an instant.
- `lib/domain/budget/rules/period_limit.dart` -- the limit that applies to a period.
- `lib/domain/budget/rules/net_spend.dart` -- `countedAmount`, `needsRate` and `netSpend`.
- `lib/domain/budget/rules/hp.dart` -- HP is max HP minus net spend.
- `lib/domain/budget/rules/hp_ratio.dart` -- the only HP ratio.
- `test/domain/budget/budget_period_test.dart`, `period_limit_test.dart`, `net_spend_test.dart`, `hp_test.dart` and `rules_chain_test.dart` -- cover every matrix row and the rules working together.

**Review findings:**
- 24 findings in total.
- 6 were patched (all low): checking `periodStartDay` first, an out-of-order limit test, a credit-first test, and a test that chains the rules with a limit change and a reset at the same instant.
- 1 entry was deferred (medium): amend AD-6 in the spine to add "next reset" to the period end.
- 6 were false and 11 low ones were rejected. The reasons are in the Review Triage Log.

**Follow-up review recommendation:** false. Every patched entry was low: 6 low, 0 medium and 0 high.

**Verification:** `flutter analyze` found no issues. `flutter test` passed all 622 tests, with Flutter's `bin` first on PATH.

**Residual risks:**
- The spine's AD-6 text is out of date until it is amended (deferred).
- `periodLimit`'s tie-break depends on callers passing limits in `(effectiveFrom, rowid)` order.
- A limit saved after the device clock was set back applies by its recorded timestamp. This is the accepted v1 behaviour (see Design Notes).
