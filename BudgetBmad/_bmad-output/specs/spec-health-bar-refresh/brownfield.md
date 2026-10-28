# Brownfield notes: stale snapshot "now"

## Root cause

- [game_snapshot_provider.dart](../../../../lib/state/game_snapshot_provider.dart) sets `nowUtcMs = ref.watch(clockTickProvider)` and derives `periods[budget.id] = budgetPeriodAt(..., nowUtcMs)`.
- [clock_tick_provider.dart](../../../../lib/state/clock_tick_provider.dart) moves only at local midnight, on app resume and on `timeChangeProvider` events.
- [budget_repository.dart](../../../../lib/data/repositories/budget_repository.dart) stamps `startedAt`, `effectiveFrom`, `BudgetReset.at` and `endedAt` with the real `_clock.nowUtcMs()`, which is later than the tick.

- [insights_provider.dart](../../../../lib/state/insights/insights_provider.dart) `insightsTotalsProvider` reads `clockTickProvider` directly. Move it to the corrected "now" (CAP-3), and update its doc comment ("rolls at local midnight").

## Effect per write

| Write | Real time vs tick | Result |
|---|---|---|
| reset | `reset.at` > tick | `budgetPeriodAt` at the tick returns the old period, now ending at `reset.at`. New debits (`occurredAt` = real now) fall outside it, so the bar freezes. |
| create | `startedAt` > tick | `budgetPeriodAt` returns null, so there is no period, no card and no overall-health share. `budgetCardsProvider` ([budgets_provider.dart](../../../../lib/state/budget/budgets_provider.dart)) keeps only views with `hasPeriod`, so the Budgets screen list also leaves the new budget out. |
| limit update | `effectiveFrom` > tick | Unaffected: `periodLimit` takes versions with `effectiveFrom < period.end`. |
| end | `endedAt` > tick | Unaffected: ended budgets have no bar. |
| transaction add/edit | `occurredAt` ≤ real now | Counted, because the period runs to its calendar boundary. |

## Fix directions (pick one in the story)

- Refresh `clockTickProvider` from the budget commands after a successful create or reset. This is the smallest change, but every future budget write has to remember to do it.
- Make the snapshot's "now" `max(tick, latest startedAt / reset.at / effectiveFrom / endedAt in the snapshot)`. This follows from the data, so no command can forget it. Check that it can never jump ahead because of a skewed stored stamp.

## Tests to extend

- `test/state/game_snapshot_provider_test.dart`, `test/state/clock_tick_test.dart`, `test/state/budget/` (including `budgetCardsProvider` after a create), `test/state/insights/`: add cases where the fixed clock moves past the tick before the reset or create, then a debit is added.
