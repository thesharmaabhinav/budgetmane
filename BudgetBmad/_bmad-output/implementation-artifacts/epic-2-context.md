# Epic 2 Context: Budgets as health bars

<!-- Generated from planning artifacts. Regenerate with compile-epic-context if planning docs change. -->

## Goal

Ship `v0.2`: the user gives a category a budget in one currency and watches it as a health bar that takes damage when they spend. The epic adds versioned limits, manual reset, end, opt-in penalty carry, Budget detail with past periods, overall health on Home, a full re-derivation when the period start day changes, and the damage animation. It also lays the derived-state foundation for the game: pure HP/carry/ratio rules, the period game terms (survived, grace, `periodStreak`) and the single `gameSnapshotProvider`. Stories 2.1–2.5 are domain/repository/snapshot work ending at the **🚦 Game-open milestone**, which unblocks Epic 4 and Epic 5's overall-health story. Stories 2.6–2.11 are UI, with the damage animation deliberately last.

## Stories

- Story 2.1: Budget model and repository
- Story 2.2: Periods, net spend, and HP rules
- Story 2.3: Penalty carry and overall health rules
- Story 2.4: Period game terms
- Story 2.5: Game snapshot and clock tick (Game-open milestone)
- Story 2.6: Create a budget and see its health bar
- Story 2.7: Health on Home
- Story 2.8: Budget detail
- Story 2.9: Edit limit, reset, and end a budget
- Story 2.10: Re-derive on period start day change
- Story 2.11: Damage animation
- Story 2.12: Integration with SMS imports (conditional; not tracked here, superseded by Story 3.11 because Epic 3 merges after Epic 2)

## Requirements & Constraints

- A budget has exactly one currency and one category, both immutable. At most one active budget (`endedAt` null) per category. "Delete" means end; "move" means end plus create new. No hard delete.
- HP = max HP − net counted spend in the period; it may go negative (debt). A counted entry updates its matching-currency bar immediately.
- A transaction counts toward a budget only if its `amount` or `converted` is in the budget's currency; otherwise it deals 0 damage and is `needsRate` (derived, never stored). Review and ignored rows never count.
- Limit changes apply from now on; past periods keep their old limit. Resets happen "now" only, never back-dated. Ending keeps history and XP.
- Penalty carry is opt-in, debt-only and live: a surplus never adds HP, a reset clears carry, and ledger corrections or toggling carry update past periods too.
- Overall health is the mean `hpRatio` over active budgets only, or null when there are none. On Home a negative value shows as 0% with a "Debt" label.
- Changing `periodStartDay` re-derives every bar, past period, carry and streak on the next render, and rewrites only the `settings` row.
- Survival is judged with a 3-day grace window. A period counts toward streaks or game only once final.
- Performance: deriving every budget view from a snapshot of 10,000 transactions, 10 budgets and 3 years of history takes under 50ms on the reference device.
- Every domain rule is pure and unit-tested with a fixed `Clock`. Repository tests run against the in-memory drift DB.
- No schema change is expected (the v1 schema already has `budgets`, `budget_limits`, `budget_resets` and the partial unique index). Any fix must follow AD-12 (bump `schemaVersion`, `make-migrations`).

## Technical Decisions

- **Layers (AD-1):** all HP, max HP, carry, ratio, overall-health and term logic lives in `domain/budget/rules/` and `domain/game/rules/`. `ui/` reads only model types and state, never rules.
- **Derived, never stored (AD-2):** HP, max HP, ratio, carry, period, `periodStreak` and overall health are never persisted (no columns, cache tables or `shared_preferences`). Memoize in memory only, for example max HP per `(budgetId, period.start)` within one snapshot.
- **Ownership (AD-3):** `BudgetRepository` alone writes `budgets`, `budget_limits` and `budget_resets`. `create` inserts the budget and its first limit in one transaction. `updateLimit` inserts a new version (insert-only). `reset` inserts `BudgetReset(at = now)` only. `end` sets `endedAt`. `setCarryPenalty` updates the flag. No caller-supplied timestamps. Any call on an ended budget fails with `DataError`. The archive guard ("End its budget first.") lives in `CategoryRepository` and rejects with a `DataError`. Repositories never call each other.
- **Models:** `Budget{id, categoryId, currency, carryPenalty, startedAt, endedAt?}`, `BudgetLimit(budgetId, Money limit, effectiveFrom)` and `BudgetReset(budgetId, at)` in `domain/budget/model/`. A limit ≤ 0 or in a different currency throws a typed `DomainError`. Ties on equal timestamps are ordered by rowid.
- **Periods (AD-6):** a period starts at the latest of {last calendar boundary, last reset, `startedAt`} and ends at the earliest of {next boundary, `endedAt`}. Instants outside the budget's life have no period. A period's limit is the latest version with `effectiveFrom < period.end`. Boundaries come from `periodStartDay`, clamped to month length, in device-local time.
- **HP (AD-5):** `netSpend` = Σ counted debits − Σ counted credits with `start ≤ occurredAt < end`, using `amount` if in the budget's currency, else `converted` if it is. It is floored at 0 and reuses the shared `isCounted`.
- **Max HP and ratio (AD-7):** `maxHp(Pₙ) = max(0, limit(Pₙ) − max(0, −hp(Pₙ₋₁)))` when carry is on, else `limit(Pₙ)`. The recursion stops at the first period (from `startedAt`, possibly partial) and at any period that began with a reset. `hpRatio` in `domain/budget/rules/hp_ratio.dart` is the only ratio: `clamp(hp/maxHp, −1, 1)`, and when `maxHp == 0` it is −1 if `hp < 0`, else 0.
- **Period terms (AD-8)** live in `domain/game/rules/terms.dart`, created here and extended by Epic 4, with a header noting what Epic 4 adds:
  - **Survived:** final, started and ended on calendar boundaries (not a reset or `endedAt`), and `survivalHp ≥ 0`. `survivalHp` uses the lower of the limit at `period.start` and the resolved limit.
  - **Grace:** `graceEnd` is local 00:00 three local dates after `period.end`'s local date. Only rows with `createdAt < graceEnd` count for survival, while corrections to those rows still apply. `isFinal` is `now ≥ graceEnd`.
  - **`periodStreak`:** consecutive survived periods ending at the most recent final period. Any non-survived period, including a reset-ended one, breaks it.
- **Snapshot (AD-8):** `gameSnapshotProvider` (in `lib/state/`) is the only builder of `GameSnapshot` (`domain/game/model/`), and a test enforces this. It holds:
  - counted transactions with `createdAt`, `origin`, `status`, `occurredAt`, amounts and category
  - active and ended budgets, limits, resets and derived periods
  - `AppSettings` and `now`

  Every field is populated even where Epic 2 doesn't read it. It re-emits on drift watch streams (transactions, budgets, limits, resets, settings), on a clock tick at local midnight and every period boundary (rescheduled when `periodStartDay` changes), on app resume, and on Android time or timezone changes. Rows with `createdAt` later than `now` (clock set back) still count toward HP by `occurredAt`.
- **Game numbers:** Epic 2 grants no XP or awards. The game catalog builds on these terms later (for example `first-budget`, `period-streak-3/6/12`, `untouched` at survived `hpRatio ≥ 0.5`, `comeback`, `full-house`), so term semantics must match the catalog exactly. Game rules read `hpRatio` and counts, never absolute `Money`.

## UX & Interaction Patterns

- **Definition of done for every UI story:** reduced-motion compliance; l10n only (keys prefixed `budget*`); TalkBack labels; `Semantics` on custom widgets; color never the only signal (text band labels); layouts that hold at 200% font scale; focus order with a sheet focus trap; contrast ≥ 4.5:1.
- **Health bar:** a 14px pill filled to `max(hpRatio, 0)`, with category icon and name and "₹3,200 / ₹8,000" in `money-row`. Bands are `hp-healthy` (≥ 0.4), `hp-low` (0–0.4) and `hp-debt` (< 0).
  - **Debt:** the track is tinted `hp-debt`, a red segment grows from the left by |ratio|, and the label reads "−₹1,200 debt".
  - **Carry:** a hatched ghost segment on the right. When max HP is 0 with no spend, the bar is empty with "Carried debt covers this whole month."; the debt rendering wins if there is spend.
  - **Updates:** increases animate over 600ms ease-out, and bars jump when "Remove animations" is on.
  - **TalkBack:** "Food budget, ₹3,200 of ₹8,000 left, 40 percent, low", or "₹1,200 in debt".
  - **Colors:** `hp-*` colors only bars; `debit` colors amounts. Never swap them.
- **Budget card:** `surface-raised`, `rounded.xl`, a period label ("12 days left" as an ARB plural, or "Last day"), a Phosphor `Fire` flame with the count when `periodStreak ≥ 1`, and a carry icon when carry is on.
- **Budgets tab:** active cards, then "New budget" (disabled with "Every category already has a budget." when no category is free), then "Ended budgets", which open a read-only detail.
- **Budget sheet:**
  - **Fields:** a category picker (unarchived categories without an active budget), currency (default currency; locked after creation), a required limit > 0, and a carry toggle with "Overspending shrinks next month's bar."
  - **Validation:** inline, and the sheet stays open.
- **Home `healthCard` slot:** the overall % in `display` with a band label, then all active bars. With no budgets it shows "Give a category a health bar." and a "New budget" button. Totals and recent sections still show.
- **Budget detail:**
  - **Header:** HP in `money-hero`, period dates, streak and band label.
  - **Carry:** the carried amount with the previous period's range, and the carry toggle.
  - **Past periods:** status chips with `ink-primary` text on `surface-raised-2`: Survived (`CheckCircle`, hp-healthy), Debt (`WarningCircle`, hp-debt), Partial and In grace (neutral icon).
  - **Not counted yet:** rows that need a rate.
  - **Actions:** "Edit limit" in the app bar; Reset and End budget as bottom buttons, each with the confirmation copy given in the story. Reset never offers a date picker.
- **Needs-rate chip:** shown on any transaction row whose category has an active budget for which `needsRate` is true. It uses the `review` color with "Needs a rate to count toward your {budgetCurrency} budget."
- **Damage animation (every HP decrease from spending):**
  - **Hit steps:** the fill snaps in 120ms; an `hp-trail` holds 300ms and drains over 600ms; a floating "−₹" number in `debit` with tabular figures lasts about 1.2s; a 35% `hp-debt` flash lasts 200ms; the card shakes for 220ms (5px, decaying).
  - **Haptics:** medium per hit, heavy when HP crosses below 0. The band color changes after the trail.
  - **Combos:** hits 250ms apart, merged after the 5th. Bars play top to bottom, 400ms apart. At most two animating elements, where one hit counts as one.
  - **Off-screen and cold start:** off-screen hits play on scroll-into-view in the same session. Cold start doesn't animate (prior HP is held in memory only).
  - **Non-spend drops:** limit, carry, `periodStartDay`, rollover or currency edits play the trail only.
  - **Interruption and reduced motion:** animations are interruptible and retarget, and never block input. With reduced motion, a static "−₹" shows for 1.5s and the haptic still fires.
  - **Announcements:** TalkBack announces only user-made changes. Scan-origin changes stay silent, so each change carries an origin tag.
- **Voice:** a friendly coach ("Food took ₹450 damage."), never failure language.

## Cross-Story Dependencies

- **Rules chain:** 2.1 → 2.2 → 2.3 → 2.4 → 2.5. The rules depend on Epic 1's `Money`, time and period rules, `isCounted`, `AppSettings` and the v1 schema. Merging 2.5 opens Epic 4 (which extends `terms.dart` and the snapshot, never a second snapshot) and Epic 5's overall-health story.
- **UI dependencies:**
  - **Snapshot:** 2.6–2.11 consume 2.5's snapshot.
  - **Slots:** 2.6 registers the Budgets tab and 2.7 the Home `healthCard` slot, both through Epic 1's shell registries.
  - **2.7 → 2.8:** 2.7's bar tap opens the Budgets tab until 2.8 retargets it to Budget detail.
  - **2.8:** adds the needs-rate chip to the shared `transaction_row.dart`.
- **2.9:** touches `category_repository.dart` and the Categories screen for the archive guard.
- **2.10:** relies on the snapshot's tick rescheduling.
- **2.11:** reworks `health_bar.dart` and `budget_card.dart` from 2.6 and adds `lib/ui/animation/damage_queue.dart`.
- **SMS integration:** the SMS-import and Approve damage hits (silent for TalkBack) are delivered by Story 3.11 in Epic 3, not by 2.12.
