---
epic: 4
title: 'Level up (XP, streaks, awards)'
lane: 'Lane A'
status: final
depends_on: 'Epic 2 🚦 Game-open (Story 2.5)'
index: ../epics.md
---

# Epic 4: Level up (XP, streaks, awards)

The user earns XP and levels, builds logging and period streaks, and unlocks the 18 catalog awards with celebrations and "NEW" badges; XP header on Home, the You screen and the Awards shelf.

**FRs covered:** FR26, FR27, FR28 (`logStreak`), FR29, FR30, FR31
**UX-DRs covered:** 9, 14, 15, 28 (level, awards), 29, 35 (unlock), 41 (award announcement), 45 (celebration)
**Release:** `v0.4`

**Definition of done for every UI story in this epic:** UX-DR36, UX-DR38, UX-DR40, UX-DR42, UX-DR43, UX-DR44, UX-DR46, UX-DR47. l10n keys are prefixed `game*`.

**Authority:** `game-catalog.md` is the source for every XP source, number, level-curve value and award id. Game rules read only `hpRatio`, counts, dates and non-money attributes, never absolute `Money` (AD-8, NFR8).

**Story order:** 4.1–4.2 and 4.4 are pure rules; 4.3, 4.5 and 4.6 are UI; 4.7 replaces placeholder medal art and can run in parallel with any story after 4.5.

---

### Story 4.1: Remaining game terms

As a developer,
I want the remaining game terms added once to `terms.dart`,
So that XP and award rules never define "logged", "eligible" or "window" differently.

**Requirements:** FR28 (`logStreak`), FR31; AD-8 (Terms)
**Shared files:** `lib/domain/game/rules/terms.dart` (extends Epic 2's file)

**Acceptance Criteria:**

**Given** `terms.dart` from Story 2.4
**When** this story extends it
**Then** it adds `window`, `isEligible(budget, window)`, `isDayUnderBudget(budget, date)`, `isDayLogged(date)`, `logStreak(snapshot)` and `isImported(t)`, without changing the period terms

**Given** `window`
**When** it is computed
**Then** it is the span between two consecutive calendar boundaries

**Given** `isEligible(budget, window)`
**When** it is evaluated
**Then** it is true only if the budget was active at the window's start, that period started on the boundary, and it has at least one counted debit in its category in the window
**And** once eligible it stays in the denominator for the whole window; a reset or `endedAt` inside the window makes it "not under budget" for every remaining day and "not survived" at close

**Given** `isDayUnderBudget(budget, d)`
**When** it is evaluated
**Then** cumulative `netSpend` at the end of local date d is at most `maxHp × elapsedDays / periodDays`

**Given** `isDayLogged(d)` and `logStreak`
**When** they are evaluated
**Then** a day is logged if any counted transaction has `createdAt` (never `occurredAt`) on local date d, and `logStreak` counts consecutive logged days ending today or yesterday

**Given** `isImported(t)`
**When** it is evaluated
**Then** it is true if and only if `origin ∈ {sms, paste}`
**And** unit tests with a fixed `Clock` cover a back-dated entry (not a logged day for `occurredAt`), a mid-window reset, and a budget created mid-window (not eligible)

---

### Story 4.2: XP and level rules

As a developer,
I want XP and level computed purely from the snapshot per the catalog,
So that progress is deterministic, currency-independent and can't be farmed.

**Requirements:** FR26, FR27, FR31; AD-8 (Catalog, XP and level, XP dating); NFR7, NFR8
**Shared files:** `lib/domain/game/model/catalog.dart`, `lib/domain/game/rules/xp.dart`, `lib/domain/game/rules/level.dart`, `test/domain/game/catalog_test.dart`

**Acceptance Criteria:**

**Given** `domain/game/model/catalog.dart`
**When** it is defined
**Then** it is versioned and holds XP source values, the level curve and all 18 award ids from `game-catalog.md`
**And** `catalog_test.dart` asserts every id and every number listed in `game-catalog.md`

**Given** `totalXp(snapshot, now)`
**When** it is computed
**Then** it sums: 10 per logged local date; ⌊10 × share⌋ per local date d (share = eligible budgets under budget on d ÷ eligible budgets on d, 0 when none), only after d ends; ⌊100 × share⌋ per calendar boundary (share = eligible budgets that survived the closing window ÷ eligible budgets in it), dated to the first local day of the new window; 50 per boundary when at least 2 eligible budgets closed and all survived

**Given** `level(totalXp)`
**When** it is computed
**Then** level n requires total XP `50 × n × (n − 1)`, level 1 starts at 0, there is no cap, and `xpIntoLevel` and `xpForNextLevel` are exposed for the XP bar
**And** tests assert the catalog table: level 2 = 100, 3 = 300, 5 = 1,000, 10 = 4,500, 20 = 19,000, 30 = 43,500

**Given** the anti-farming property test
**When** random sequences of reset, end budget, create budget and add-then-delete are applied to a snapshot
**Then** total XP never increases from any of them

**Given** a ledger correction (edit or delete)
**When** XP is recomputed
**Then** XP and level may drop, and deleting the last transaction created on a date removes that date's 10 XP

**Given** the rules
**When** the source is scanned
**Then** no XP or level function reads an absolute `Money` amount

---

### Story 4.3: XP header on Home

As a user,
I want my level, XP progress and day streak always on Home,
So that I see my progress every time I open the app.

**Requirements:** FR26, FR27, FR28 (`logStreak` display); UX-DR9, UX-DR19 (`xpHeader`)
**Shared files:** Home `xpHeader` slot registration, `lib/ui/widgets/xp_bar.dart`, `lib/ui/widgets/level_badge.dart`

**Acceptance Criteria:**

**Given** the Home `xpHeader` slot
**When** it renders
**Then** it shows an ember circle with the level number in `display`, a 6px copper XP bar, "1,240 / 1,500 XP" in `meta`, and the day streak with a Phosphor glyph
**And** TalkBack reads "Level 8, 1,240 of 1,500 XP to level 9, 12-day logging streak"

**Given** XP increases
**When** the snapshot updates
**Then** the XP bar animates over 400ms

**Given** XP crosses a level
**When** it renders
**Then** the level badge pulses for 900ms

**Given** a correction lowers XP
**When** it renders
**Then** the bar animates down with no fanfare and no message, and the level may drop

**Given** "Remove animations" is on
**When** XP changes
**Then** the bar jumps and there is no pulse

---

### Story 4.4: Award rules and evaluator

As a user,
I want awards to unlock automatically when I meet their conditions and stay unlocked,
So that achievements feel earned and permanent.

**Requirements:** FR29, FR30 (sticky); AD-8 (AwardEvaluator, Unlocks); AD-3
**Shared files:** `lib/domain/game/rules/awards.dart`, `lib/data/repositories/award_repository.dart`, `lib/state/award_evaluator.dart`

**Acceptance Criteria:**

**Given** `eligibleAwards(snapshot, totalXp)` in `domain/game/rules/awards.dart`
**When** it is evaluated
**Then** it returns the satisfied ids among: `first-log`, `first-budget`, `first-sms`, `log-streak-7/30/100/365`, `survivor`, `period-streak-3/6/12`, `untouched`, `comeback`, `full-house`, `level-5/10/20/30`, with conditions exactly as in `game-catalog.md`
**And** each award has a unit test for the unlocking and not-yet-unlocking case

**Given** `AwardEvaluator`
**When** `gameSnapshotProvider` emits
**Then** it is the single listener that inserts `AwardUnlock(awardId, unlockedAt = now)` for newly satisfied ids not yet unlocked
**And** no notifier or command calls it directly

**Given** an unlocked award whose condition later becomes false (for example XP drops below level 5)
**When** the evaluator runs
**Then** the unlock remains; unlocks are never deleted or revoked

**Given** `AwardRepository`
**When** writes happen
**Then** it is the only writer of `award_unlocks`, and inserting an already-unlocked id is a no-op (UNIQUE `awardId`)

**Given** the evaluator
**When** a pause/resume API is called
**Then** it stops reacting while paused and runs once on resume (used by Epic 6's restore)

---

### Story 4.5: Award celebration

As a user,
I want a full-screen medal moment for each new award,
So that unlocking something feels like a win.

**Requirements:** FR30; UX-DR14 (medal), UX-DR15, UX-DR35 (unlock haptic), UX-DR41 (award announcement), UX-DR45 (celebration)
**Shared files:** `lib/ui/widgets/award_medal.dart`, `lib/ui/overlays/award_celebration.dart`, `lib/state/celebration_queue.dart`, `AppSettings` (new field)

**Acceptance Criteria:**

**Given** unlocks with `seenAt` null
**When** they exist
**Then** they play one at a time as full-screen overlays (a scaling medal, confetti, the title and the unlock condition): the first 4s after it's triggered, then about 6s apart, each dismissible by tap
**And** a heavy haptic fires on each

**Given** a sheet is open
**When** a celebration is due
**Then** it waits until the sheet closes

**Given** a celebration plays
**When** it is dismissed
**Then** `AwardRepository` sets `seenAt = now`, so it is celebrated exactly once, including across restarts

**Given** a level-up that unlocks a `level-*` award
**When** both happen
**Then** the level pulse (Story 4.3) plays first, then the celebration

**Given** TalkBack is on
**When** a celebration shows
**Then** it announces "Award unlocked: <name>", moves focus to its dismiss button, and restores focus afterwards

**Given** "Remove animations" is on
**When** a celebration is due
**Then** it shows as a plain dialog with a static medal and no confetti

**Given** the medal widget
**When** art for an award isn't available yet
**Then** it renders a placeholder: GymMane's `medal.frag` disc with a brass rim and the award's Phosphor glyph

---

### Story 4.6: You screen progress and Awards shelf

As a user,
I want my level, total XP, logging streak and all awards in one place,
So that I can see what I've earned and what's next.

**Requirements:** FR28, FR29, FR30 ("NEW" badge); UX-DR14, UX-DR28 (level, awards), UX-DR29
**Shared files:** You section registrations, `lib/ui/screens/awards/**`, `AppSettings` (`awardsShelfOpenedAt`)

**Acceptance Criteria:**

**Given** the You screen
**When** it renders
**Then** registered sections show the level badge and XP bar, total XP, the logging streak, and an awards shelf preview

**Given** the Awards screen
**When** it renders
**Then** every catalog award is shown: locked ones as a desaturated silhouette with their condition, unlocked ones in colour with their unlock date

**Given** an award unlocked after the user last opened the shelf
**When** the shelf renders
**Then** it carries a copper "NEW" dot (TalkBack: "new")

**Given** the user opens the Awards shelf
**When** it renders
**Then** `AppSettings.awardsShelfOpenedAt` is set to now, so every visible "NEW" dot clears next time

---

### Story 4.7: Award art

As a user,
I want each award to have its own medal art,
So that my shelf feels like a collection, not a list of placeholders.

**Requirements:** UX-DR14; NFR10 (attribution)
**Shared files:** `assets/badges/**`, `pubspec.yaml` (assets), `CREDITS.md`

**Acceptance Criteria:**

**Given** the 18 catalog award ids
**When** art is added
**Then** each id has an on/off `.webp` pair, reusing GymMane `streak*` and `first*` badges where the meaning fits, and new art for the rest rendered with the `medal.frag` brass rim

**Given** reused or derived GymMane art
**When** it is committed
**Then** `CREDITS.md` lists each file under CC BY-SA 4.0 with attribution

**Given** an award with art
**When** the medal widget renders
**Then** it uses the art instead of the placeholder, and a test asserts every catalog id has both assets

**Given** the art is bundled
**When** the app runs
**Then** nothing is fetched at runtime
