# Epic 4 Context: Level up (XP, streaks, awards)

<!-- Generated from planning artifacts. Regenerate with compile-epic-context if planning docs change. -->

## Goal

Turn the budget ledger into a game the user progresses in. They earn XP and levels, build a daily logging streak, and unlock the 18 catalog awards, each with a full-screen celebration and a "NEW" badge. All progress is derived from the ledger, so it is deterministic, independent of currency, and impossible to farm. Visible results are the XP and level header on Home, progress on the You screen, and the Awards shelf. Release: `v0.4`.

## Stories

- Story 4.1: Remaining game terms
- Story 4.2: XP and level rules
- Story 4.3: XP header on Home
- Story 4.4: Award rules and evaluator
- Story 4.5: Award celebration
- Story 4.6: You screen progress and Awards shelf
- Story 4.7: Award art

## Requirements & Constraints

- **Catalog authority:** `game-catalog.md` is the source for every XP number, level-curve value and award id. Award ids are stable slugs and are never reused.
- **Eligible budget (per window):** a window runs between two consecutive calendar boundaries. A budget is eligible when all three hold:
  - it was active at the window's start;
  - its period started on that boundary;
  - it has at least one counted debit in its category during the window.

  An eligible budget stays in the denominator for the whole window. A reset or `endedAt` inside the window makes it "not under budget" for every remaining day and "not survived" at close. A partial first period, a reset, ending a failing budget, or adding an unused budget must never raise the share.
- **XP sources** (each scales with the *share* of eligible budgets, never their count):
  - **Day logged:** 10 XP per local date on which a transaction was **created**. This uses `createdAt`, never `occurredAt`, and imported rows count. Deleting the last transaction created on a date removes that date's XP.
  - **Day under budget:** ⌊10 × share⌋ per local date, counted only after that date ends. The share is 0 when no budget is eligible.
  - **Period close:** ⌊100 × share of eligible budgets that survived⌋ per calendar boundary, dated to the first local day of the new window.
  - **Clean sweep:** 50 XP per boundary, only when at least two eligible budgets closed and all of them survived.
  - **Rate:** at most 20 XP a day plus 150 per boundary.
- **Levels:** reaching level n takes `50 × n × (n − 1)` total XP. Level 1 starts at 0, and there is no cap. Expected values are L2 = 100, L3 = 300, L5 = 1,000, L10 = 4,500, L20 = 19,000 and L30 = 43,500. Expose `xpIntoLevel` and `xpForNextLevel`.
- **Awards (18):** each unlocks when its condition holds.

  | id | Unlocks when |
  | --- | --- |
  | `first-log` | at least 1 counted transaction exists |
  | `first-budget` | at least 1 budget exists, active or ended |
  | `first-sms` | at least 1 counted transaction is `isImported` (`origin` is `sms` or `paste`) |
  | `log-streak-7`, `-30`, `-100`, `-365` | `logStreak` reaches that number |
  | `survivor` | at least 1 survived period |
  | `period-streak-3`, `-6`, `-12` | any budget's `periodStreak` reaches that number |
  | `untouched` | a survived period closed with `hpRatio` ≥ 0.5 |
  | `comeback` | a budget survived the period right after one that closed with HP < 0 |
  | `full-house` | 3 or more eligible budgets all survived the same boundary |
  | `level-5`, `-10`, `-20`, `-30` | the level reaches that number |
- **Grace:** a closed period counts for period-close XP, clean sweep, streaks or period-based awards only once it is final, using Story 2.4's `isFinal` and `graceEnd`. Nothing is granted during the 3-day grace window.
- **Corrections:** XP and level are recomputed from the corrected ledger and may go down. That covers edits to `occurredAt`, category or amount, deletes, a carry toggle and a `periodStartDay` change. Unlocked awards stay unlocked.
- **Anti-farming:** a property test must show that resetting a budget, ending one, creating one, adding then deleting a transaction, or raising a limit never increases total XP.
- **UI definition of done:**
  - motion follows the spec and respects reduce motion;
  - no string literals; l10n keys are prefixed `game*`;
  - TalkBack labels and `Semantics` on every custom widget;
  - color is never the only signal;
  - layouts hold at 200% font scale;
  - focus order is correct and sheets trap focus;
  - text meets contrast.

## Technical Decisions

- **Pure rules (AD-1, AD-8):** all game maths lives in `lib/domain/game/rules/` as pure functions over the one `GameSnapshot` plus `now`, with a `Clock` injected. Rules read `hpRatio`, counts, dates and non-money attributes (`origin`, `status`, `createdAt`, `capturedAt`). They never read an absolute `Money` amount. `ui/` never imports `rules/`, and `test/architecture_test.dart` enforces this.
- **Terms in one file:** game terms are defined once in `terms.dart`, which Story 2.4 created. Story 4.1 adds `window`, `isEligible`, `isDayUnderBudget`, `isDayLogged`, `logStreak` and `isImported` without changing the period terms.
- **`isDayUnderBudget`:** a day is under budget when `netSpend × periodDays ≤ maxHp × elapsedDays`. Use integer maths with no rounding, and count elapsed days up to and including the date. When `maxHp` is 0, the day is under budget only if `netSpend` is 0.
- **`logStreak`:** counts consecutive logged days ending today or yesterday.
- **Never persisted (AD-2):** XP, level and streaks are not stored. Providers may memoize them in memory only.
- **Catalog:** `lib/domain/game/model/catalog.dart` is versioned and holds the XP sources, the level curve and all award ids. `test/domain/game/catalog_test.dart` asserts every id and every number in `game-catalog.md`.
- **Award evaluation:** `AwardEvaluator` in `lib/state/award_evaluator.dart` is the single listener on `gameSnapshotProvider`.
  - It inserts `AwardUnlock(awardId UNIQUE, unlockedAt, seenAt?)` for newly satisfied ids. No notifier or command calls it.
  - It has a pause/resume API for Epic 6's restore. Pauses nest through a counter, a resume with no matching pause is ignored, and the evaluator runs once on the final resume.
- **Unlock writes (AD-3):** `AwardRepository` is the only writer of `award_unlocks`.
  - Inserting an id that is already unlocked is a no-op.
  - Unlocks are never deleted or revoked; only a backup restore replaces them.
  - It is the only code that writes `seenAt`.
- **"NEW" badge:** an award is new when `unlockedAt > AppSettings.awardsShelfOpenedAt`, or every unlock is new when that field is null. Only opening the Awards screen sets the field; the You preview never does. It is an existing `AppSettings` field, written through `SettingsRepository`.
- **Schema:** any schema change bumps drift `schemaVersion` and goes through `make-migrations` (AD-12).
- **Extension points:** features join Home through the shell slot ids and join You through the ordered You-section registry. They never edit another feature's screen.
- **Award art:** art is bundled as `.webp` on/off pairs under `assets/badges/` and is never fetched at runtime (AD-10).
  - GymMane art is CC BY-SA 4.0; credit each reused or derived file in `CREDITS.md`.
  - Ported GymMane code keeps its GPLv3 headers.

## UX & Interaction Patterns

- **Home XP header (`xpHeader` slot):**
  - Shows an ember circle with the level number in `display`, a 6px copper (`accent`) XP bar on the `muted-fill` track, "into / next XP" in `meta`, and the log streak with a Phosphor glyph.
  - The bar fills over 400ms.
  - When XP crosses a level, the badge pulses for 900ms.
  - When XP drops, the bar animates down with no fanfare and no message.
  - TalkBack reads "Level 8, 400 of 800 XP to level 9, 12-day logging streak". The streak uses an ARB plural, and the streak clause is omitted when the streak is 0.
- **Copper (`accent`)** is used only for XP, level progress and the "NEW" dot, never for money. Brass is used only for medal rims and award art.
- **Celebration queue:**
  - Unlocks with `seenAt` null play one at a time as full-screen overlays: a scaling medal, confetti, the title and the unlock condition.
  - The first plays 4s after the unlock and the rest follow about 6s apart. Each is dismissible by tap or by back, and each fires a heavy haptic.
  - When more than 3 are pending, one summary overlay shows them all.
  - A celebration waits while a sheet, dialog or other modal route, onboarding, or a restore is showing.
  - On dismiss, `seenAt` is set to now. If the app is killed before dismissal, the celebration replays on the next launch.
  - When a level-up unlocks a `level-*` award, the level pulse plays first, then the celebration.
  - TalkBack announces "Award unlocked: <name>", moves focus to the dismiss button, and restores focus afterwards.
- **Reduce motion ("Remove animations"):** the XP bar jumps with no pulse. A celebration shows as a plain dialog with a static medal and no confetti.
- **Medal placeholder:** until art exists, a medal renders GymMane's `medal.frag` disc with a brass rim and the award's Phosphor glyph.
- **You screen:** registered sections show the level badge and XP bar, total XP, the log streak, and a preview of the awards shelf.
- **Awards screen:** shows every catalog award. Locked awards appear as a desaturated silhouette with their condition. Unlocked awards appear in color with their unlock date. A copper "NEW" dot marks new awards, and TalkBack reads it as "new".
- **Voice:** use game words (HP, XP, level, streak, award, survived) and never moralizing words.

## Cross-Story Dependencies

- **Gate:** the epic opens once Epic 2's Story 2.5 is merged (`gameSnapshotProvider` with its midnight and boundary clock tick). It also relies on Story 2.4's `isSurvived`, `survivalHp`, `isFinal`/`graceEnd` and `periodStreak`, and on AD-7's `hpRatio`.
- **Order inside the epic:**
  - 4.1 must land before 4.2 and 4.4.
  - 4.2 must land before 4.3, because the header needs `level`, `xpIntoLevel` and `xpForNextLevel`.
  - 4.2 must also land before 4.4, because the `level-*` awards need `totalXp`.
  - 4.4 must land before 4.5 and 4.6.
  - 4.5 provides the medal widget that 4.6 and 4.7 use. Story 4.7 can run in parallel with any story after 4.5.
- **Upstream screens:** the Home slots and the You-section registry come from Epic 1.
- **Downstream:** Epic 6's restore (Stories 6.4–6.5) uses Story 4.4's pause/resume API. The celebration queue must also hold off while `restoringProvider` is true.
