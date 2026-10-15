---
review-of: ARCHITECTURE-SPINE.md (BudgetMane, 2026-10-15)
lens: adversarial — two compliant units, one level down, that still build incompatibly
reviewer: adversary
date: 2026-10-15
---

# Adversarial review — BudgetMane architecture spine

## Verdict

The spine is strong where it is explicit: derived game state (AD-2), Money (AD-4), damage rules (AD-5), live carry (AD-7) and the SMS split (AD-9). Its holes sit between entities. It never says which currency a conversion is in, what a budget's lifecycle is, who triggers award evaluation, how a write that spans two repositories works, or what the game's base terms ("day under budget", "days logged", streak) mean. Each of these lets two agents follow the spine exactly and still ship units that disagree. **Not ready to bind. Close holes H1–H6 first. H7–H10 are cheap and worth doing now.**

Severity: **High** means it will almost certainly happen with independent agents and corrupts money or game state. **Med** means it is likely and visible to users. **Low** means it is real but cheap to fix later.

---

## H1 — `convertedAmountMinor` has no currency (High)

**Unit A: Transaction entry / edit (epic "Ledger").** It stores `convertedAmountMinor` in the user's "home currency", because AD-4 doesn't say the target currency, and "convert to my home currency" is the natural reading for a form.
**Unit B: Health bars (epic "Budgets").** It reads `convertedAmountMinor` as if it were in the budget's currency, because AD-4 says "counts toward a budget only through its own stored `convertedAmountMinor`".

**Clash.** A budget in INR and a home currency of USD (or the other way round) produce damage that is off by the FX rate. A third route breaks it as well. The transaction is recategorised into a category whose budget has another currency, or the budget's currency is edited. The stored converted amount is then silently in the wrong currency, and nothing throws, because it is a bare int. That breaks AD-4's own rule against bare ints.

**Proposed rule (amend AD-4).**
> A transaction stores `amount: Money` and an optional `converted: Money?`, a full `Money` with its own currency. It is never a bare `convertedAmountMinor`. A transaction's damage to budget *B* is `amount` if `amount.currency == B.currency`, else `converted` if `converted.currency == B.currency`, else 0 with `needsRate = true`. `needsRate` is derived from this rule and never stored. A budget's currency is immutable after creation. To change it, end the budget and start a new one (see H2).

---

## H2 — Budget lifecycle is undefined: creation start, deletion, category change, "active" (High)

**Unit A: Budget settings screen.** "Delete budget" hard-deletes the `Budget` row and cascades `budget_limits` and `budget_resets`. "Move budget to another category" updates `Budget.categoryId`. Both are single-table writes by the owning `BudgetRepository`, so AD-3 is satisfied.
**Unit B: Game / history (epic "Progress").** It builds periods per budget from creation onward and counts survived periods for XP and streaks (AD-8).

**Clash.**
- Hard delete removes periods from the `GameSnapshot`. XP and level drop (allowed by AD-8), and streaks break, while the awards earned from those periods stay. Deleting a failing budget becomes a way to clean up streaks.
- Changing `categoryId` rewrites every past period of that budget against a different set of spends, so history and carry change retroactively.
- "A category has at most one active budget" (AD-5) uses "active" without defining it. Unit A may soft-delete with `archivedAt`, while Unit B treats every `Budget` row as active, giving two bars on one category.
- AD-6 doesn't say whether a budget's first period starts at `createdAt` or at the calendar boundary before it. Unit A shows a full-month bar that includes spends from earlier in the month. Unit B treats the first period as partial from `createdAt`, so a budget created on the 29th "survives" a 2-day month for free XP.

**Proposed rule (new AD-6a "Budget lifecycle").**
> `Budget{id, categoryId, currency, carryPenalty, startedAt, endedAt?}`. `categoryId` and `currency` are immutable. A budget is *active* iff `endedAt == null`. A partial unique index on `(categoryId) WHERE endedAt IS NULL` enforces one active budget per category. "Delete" sets `endedAt = now`. Budgets are never hard-deleted. The ended budget's periods stay in the snapshot up to `endedAt`, and a period cut short by `endedAt` is not survived. The first period is `[startedAt, next boundary)`, and spends before `startedAt` never count. A first period shorter than N local days (catalog constant) is not eligible as survived.

---

## H3 — Deleting an SMS-imported transaction resurrects it (High)

**Unit A: Ledger "delete transaction".** It hard-deletes the row through `TransactionRepository.delete`. That is the owning repository (AD-3) and it is derived-state safe (AD-2).
**Unit B: SMS sync.** It re-reads the inbox with `sinceMs` set to the last full scan or the permission-grant time, and calls `importSms`, which is idempotent on `sourceHash` (AD-9).

**Clash.** The hash row is gone, so the next sync imports the "deleted" spend again. The bar drains again, and the user sees the transaction come back. Unit A can't fix this alone without breaking idempotency.

**Proposed rule (amend AD-9 import bullet).**
> A transaction with a `sourceHash` is never hard-deleted. A user "delete" sets `status = ignored` and keeps the row and hash as a tombstone. Only `sourceHash == null` (manual) rows may be hard-deleted. Editing an imported row never changes `sourceHash`, `rawBody` or `sender`.

---

## H4 — Who triggers `AwardEvaluator`, over what snapshot, and when time passes (High)

**Unit A: Transaction notifier.** It calls `AwardEvaluator` after every write, as AD-3 says, and passes the snapshot it already has in memory (current period only, its own query).
**Unit B: Settings notifier, `periodStartDay` change.** It writes a setting and doesn't call the evaluator, because AD-3 only says "the notifier … triggers". Its author treats a setting as unrelated to awards.
**Unit C (implicit): time.** A month boundary passes while the app stays open. No write happens and no app start happens, so "survived a month" never unlocks until the next unrelated write.

**Clash.** Award eligibility depends on which notifier's author remembered the hook, and on each one's hand-built snapshot. Some include `review` rows, some only the current period. The spine defines a `GameSnapshot` but not who builds it. Two game screens can show different XP if each builds its own.

**Proposed rule (amend AD-3 and AD-8).**
> There is exactly one `gameSnapshotProvider` in `state/`. It is built from repository watch streams plus a `clockTickProvider` that emits at every local midnight and at every period boundary. Every game rule, game screen and the `AwardEvaluator` consume only it. `AwardEvaluator` is a single `state/` listener on `gameSnapshotProvider`, and notifiers never call it. It evaluates on every new snapshot, debounced, and at app start, and it is the only caller of `AwardRepository.unlock`.

---

## H5 — Backup import vs. the sticky-unlock invariant and the live evaluator (High)

**Unit A: `BackupService.import`.** It replaces the DB file (AD-11), "including award unlocks".
**Unit B: `AwardEvaluator` and `AwardRepository`.** Award unlocks are "never deleted or revoked" (AD-8). `AwardRepository` is their only writer (AD-3).

**Clash.**
- AD-3 gives every table one owner, and `BackupService` then writes all of them. AD-8 says unlocks are never deleted, and import deletes them. Both rules are broken by design, and nothing says which wins.
- In practice the evaluator, now a stream listener (H4), fires on the old DB's last snapshot while the file is being swapped. It writes an `AwardUnlock` into the new DB that the backup never had, or it crashes on a closed connection.
- Providers holding in-memory memos (AD-2) keep showing the old HP.

**Proposed rule (amend AD-11 Import).**
> Import is the single declared exception to AD-3 and to AD-8's "never deleted". It runs as: suspend `AwardEvaluator` → close drift → validate manifest → swap file → open + migrate → invalidate the root `ProviderScope` (all memos) → resume evaluator, which evaluates once over the imported ledger. Unlocks that are only on the current device are discarded. Import is a "restore", not a "merge", and the UI says so.

---

## H6 — "Day under budget", "days logged" and streaks are named but undefined, and can be farmed with backdated entries (High)

**Unit A: Streak feature.** "Day under budget" means every active budget has `hp ≥ 0` at the end of that local day. "Days logged" means local days whose `occurredAt` has at least one counted transaction.
**Unit B: Awards feature.** "Day under budget" means daily spend ≤ `limit / daysInPeriod` (a pace rule), per budget. A streak is consecutive *survived periods*, and a reset-terminated period is skipped rather than breaking the streak.

**Clash.** The two units use the same words in AD-8 and compute different numbers. "Days logged" keyed on `occurredAt` can be farmed. A user can backfill 30 old transactions in one sitting and get a 30-day logging streak and its sticky award. AD-8 forbids reset-farming, and backfill-farming is the same exploit. AD-8 says "reset-terminated periods never count". It doesn't say whether they *break* a streak or are *skipped*, and skipping is a farming route.

**Proposed rule (amend AD-8, add a "Game terms" bullet).**
> The following are defined once in `domain/game/terms.dart` and nowhere else.
> - *dayUnderBudget(budget, localDate)* means `hp ≥ 0` at local end of day for that budget.
> - *perfectDay* means dayUnderBudget for every budget active that day.
> - *dayLogged(localDate)* means at least one counted transaction whose **`createdAt`** (stored, UTC ms) falls on that local date. `occurredAt` never feeds logging streaks.
> - *periodStreak* is the count of consecutive survived periods of a budget. A reset-terminated or `endedAt`-terminated period **breaks** it.
>
> `Transaction` gains `createdAt`, and `GameSnapshot` carries it.

---

## H7 — A write that spans two owning repositories has nowhere to live (Med)

**Unit A: Category management, "archive category and move its transactions to X".** It needs `CategoryRepository` (archive) and `TransactionRepository` (recategorise). AD-3 says multi-table writes run "inside the owning repository", but no single repository owns both tables.
**Unit B: Review queue, "approve + always map this sender to Food".** It touches `TransactionRepository` and `SenderRepository`.

**Clash.** Each agent resolves it differently. One adds a `CategoryRepository.archiveAndMove` that writes `transactions`, which breaks single-writer. Another makes two sequential notifier calls with no transaction, so a crash between them leaves half-applied state, and the snapshot stream fires twice with an inconsistent middle state that the evaluator (H4) can act on.

**Proposed rule (amend AD-3).**
> Repository write methods accept an optional drift transaction executor. A cross-owner use case is a single `state/` command that opens one `db.transaction` and calls each owning repository's method inside it. Repositories never write another owner's table.

---

## H8 — Settings have one writer but no shape (Med)

**Unit A: Settings screen.** It writes `periodStartDay` as the string `"1"` under key `period_start_day`.
**Unit B: Period math provider.** It reads key `periodStartDay` as an int. Each later feature (theme, home currency, notifications, SMS sinceMs) adds its own keys ad hoc.

**Clash.** Key spelling and value typing drift between agents. A typo silently falls back to the default, so period boundaries shift. Backup carries the drift with it.

**Proposed rule (amend Conventions / SettingsRepository).**
> Settings are a typed `AppSettings` value object in `domain/settings/`. Every key is a field with a default and a codec. The table is `settings(key TEXT PK, valueJson TEXT)`. Only `SettingsRepository` maps between them, and features add a setting only by adding a field to `AppSettings`. `settingsProvider` exposes `AppSettings`, never raw keys.

---

## H9 — Reset timestamp and limit-edit semantics leave a backdating route (Low/Med)

**Unit A: Reset button.** It inserts `BudgetReset(at: now)`.
**Unit B: Budget history editor.** It lets the user "reset from the 10th" with a past `at`, which AD-6 doesn't forbid. It also inserts a `BudgetLimit` with a past `effectiveFrom` to "fix last month's limit", which AD-6 does allow.

**Clash.** A backdated reset or limit can turn an overspent closed period into a survived one after the fact. Sticky awards (AD-8) then lock in the result. The two units disagree on whether history is editable.

**Proposed rule (amend AD-6).**
> `BudgetReset.at` is always the commit time (`Clock.now`) and can't be entered by the user. `BudgetLimit.effectiveFrom` is `max(now, currentPeriod.start)`. A limit edit applies to the current period onward, never to a closed period. (Ledger edits to closed periods stay allowed, per AD-7.)

---

## H10 — Cross-budget aggregates throw or get invented per screen (Low)

**Unit A: Dashboard "total spent this month".** It sums `Money` across budgets and throws (AD-4) as soon as two currencies exist. Its author "fixes" this by summing `amountMinor`.
**Unit B: Character HP (deferred) / overall health ring.** It averages `hp/maxHp` unweighted.

**Proposed rule (amend AD-4).**
> Cross-budget aggregates are either per-currency lists of `Money` or the single domain function `overallHealth(snapshot)`, defined as the mean of `clamp(hp/maxHp, -1, 1)` over active budgets. No other cross-budget number exists.

---

## Checked and found adequately closed

- Recategorising a transaction moves damage between budgets: AD-2 and AD-5 derive this correctly.
- A transaction edit that moves `occurredAt` across periods is handled by live recompute (AD-2, AD-7).
- Double counting from review→auto approval is not possible, because status is the only gate (AD-5).
- SMS parsing location is pinned by AD-9.
- Schema drift is covered by AD-12.

Nits, not worth an AD:
- The clamp of `periodStartDay` to the month's last day yields boundaries such as Jan 31 → Feb 28 → Mar 31. Spell it out in a test, not an AD.
- DST at local midnight. Covered by the single `clock.dart`.
