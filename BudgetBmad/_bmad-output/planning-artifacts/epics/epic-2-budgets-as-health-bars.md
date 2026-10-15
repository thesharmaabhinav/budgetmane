---
epic: 2
title: 'Budgets as health bars'
lane: 'Lane A'
status: final
depends_on: 'Epic 1 (complete)'
index: ../epics.md
---

# Epic 2: Budgets as health bars

The user gives a category a budget and watches it take damage: health bar with debt rendering and the damage animation, versioned limits, reset, end, penalty carry, Budget detail with past periods, overall health on Home, and period-start-day changes that re-derive everything.

**FRs covered:** FR3, FR5, FR19, FR20, FR21, FR22, FR23, FR24, FR25, FR28 (period terms), FR33, FR38
**UX-DRs covered:** 7, 8, 10, 11, 22–24, 33 (no budgets, debt, needs rate, max HP 0, boundary re-render), 35 (damage haptics), 40–41 (health bar), 45 (bars)
**Release:** `v0.2`

**Definition of done for every UI story in this epic:** UX-DR36, UX-DR38, UX-DR40, UX-DR42, UX-DR43, UX-DR44, UX-DR46, UX-DR47. l10n keys are prefixed `budget*`.

**Story order:** Stories 2.1–2.5 are domain, repository and snapshot work, ending at the **🚦 Game-open milestone** (unblocks Epic 4 and Epic 5's final story). Stories 2.6–2.11 are UI. The damage animation (2.11) is deliberately late.

---

### Story 2.1: Budget model and repository

As a developer,
I want budgets, insert-only limit versions and resets persisted through one repository,
So that every budget rule reads one consistent history.

**Requirements:** FR19, FR21, FR22, FR23; AD-3, AD-6 (budget shape, limits, resets)
**Shared files:** `lib/domain/budget/model/**`, `lib/data/repositories/budget_repository.dart`

**Acceptance Criteria:**

**Given** `Budget{id, categoryId, currency, carryPenalty, startedAt, endedAt?}`, `BudgetLimit(budgetId, Money limit, effectiveFrom)` and `BudgetReset(budgetId, at)` in `domain/budget/model/`
**When** a `BudgetLimit` is constructed with a currency different from its budget's, or a limit ≤ 0
**Then** a typed `DomainError` is thrown

**Given** `BudgetRepository.create(categoryId, Money limit, carryPenalty)`
**When** it runs
**Then** it inserts the budget (`startedAt = now`, currency taken from the limit) and its first `BudgetLimit(effectiveFrom = now)` in one transaction
**And** creating a second active budget for the same category fails with a `DataError` (partial unique index)

**Given** an existing budget
**When** `updateLimit`, `reset` or `end` is called
**Then** `updateLimit` inserts a new `BudgetLimit(effectiveFrom = now)` and never updates an old one; `reset` inserts `BudgetReset(at = now)` and nothing else; `end` sets `endedAt = now`
**And** no repository method accepts a caller-supplied timestamp for `reset` or `effectiveFrom` (no back-dating)

**Given** the repository API
**When** it is inspected
**Then** there is no method that changes `categoryId` or `currency`, and no hard delete
**And** repository tests run against the in-memory drift database

---

### Story 2.2: Periods, net spend and HP rules

As a developer,
I want pure rules for budget periods, counted net spend, HP and the health ratio,
So that the health bar and the game read exactly the same numbers.

**Requirements:** FR3, FR5, FR20, FR21, FR22; AD-4 (counting by currency, `needsRate`), AD-5 (HP), AD-6 (periods, limits), AD-7 (`hpRatio`); NFR6, NFR7
**Shared files:** `lib/domain/budget/rules/**`

**Acceptance Criteria:**

**Given** a budget, its resets and `periodStartDay`
**When** the period containing an instant is computed
**Then** it starts at the latest of {last calendar boundary, last `BudgetReset.at`, `startedAt`} and ends at the earliest of {next calendar boundary, `endedAt`}

**Given** the limit versions of a budget
**When** a period's limit is resolved
**Then** it is the latest version with `effectiveFrom < period.end`, so past periods keep their old limit

**Given** counted transactions in the budget's category
**When** `netSpend(budget, period)` is computed
**Then** it is Σ debits − Σ credits with `period.start ≤ occurredAt < period.end`, using `amount` if it is in the budget's currency, else `converted` if that is, floored at 0
**And** a transaction whose `amount` and `converted` are both in other currencies contributes 0, and `needsRate(t, budget)` returns true for it (derived, never stored)
**And** review and ignored transactions never contribute (shared `isCounted`)

**Given** `hp = maxHp − netSpend`
**When** spend exceeds max HP
**Then** HP is negative (debt HP)

**Given** `hpRatio(hp, maxHp)` in `domain/budget/rules/hp_ratio.dart`
**When** it is evaluated
**Then** for `maxHp > 0` it returns `clamp(hp / maxHp, −1, 1)`; for `maxHp == 0` it returns −1 if `hp < 0`, else 0
**And** unit tests with a fixed `Clock` cover a reset mid-period, a limit change mid-period, an ended budget, a credit larger than debits, and a USD row with and without an INR converted amount

---

### Story 2.3: Penalty carry and overall health rules

As a developer,
I want max HP with live, debt-only penalty carry and the overall-health figure as pure rules,
So that overspending shrinks next period correctly even after past corrections.

**Requirements:** FR24, FR25, FR33; AD-5 (overall health), AD-7 (max HP)
**Shared files:** `lib/domain/budget/rules/**`

**Acceptance Criteria:**

**Given** a budget with `carryPenalty = true`
**When** `maxHp(Pₙ)` is computed
**Then** it equals `max(0, limit(Pₙ) − max(0, −hp(Pₙ₋₁)))`, computed recursively from the ledger on every call and never stored

**Given** the previous period closed with positive HP
**When** max HP is computed
**Then** it equals `limit(Pₙ)` (a surplus never adds HP)

**Given** the recursion
**When** it reaches `startedAt` or a period that began with a reset
**Then** it stops there, so a reset clears any carried penalty

**Given** a past transaction is edited or deleted
**When** max HP is recomputed
**Then** the carried amount reflects the corrected ledger

**Given** `carryPenalty = false`
**When** max HP is computed
**Then** it equals `limit(Pₙ)`

**Given** `overallHealth(snapshot)`
**When** there are active budgets
**Then** it returns the mean `hpRatio` over active budgets only, and null when there are none
**And** tests cover carry over three periods, a debt larger than the limit (max HP 0), and a reset between periods

---

### Story 2.4: Period game terms

As a developer,
I want "survived period", the 3-day grace and `periodStreak` defined once,
So that budget screens and Epic 4's game rules agree on what surviving means.

**Requirements:** FR28 (period terms), FR31 (grace); AD-8 (terms, grace)
**Shared files:** `lib/domain/game/rules/terms.dart` (created here, extended by Epic 4)

**Acceptance Criteria:**

**Given** `domain/game/rules/terms.dart`
**When** `isSurvived(budget, period, snapshot)` is evaluated
**Then** it is true only if the period started on a calendar boundary, ended on a calendar boundary (not a reset or `endedAt`), and closed with `hp ≥ 0`

**Given** a closed period
**When** survival is judged
**Then** only transactions with `createdAt < period.end + 3 days` are considered
**And** a back-dated transaction created later still changes HP (Story 2.2) but not survival

**Given** `periodStreak(budget, snapshot)`
**When** it is computed
**Then** it counts consecutive survived periods ending at the most recent closed period, and any non-survived period (including one ended by a reset) breaks it

**Given** the terms file
**When** Epic 2 is done
**Then** it contains only the period terms, with a header comment that Epic 4 adds day logged, `logStreak`, window, eligible budget, `isImported` and XP dating to the same file
**And** unit tests cover a budget's partial first period (not survived), a reset-ended period (breaks the streak), and a back-dated credit after the grace window

---

### Story 2.5: Game snapshot and clock tick 🚦

As a developer,
I want a single `gameSnapshotProvider` holding everything the budget and game rules read, re-emitted on ledger changes, at midnight and at period boundaries,
So that every screen and Epic 4 derive from one live source.

**Requirements:** FR3 (immediate update), AD-2, AD-8 (snapshot); NFR7, NFR13; UX-DR33 (boundary re-render)
**Shared files:** `lib/domain/game/model/game_snapshot.dart`, `lib/state/game_snapshot_provider.dart`, `lib/state/budget/**`
**Milestone:** merging this story opens Epic 4 and Epic 5's final story (🚦 Game-open).

**Acceptance Criteria:**

**Given** `GameSnapshot` in `domain/game/model/`
**When** it is defined
**Then** it holds counted transactions (with `createdAt`, `origin`, `status`, `occurredAt`, amounts and category), active and ended budgets, limit versions, resets, derived periods, `AppSettings` and `now`
**And** a test asserts every field is populated from the database even where Epic 2 doesn't read it

**Given** `gameSnapshotProvider`
**When** any of the transactions, budgets, limits, resets or settings tables changes
**Then** a new snapshot is emitted from the drift watch streams, and derived budget views (`hp`, `maxHp`, `hpRatio`, carried amount, period, `periodStreak`) update without restart
**And** no derived value is written to the database or `shared_preferences`

**Given** the app is open
**When** local midnight or a period boundary passes
**Then** a clock tick re-emits the snapshot so bars re-render into the new period
**And** the next tick is rescheduled after `periodStartDay` changes

**Given** the snapshot
**When** it is the only snapshot in the codebase
**Then** a test or lint asserts no other provider builds a `GameSnapshot`

---

### Story 2.6: Create a budget and see its health bar

As a user,
I want to give a category a budget in one currency and see it as a health bar on the Budgets tab,
So that my spending in that category becomes a bar I can protect.

**Requirements:** FR3, FR19, FR20, FR24 (toggle), UX-DR7, UX-DR10, UX-DR22, UX-DR24, UX-DR33 (debt, max HP 0), UX-DR40 (health bar), UX-DR45 (bars)
**Shared files:** Budgets tab registration, `lib/ui/widgets/health_bar.dart`, `lib/ui/widgets/budget_card.dart`, `lib/ui/screens/budgets/**`, `lib/ui/screens/budget_sheet/**`

**Acceptance Criteria:**

**Given** the Budgets tab is registered
**When** the user opens it
**Then** every active budget is shown as a Budget card, followed by a "New budget" action

**Given** the Budget sheet
**When** the user creates a budget
**Then** the category picker lists only unarchived categories without an active budget, the currency defaults to the default currency, the limit is required (> 0), and a carry toggle shows "Overspending shrinks next month's bar."
**And** inline localized validation keeps the sheet open on error

**Given** a budget with counted spend in its currency this period
**When** its card renders
**Then** the health bar shows the category icon and name, a 14px pill filled to `max(hpRatio, 0)` in `hp-healthy` (ratio ≥ 0.4), `hp-low` (0 ≤ ratio < 0.4) or `hp-debt` (< 0), and "₹3,200 / ₹8,000" in `money-row`
**And** the card shows a period label ("12 days left"), a Phosphor `Fire` flame with the count when `periodStreak ≥ 1`, and a carry icon when carry is on

**Given** HP < 0
**When** the bar renders
**Then** the track is tinted `hp-debt` at low opacity, a red segment grows from the left in proportion to |hpRatio| (capped at full), and the label reads "−₹1,200 debt"

**Given** carry has shrunk max HP
**When** the bar renders
**Then** a hatched ghost segment at the right shows the HP lost to carry; if max HP is 0 the bar is empty with "Carried debt covers this whole month."

**Given** a counted transaction is added, edited or deleted
**When** the snapshot updates
**Then** the bar changes immediately; increases animate over 600ms ease-out, and with "Remove animations" on, bars jump to the new value
**And** TalkBack reads "Food budget, ₹3,200 of ₹8,000 left, 40 percent, low" (or "₹1,200 in debt")

---

### Story 2.7: Health on Home

As a user,
I want Home to show my overall health and every active bar,
So that I see how all my budgets are doing the moment I open the app.

**Requirements:** FR33, UX-DR19 (health card), UX-DR33 (no budgets)
**Shared files:** Home `healthCard` slot registration, `lib/ui/screens/home/health_card.dart`

**Acceptance Criteria:**

**Given** at least one active budget
**When** Home renders
**Then** the `healthCard` slot shows the overall health percentage in `display`, coloured by band with a text band label, followed by every active health bar
**And** tapping a bar opens the Budgets tab

**Given** no budgets
**When** Home renders
**Then** the `healthCard` slot shows "Give a category a health bar." with a "New budget" button that opens the Budget sheet
**And** Home's totals and recent sections still show

**Given** the overall health figure
**When** a budget is ended
**Then** it is excluded from the mean on the next render

---

### Story 2.8: Budget detail

As a user,
I want a detail screen for each budget with its HP, period, streak, carry and past periods,
So that I understand how the bar got where it is.

**Requirements:** FR5 (needs rate), FR24, FR25, UX-DR11, UX-DR12 (needs-rate chip), UX-DR23 (detail portion), UX-DR33 (needs rate)
**Shared files:** `lib/ui/screens/budget_detail/**`, `lib/ui/widgets/status_chip.dart`, `lib/ui/widgets/transaction_row.dart` (needs-rate chip)

**Acceptance Criteria:**

**Given** a budget card on the Budgets tab, or a bar in Home's health card
**When** the user taps it
**Then** Budget detail opens and shows HP in `money-hero`, the period dates, the period streak, and a text band label
**And** the Home health card's tap target now opens Budget detail instead of the Budgets tab

**Given** carry applies to the current period
**When** detail renders
**Then** it shows "₹1,200 carried from September." and the carry toggle with its inline consequence; toggling carry updates max HP on the next render

**Given** closed periods exist
**When** the past-periods list renders
**Then** each row shows the limit, net spend and a status chip: "Survived" with `CheckCircle` in `hp-healthy`, or "Debt" with `WarningCircle` in `hp-debt`, both with `ink-primary` text on `surface-raised-2`

**Given** transactions in this category whose amount and converted amount are both in other currencies
**When** detail renders
**Then** they are listed under "Not counted yet", and each transaction row anywhere in the app shows a "Needs rate" chip in `review`, with copy "Needs a rate to count toward your INR budget."

---

### Story 2.9: Edit limit, reset and end a budget

As a user,
I want to change a budget's limit, reset its bar, or end it, with clear consequences,
So that I can adapt budgets without corrupting history.

**Requirements:** FR21, FR22, FR23, FR25 (reset clears carry), UX-DR23 (actions)
**Shared files:** `lib/ui/screens/budget_detail/**`, `lib/ui/screens/budget_sheet/**`

**Acceptance Criteria:**

**Given** Budget detail
**When** the user taps "Edit limit" in the app bar and saves a new limit
**Then** a confirmation reads "Applies from now on. Past months keep their old limit.", and on confirm a new limit version is inserted
**And** the currency field is locked and shown read-only

**Given** Budget detail
**When** the user taps Reset
**Then** a confirmation reads "Starts a fresh bar now. Earns no XP and breaks this budget's streak.", and on confirm the bar starts a new period at full max HP with no carried penalty
**And** no date picker is ever offered for a reset

**Given** Budget detail
**When** the user taps End budget
**Then** a confirmation reads "Removes the bar. History and XP stay.", and on confirm the bar disappears from Home and Budgets
**And** the category becomes available for a new budget, and past periods remain in the data

---

### Story 2.10: Re-derive on period start day change

As a user,
I want every bar and its history to follow my new period start day immediately,
So that changing my pay cycle never leaves stale numbers.

**Requirements:** FR38; AD-6 (recomputation), AD-2
**Shared files:** none beyond tests and `lib/state/game_snapshot_provider.dart` (tick rescheduling)

**Acceptance Criteria:**

**Given** budgets with history across several periods
**When** the user changes `periodStartDay` in Settings
**Then** current bars, past-period lists, carried amounts, period streaks and Home totals reflect the new boundaries on the next render

**Given** the change
**When** the database is inspected afterwards
**Then** only the `settings` row changed, and no budget, limit, reset or transaction row was rewritten

**Given** an integration test with a fixed clock
**When** `periodStartDay` changes from 1 to 15
**Then** it asserts the recomputed periods, HP and `periodStreak` against hand-calculated values

---

### Story 2.11: Damage animation

As a user,
I want every HP drop to land as a visible, felt hit,
So that spending feels like damage to something I'm protecting.

**Requirements:** UX-DR8, UX-DR35 (damage haptics), UX-DR36, UX-DR41 (health bar announcements), UX-DR45 (reduce motion)
**Shared files:** `lib/ui/widgets/health_bar.dart`, `lib/ui/widgets/budget_card.dart`, `lib/ui/animation/damage_queue.dart`

**Acceptance Criteria:**

**Given** a visible bar whose HP drops (counted debit added, debit edited up, credit deleted or reduced, or a transaction recategorized into it)
**When** the new snapshot renders
**Then** the fill snaps to the new HP in 120ms while the label rolls; an `hp-trail` segment holds the old width for 300ms, then drains over 600ms ease-out; a "−₹" number in `debit` with tabular figures rises and fades over about 1.2s; the bar flashes `hp-debt` at 35% for 200ms; the card shakes for 220ms (5px, decaying)
**And** a medium haptic fires, or a heavy one when HP crosses below 0, and the band colour changes only after the trail finishes

**Given** several drops on one bar in one render
**When** they play
**Then** they play as separate hits 250ms apart, each with its own number and haptic, the trail drains once after the last, and any hits beyond 5 merge into the 5th hit's number

**Given** drops on several bars
**When** they play
**Then** bars take hits top to bottom, 400ms apart, and at most two animating elements run at once

**Given** a hit on an off-screen bar
**When** the bar scrolls into view in the same session
**Then** the hit plays then; on a cold start, bars render at their current value without animating

**Given** a limit or carry change that shrinks the bar without spending
**When** it renders
**Then** only the trail drain plays, with no number, flash, shake or haptic

**Given** a hit is mid-animation
**When** another ledger change arrives
**Then** the bar retargets from its current position and input is never blocked

**Given** "Remove animations" is on
**When** a hit occurs
**Then** the bar jumps, a static "−₹" total shows for 1.5s with no trail, flash, shake or combo spacing, and the haptic still fires

**Given** the user made the change (add, edit or approve)
**When** the bar updates
**Then** TalkBack announces the bar's new value once; changes from a background scan stay silent

---

### Story 2.12: Integration with SMS imports (conditional)

*Include this story only if Epic 2 merges after Epic 3. Otherwise it lives in Epic 3.*

As a user,
I want imported and approved SMS transactions to hit my bars like manual ones,
So that the health bar reacts to spending wherever it came from.

**Requirements:** Integration story rule; UX-DR8 (triggers), UX-DR41

**Acceptance Criteria:**

**Given** a resume scan that auto-adds counted debits to a budgeted category
**When** Home renders
**Then** the bar plays the damage hits per UX-DR8 (combo rules included), with no TalkBack announcement

**Given** a review item
**When** the user approves it
**Then** its bar plays the hit and TalkBack announces the new value once
