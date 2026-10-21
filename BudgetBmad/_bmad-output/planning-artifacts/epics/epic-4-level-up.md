---
epic: 4
title: 'Level up (XP, streaks, awards)'
lane: 'Lane A'
status: final
depends_on: 'Epic 2 🚦 Game-open (Story 2.5)'
index: ../epics.md
---

# Epic 4: Level up (XP, streaks, awards)

The user earns XP and levels, builds logging and period streaks, and unlocks the 18 catalog awards with celebrations and "NEW" badges. It adds the XP header on Home, progress on the You screen, and the Awards shelf.

**Release:** `v0.4`

**Story order:** 4.1–4.2 and 4.4 are pure rules; 4.3, 4.5, and 4.6 are UI; 4.7 replaces placeholder medal art and can run in parallel with any story after 4.5.

**FRs covered:** FR26, FR27, FR28 (`logStreak`), FR29, FR30, FR31
**UX-DRs covered:** 9, 14, 15, 28 (level, awards), 29, 35 (unlock), 41 (award announcement), 45 (celebration)

**Definition of done for every UI story in this epic:** UX-DR36 (motion), UX-DR38 (voice and l10n — no string literals in `ui/`), UX-DR40 (TalkBack labels), UX-DR42 (`Semantics`), UX-DR43 (color never the only signal), UX-DR44 (200% font scale), UX-DR46 (focus order, sheet focus trap), and UX-DR47 (contrast). l10n keys are prefixed `game*`.

**Authority:** `game-catalog.md` is the source for every XP source, number, level-curve value, and award id. Game rules read only `hpRatio`, counts, dates, and non-money attributes, never absolute `Money` (AD-8, NFR8).

---

### Story 4.1: Remaining game terms

As a developer,
I want the remaining game terms added once to `terms.dart`,
So that XP and award rules never define "logged", "eligible", or "window" differently.

**Requirements:** FR28 (`logStreak`), FR31; AD-8 (Terms)
**Shared files:** `lib/domain/game/rules/terms.dart` (extends Epic 2's file)

**Acceptance Criteria:**

**Given** `terms.dart` from Story 2.4
**When** this story extends it
**Then** it adds `window`, `isEligible(budget, window)`, `isDayUnderBudget(budget, date)`, `isDayLogged(date)`, `logStreak(snapshot)`, and `isImported(t)`, without changing the period terms

**Given** `window`
**When** it is computed
**Then** it is the span between two consecutive calendar boundaries

**Given** `isEligible(budget, window)`
**When** it is evaluated
**Then** it is true only if the budget was active at the window's start (`startedAt ≤ start` and `endedAt` null or after `start`), its period at that point started on the boundary, and it has at least one counted debit in its category in the window
**And** once eligible, it stays among the window's eligible budgets for the whole window; a reset or `endedAt` inside the window makes it "not under budget" for every remaining day and "not survived" at close

**Given** `isDayUnderBudget(budget, date)`
**When** it is evaluated
**Then** it is true when cumulative `netSpend` at the end of local `date` satisfies `netSpend × periodDays ≤ maxHp × elapsedDays`, in integers with no rounding, where `elapsedDays` counts the period's days up to and including `date`
**And** when `maxHp` is 0, the day is under budget only if `netSpend` is 0

**Given** `isDayLogged(date)` and `logStreak`
**When** they are evaluated
**Then** a day is logged if any counted transaction has `createdAt` (never `occurredAt`) on local `date`, and `logStreak` counts consecutive logged days ending today or yesterday
**And** per FR28 ("a created transaction"), imported rows count too, including ones auto-added by an SMS import

**Given** `isImported(t)`
**When** it is evaluated
**Then** it is true if and only if `origin ∈ {sms, paste}`
**And** unit tests with a fixed `Clock` cover a back-dated entry (its `occurredAt` date does not become a logged day), a mid-window reset, a budget created mid-window (not eligible), a budget ended exactly at a window start (not eligible), and `maxHp` 0

---

### Story 4.2: XP and level rules

As a developer,
I want XP and level computed purely from the snapshot per the catalog,
So that progress is deterministic, currency-independent, and can't be farmed.

**Requirements:** FR26, FR27, FR31; AD-8 (Catalog, XP and level, XP dating); NFR7, NFR8
**Shared files:** `lib/domain/game/model/catalog.dart`, `lib/domain/game/rules/xp.dart`, `lib/domain/game/rules/level.dart`, `test/domain/game/catalog_test.dart`

**Acceptance Criteria:**

**Given** `domain/game/model/catalog.dart`
**When** it is defined
**Then** it is versioned and holds XP source values, the level curve, and all 18 award ids from `game-catalog.md`
**And** `catalog_test.dart` asserts every id and every number listed in `game-catalog.md`

**Given** `totalXp(snapshot, now)`
**When** it is computed
**Then** it sums these four sources:
- **Day logged:** 10 per logged local date.
- **Day under budget:** ⌊10 × share⌋ per local date d, counted only after d ends, where share = eligible budgets under budget on d ÷ eligible budgets on d (0 when there are none).
- **Period close:** ⌊100 × share⌋ per calendar boundary, dated to the first local day of the new window, where share = eligible budgets that survived the closing window ÷ eligible budgets in it.
- **Clean sweep:** 50 per boundary when at least two eligible budgets closed and all survived.

**Given** `level(totalXp)`
**When** it is computed
**Then** level n requires total XP `50 × n × (n − 1)`, level 1 starts at 0, there is no cap, and `xpIntoLevel` and `xpForNextLevel` are exposed for the XP bar
**And** tests assert the catalog table: level 2 = 100, 3 = 300, 5 = 1,000, 10 = 4,500, 20 = 19,000, 30 = 43,500

**Given** the anti-farming property test
**When** random sequences of reset, end budget, create budget, add-then-delete, and raising a limit (`updateLimit` up) are applied to a snapshot
**Then** total XP never increases from any of them (a late limit raise can't create survival, per Story 2.4's `survivalHp`)

**Given** a correction that edits `occurredAt`, category, or amount, a carry toggle, or a `periodStartDay` change
**When** XP is recomputed
**Then** XP is re-derived from the corrected ledger and may move in either direction by design, and a test asserts the recomputed value equals a fresh computation from the same ledger

**Given** a closed period that is not yet final (Story 2.4 `isFinal`)
**When** XP is computed
**Then** its period-close share and clean-sweep bonus are not included until the grace window ends

**Given** a ledger correction (edit or delete)
**When** XP is recomputed
**Then** XP and level may drop, and deleting the last transaction created on a date removes that date's 10 XP

**Given** the rules
**When** the source is scanned
**Then** no XP or level function reads an absolute `Money` amount

---

### Story 4.3: XP header on Home

As a user,
I want my level, XP progress, and logging streak always on Home,
So that I see my progress every time I open the app.

**Requirements:** FR26, FR27, FR28 (`logStreak` display); UX-DR9, UX-DR19 (`xpHeader`)
**Shared files:** Home `xpHeader` slot registration, `lib/ui/widgets/xp_bar.dart`, `lib/ui/widgets/level_badge.dart`

**Acceptance Criteria:**

**Given** the Home `xpHeader` slot
**When** it renders
**Then** it shows an ember circle with the level number in `display`, a 6px copper XP bar, `xpIntoLevel / xpForNextLevel` in `meta` (for example "400 / 800 XP" at level 8, which spans 2,800–3,600 total XP), and the logging streak with a Phosphor glyph
**And** TalkBack reads "Level 8, 400 of 800 XP to level 9, 12-day logging streak", using an ARB plural for the streak and leaving the streak clause out when `logStreak` is 0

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
**Then** it returns the satisfied ids among: `first-log`, `first-budget`, `first-sms`, `log-streak-7/30/100/365`, `survivor`, `period-streak-3/6/12`, `untouched`, `comeback`, `full-house`, and `level-5/10/20/30`, with conditions exactly as in `game-catalog.md`
**And** each award has a unit test for the unlocking and not-yet-unlocking case

**Given** `AwardEvaluator`
**When** `gameSnapshotProvider` emits
**Then** it is the single listener that inserts `AwardUnlock(awardId, unlockedAt = now)` for newly satisfied ids not yet unlocked
**And** no notifier or command calls it directly

**Given** an unlocked award whose condition later becomes false (for example XP drops below level 5)
**When** the evaluator runs
**Then** the unlock remains; unlocks are never deleted or revoked

**Given** a period-based award (`survivor`, `period-streak-*`, `untouched`, `comeback`, `full-house`)
**When** the evaluator runs
**Then** it considers only periods that are final (Story 2.4 `isFinal`), so nothing unlocks during the grace window
**And** a test logs a debit inside the grace window that pushes the period into debt and asserts `survivor` never unlocks

**Given** `AwardRepository`
**When** writes happen
**Then** it is the only writer of `award_unlocks`, and inserting an already-unlocked id is a no-op (UNIQUE `awardId`)

**Given** the evaluator's pause/resume API (used by Epic 6's restore)
**When** it is called
**Then** it stops reacting while paused and runs once on resume
**And** pauses nest: a pause counter means it resumes only when every pause has been matched, and a resume with no pause is ignored

---

### Story 4.5: Award celebration

As a user,
I want a full-screen medal moment for each new award,
So that unlocking something feels like a win.

**Requirements:** FR30; UX-DR14 (medal), UX-DR15, UX-DR35 (unlock haptic), UX-DR41 (award announcement), UX-DR45 (celebration)
**Shared files:** `lib/ui/widgets/award_medal.dart`, `lib/ui/overlays/award_celebration.dart`, `lib/state/celebration_queue.dart`

**Acceptance Criteria:**

**Given** unlocks with `seenAt` null
**When** they exist
**Then** they play one at a time as full-screen overlays (a scaling medal, confetti, the title, and the unlock condition): the first plays 4s after the unlock, and the rest follow about 6s apart, each dismissible by tap
**And** a heavy haptic fires on each

**Given** more than three unlocks with `seenAt` null at once (for example the first launch after upgrading to `v0.4`, or after a restore)
**When** celebrations are due
**Then** a single summary overlay shows every new medal together, and dismissing it sets `seenAt` on all of them

**Given** a sheet, dialog, or other modal route is open, onboarding is showing, or a restore is in progress
**When** a celebration is due
**Then** it waits until none of them is showing

**Given** a celebration plays
**When** it is dismissed by tap or by the system back gesture
**Then** `AwardRepository` sets `seenAt = now`, so it is celebrated exactly once, including across restarts
**And** if the app is killed before dismissal, `seenAt` stays null and the celebration plays again on the next launch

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
I want my level, total XP, logging streak, and all awards in one place,
So that I can see what I've earned and what's next.

**Requirements:** FR28, FR29, FR30 ("NEW" badge); UX-DR14, UX-DR28 (level, awards), UX-DR29
**Shared files:** You section registrations, `lib/ui/screens/awards/**`, `AppSettings` (`awardsShelfOpenedAt`)

**Acceptance Criteria:**

**Given** the You screen
**When** it renders
**Then** registered sections show the level badge and XP bar, total XP, the logging streak, and an awards shelf preview

**Given** the Awards screen
**When** it renders
**Then** every catalog award is shown: locked ones as a desaturated silhouette with their condition, unlocked ones in color with their unlock date

**Given** an award unlocked after the user last opened the shelf (or any unlocked award when `awardsShelfOpenedAt` is null)
**When** the shelf or its preview renders
**Then** the award carries a copper "NEW" dot (TalkBack: "new")

**Given** the user opens the Awards screen
**When** it renders
**Then** `AppSettings.awardsShelfOpenedAt` is set to now, so every visible "NEW" dot clears next time
**And** viewing the You screen's preview never sets it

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
