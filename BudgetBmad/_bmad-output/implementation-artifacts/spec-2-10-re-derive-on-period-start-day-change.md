---
title: 'Story 2.10: Re-derive on period start day change'
type: 'feature'
created: '2026-10-20'
status: 'done'
route: 'oneshot'
baseline_commit: '5a94e7095a8f67a7bc7f66a1653e8c10babcc789'
review_loop_iteration: 0
context:
  - '{project-root}/_bmad-output/implementation-artifacts/epic-2-context.md'
---

<frozen-after-approval reason="human-owned intent — do not modify unless human renegotiates">

## Intent

**Problem:** FR38 needs every bar, past period, carried amount, `periodStreak` and Home total to follow a new `periodStartDay` on the next render, while the change writes only `settings`. The wiring already exists from Stories 1.13, 2.5 and 2.8:
- `gameSnapshotProvider` watches `settingsProvider`.
- `clockTickProvider` rebuilds and reschedules on `periodStartDay`.
- Every derived view reads `snapshot.settings.periodStartDay`.
- `periodTotalsProvider` watches it too.

What's missing is the epic's end-to-end proof: an integration test with hand-calculated values, plus a database check that nothing else is rewritten.

**Approach:** Add tests only. Change production code only if a test exposes a real defect, and record any such fix in the Implementation Notes.
- **Integration test:** a state-level test against the in-memory drift DB with a fixed clock. It changes `periodStartDay` from 1 to 15 and back to 1, and asserts the recomputed periods, HP, max HP, carry, past periods with their statuses, `periodStreak` and Home totals against hand-calculated values.
- **Write check:** it also asserts that the change emits drift table updates for `settings` only, and that every budget, limit, reset and transaction row is unchanged.
- **Widget test:** it shows that the Budgets tab card and Budget detail re-render with the new values after the change.

</frozen-after-approval>

## Implementation Notes

**Scenario (hand-calculated).** Time zone IST; now is 2026-10-16 09:00. The Food INR budget is created at 2026-07-01 08:00 with a ₹8,000 limit and carry on, and it never gets a reset or a limit change. Every debit is a counted Food INR row, with `createdAt` equal to `occurredAt`:

| Debit | Jul 20 | Aug 10 | Aug 25 | Sep 20 | Oct 12 | Oct 15 12:00 |
|---|---|---|---|---|---|---|
| Amount | ₹2,000 | ₹4,500 | ₹4,500 | ₹3,000 | ₹6,000 | ₹500 |

**`periodStartDay` 1.** The current period is Oct 1 – Nov 1: max HP ₹8,000, carried ₹0, net ₹6,500, HP ₹1,500.

Past periods, newest first:

| Period | Max HP | Net | HP | Status |
|---|---|---|---|---|
| Sep 1 – Oct 1 | ₹7,000 | ₹3,000 | ₹4,000 | survived |
| Aug 1 – Sep 1 | ₹8,000 | ₹9,000 | −₹1,000 | debt |
| Jul 1 08:00 – Aug 1 | ₹8,000 | ₹2,000 | ₹6,000 | partial |

`periodStreak` is 1. Home period debits total ₹6,500.

**`periodStartDay` 15.** The current period is Oct 15 – Nov 15: carried ₹1,000, max HP ₹7,000, net ₹500, HP ₹6,500.

Past periods:

| Period | Max HP | Net | HP | Status |
|---|---|---|---|---|
| Sep 15 – Oct 15 | ₹8,000 | ₹9,000 | −₹1,000 | in grace (grace ends Oct 18) |
| Aug 15 – Sep 15 | ₹8,000 | ₹4,500 | ₹3,500 | survived |
| Jul 15 – Aug 15 | ₹8,000 | ₹6,500 | ₹1,500 | survived |
| Jul 1 08:00 – Jul 15 | ₹8,000 | ₹0 | ₹8,000 | partial |

`periodStreak` is 2. Home period debits total ₹500.

Switching back to 1 restores the day-1 values exactly.

**Decisions.**
- **Comparing rows:** compare full row data classes for `budgets`, `budget_limits`, `budget_resets`, `transactions` and `categories` before and after.
- **Watching writes:** listen to `db.tableUpdates()` across the change and expect only `settings`.
- **Settings rows:** `SettingsRepository.save` upserts every key, so "only the settings row changed" means the `settings` rows' values differ only in `periodStartDay`.
- **Widget test setup:** it uses `stillClockTickOverride()`. The snapshot still re-emits through its `settingsProvider` watch.
- **Already covered:** the Settings UI → notifier path is covered by `settings_screen_test.dart`, Home totals rendering by `home_totals_test.dart:283`, and tick rescheduling by `clock_tick_test.dart:291`. They aren't duplicated.

**Files planned:**
- `test/state/period_start_day_rederive_test.dart` (new): the integration test.
- `test/ui/screens/period_start_day_rerender_test.dart` (new): the Budgets card and Budget detail re-render.

**Outcome:**
- **No production change needed:** every hand-calculated assertion passed against baseline `5a94e70` with `lib/` untouched. The wiring from 1.13, 2.5 and 2.8 already satisfies FR38.
- **Surprise:** the in-memory test DB has no `settings` rows until something saves them. The integration test therefore saves `AppSettings()` first, as an onboarded install would have them.
- **Tables compared:** the row comparison covers every table except `settings`: `budgets`, `budget_limits`, `budget_resets`, `transactions`, `categories`, `sender_rules` and `award_unlocks`. The 15 → 1 return is checked as well.
- **Test helper:** `first()` skips reloading values, so `periodTotalsProvider`'s rebuild never hands back the previous period's totals.
- **Sprint status:** `sprint-status.yaml` is not touched on this branch. By repo convention (see 2.9's triage), sprint status changes go in a separate commit on `main`.

**Verification:**
- `flutter analyze`: no issues.
- `flutter test`: all 900 pass.
- One full run failed `budget_views_benchmark_test` (the 50 ms budget). Run alone, it has a median of about 24 ms, three times out of three, and a full re-run passed. The failure is load-dependent timing, and this story doesn't touch the derivation code.

## Review Triage Log

### 2026-10-20 — Blind Hunter (12 findings)
- `[low]` `[patch]` The row snapshot skips `sender_rules` and `award_unlocks`. Added both. The `tableUpdates` check already covered them.
- `[false]` `[patch]` `first()` could return a stale view after the switch. `budgetViewsProvider` and `budgetDetailProvider` are synchronous `Provider`s, recomputed against the new settings before any listener fires, so stale data can't be reached. The only provider that does reload with previous data is `periodTotalsProvider` (a `StreamProvider`). The next finding's fix (skip reloading values) makes this robust anyway.
- `[low]` `[patch]` `totalsFor` timed out instead of failing with the actual values. It now waits for a settled value, then asserts.
- `[low]` `[reject]` No credit row. Credit bucketing and the zero floor are unit-tested in `totals_test` and `net_spend`. Re-derivation is the same code path for credits and debits.
- `[low]` `[reject]` Month-end clamping (days 29–31) isn't covered. `calendar_boundaries_test` covers clamping. The epic AC names 1 → 15.
- `[low]` `[patch]` The write check covered one direction only. The 15 → 1 return now asserts `settings`-only updates, unchanged rows and identical settings rows.
- `[low]` `[reject]` The streak after grace ends isn't tested. Grace and finality are covered by 2.4's `terms_test`. Carry during grace is by design: AD-7 carry is live and doesn't wait for finality.
- `[low]` `[reject]` Past-period max HP isn't asserted directly. `PastPeriod` has no max-HP field. HP plus net spend pins it (max HP = HP + net), so a carry error changes the asserted HP.
- `[low]` `[patch]` The widget test skipped the card's 15 → 1 re-render. Added. Past-row amounts were left out: the meta shows spend, not HP, so it wouldn't catch carry errors either.
- `[low]` `[reject]` The scenario setup is duplicated across two files. Each test file in this repo owns its own harness (see 2.8 and 2.9). The spec's Implementation Notes hold the single source of the scenario.
- `[low]` `[patch]` The spec's bookkeeping was unfinished. Status is now done, and the outcome above records that no production change was needed. Sprint status stays out of the branch by convention.
- `[low]` `[patch]` The lambda name `p.period` was confusing. Renamed to `item.period`.
