---
id: SPEC-health-bar-refresh
companions:
  - brownfield.md
  - ../spec-budgetmane/SPEC.md
  - ../../planning-artifacts/architecture/architecture-BudgetMane-2026-10-15/ARCHITECTURE-SPINE.md
sources: []
---

> **Canonical contract.** This SPEC and the files in `companions:` are the complete, preservation-validated contract for what to build, test, and validate. Source documents listed in frontmatter are for traceability — consult them only if you need narrative rationale or prose color this contract intentionally omits.

# Health bars react after a reset or a new budget

## Why

This is a bug to fix. After a user resets a budget or creates a new one, the bars ignore transactions they add in the same session. A reset bar stays frozen, and a new budget has no bar and is missing from the Budgets page. Both stay that way until local midnight, an app resume or a device time change. The game's main feedback loop, where spending moves the bar, looks broken at the moment users are paying the most attention. The cause is that the snapshot's "now" lags behind the time stamped on each budget write (see `brownfield.md`).

## Capabilities

- **CAP-1**
  - **intent:** After a reset, transactions in the new period move that budget's bar straight away.
  - **success:** With a fixed clock, a reset at T and then a debit at T+1 minute in the same session (no resume, no midnight) lowers the bar by that amount. Editing or deleting the debit changes the bar back the same way.
- **CAP-2**
  - **intent:** A budget created during a session gets its bar at once, and the bar reacts to transactions added right after.
  - **success:** With a fixed clock, creating a budget at T, after the last tick, shows its card at full HP on Home and in the Budgets screen list (`budgetCardsProvider`), and removes its category from the picker. A debit at T+1 minute lowers that bar. Neither step needs a resume or midnight.
- **CAP-3**
  - **intent:** Overall health, budget detail, XP, streaks, award evaluation and Insights use the same corrected "now" as the bars, so no two surfaces disagree.
  - **success:** In the CAP-1 and CAP-2 scenarios, Home's overall percent and the budget detail screen match the card, and the award evaluator sees the same snapshot. Insights Month covers the period after a reset, and the debit is in its total.

## Constraints

- AD-8: `gameSnapshotProvider` remains the only builder of the snapshot and of its "now". No provider or widget reads the clock separately for budget values, and Insights no longer reads `clockTickProvider` directly.
- AD-2: the corrected "now" is never persisted.
- `domain/` stays clock-free. Rules take "now" as an argument, and tests drive time through an injected fixed `Clock`.
- The snapshot's "now" never moves backwards. The same rows and the same clock always give the same values.
- No polling timer that ticks more than once a day. On an offline Android app it costs battery for nothing, so the fix reacts to writes, not to time passing.

## Non-goals

- Counting transactions dated before a budget's `startedAt`. AD-6 excludes them by design.
- Back-dated resets, or any change to the AD-6 period rules or the AD-8 grace rules.
- Changing how limit updates or budget endings apply. Neither path has this bug.

## Success signal

- In the running app, reset a budget or create one, add a debit at once, and the bar drops before you leave the screen. Provider tests that use a fixed clock past the last tick show the same for CAP-1 to CAP-3, and `flutter analyze` and `flutter test` pass.

## Assumptions

- Transaction writes need no change to the tick, because `occurredAt` is never after the real "now" and a period already runs to its calendar boundary.
