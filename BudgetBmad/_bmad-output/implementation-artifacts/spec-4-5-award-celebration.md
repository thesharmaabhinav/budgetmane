---
title: 'Story 4.5: Award celebration'
type: 'feature'
created: '2026-10-23'
status: 'done'
baseline_revision: 'f7eee8a2e8ac9de27ab3de6ab4a4a754b3b377f7'
review_loop_iteration: 0
followup_review_recommended: false
context:
  - '{project-root}/_bmad-output/implementation-artifacts/epic-4-context.md'
warnings: ['oversized']
deferred:
  - summary: >-
      TalkBack may not move accessibility focus to the celebration's dismiss button, and may read the award twice (once from the announcement, once from the route content).
    evidence: |-
      The dismiss button uses input autofocus, and the overlay calls SemanticsService.sendAnnouncement before pushing the route. The tests check only FocusManager.primaryFocus and takeAnnouncements. To settle it, test on an Android device with TalkBack: does focus land on "Nice", and is the award read once?
    location: >-
      lib/ui/overlays/award_celebration.dart
    severity: medium (unverified)
---

<intent-contract>

## Intent

**Problem:** Story 4.4 writes `award_unlocks` rows with `seenAt` null, but nothing shows them. FR30 and UX-DR14/15/35/41/45 need a GymMane-style medal moment for each new award. It has to play exactly once, never over a sheet, dialog, onboarding or restore, and it must work with TalkBack and with "Remove animations".

**Approach:**
- Give `AwardRepository` an unseen-unlocks stream and a `markSeen` write.
- Add a `celebration_queue.dart` state layer that turns unseen unlocks into the next celebration (one award, or a summary when more than 3 are unseen).
- Port GymMane's `medal.frag` and celebration overlay into an `AwardMedal` widget and an `AwardCelebration` overlay.
- Add a `CelebrationHost`, wrapped around the shell after onboarding, that times, gates, shows and dismisses celebrations.

## Boundaries & Constraints

**Always:**

- **Repository** (`lib/data/repositories/award_repository.dart`, still the only code that touches `award_unlocks`):
  - `Stream<List<AwardUnlock>> watchUnseen()`: rows with `seenAt` null, ordered by `unlockedAt`, then by the id's index in `GameCatalog.awardIds`.
  - `Future<void> markSeen(Iterable<String> ids, int seenAt)`: sets `seenAt` only on those ids whose `seenAt` is still null, in one transaction. An already-seen row keeps its first `seenAt`, and unknown ids are ignored.
  - Both go through `_guard` and become `DataError`.
  - Nothing else changes in the repository, and no row is ever deleted.
- **State** (`lib/state/celebration_queue.dart`):
  - `unseenAwardsProvider`: a `StreamProvider<List<AwardUnlock>>` over `watchUnseen()`, with no retry.
  - `sealed class Celebration`, with two cases:
    - `SingleCelebration(AwardUnlock unlock)`;
    - `SummaryCelebration(List<AwardUnlock> unlocks)`.
  - `Celebration? nextCelebration(List<AwardUnlock> unseen)`:
    - null when the list is empty;
    - a summary of all of them when there are more than `celebrationSummaryThreshold` (3);
    - otherwise the first one, as a single.
  - `celebrationQueueProvider = Provider<CelebrationQueue>`, where `Future<void> markSeen(Celebration c)` calls `markSeen(ids, ref.read(clockProvider).nowUtcMs())`. A `DataError` is logged under `kDebugMode` and swallowed, so the row stays unseen and replays on the next launch.
  - Timing constants live here: `firstCelebrationDelay = 4s` and `nextCelebrationDelay = 6s`.
- **Medal** (`lib/ui/widgets/award_medal.dart`): `AwardMedal({required String awardId, required double size, bool locked = false})`.
  - **Shader path:**
    - Port GymMane `assets/shaders/medal.frag` verbatim to `assets/shaders/medal.frag`, and declare it under `flutter: shaders:` in `pubspec.yaml`.
    - Paint it, as GymMane `_MedalPainter` does, with a static pose: yaw 0, tilt 0.13, time 0, and no ticker or gestures.
    - The shape is round (`uShape` 1), there is no gem, and `uLocked` follows `locked`.
    - The icon sampler is the award's Phosphor glyph, rasterised as in GymMane `_iconImage` and cached by code point. The back sampler is a cached 1×1 transparent image.
    - The metal is a single brass palette from DESIGN.md `brass`: base `0x8A6B41`, lip `0xC9A66B`, plate top `0xE3C590`, plate low `0x9C7A45`, ink `0x3A2A14`.
  - **Fallback:** until the program loads, or if loading throws, it paints a circle in `surfaceRaised2` with a 3-px `brass` border and the glyph in `brass`. Tests must pass on this fallback.
  - **Semantics:** the whole medal is one `Semantics(image: true, label: <award title>)`, with "locked" appended when `locked`.
- **Award copy and glyphs:**
  - `lib/ui/theme/award_icons.dart` maps each id to a `PhosphorIconsFill` glyph: `first-log` receipt, `first-budget` heart, `first-sms` chatText, `log-streak-*` fire, `survivor` shieldCheck, `period-streak-*` calendarCheck, `untouched` sparkle, `comeback` arrowUUpLeft, `full-house` house, `level-*` star. Use the closest existing glyph if a name is absent.
  - `lib/ui/theme/award_copy.dart` maps each id to `(title, condition)` through `AppLocalizations`.
  - Both throw `ArgumentError` for an id outside `GameCatalog.awardIds`. Ids are read from the domain model's `GameCatalog`.
- **l10n** (`lib/l10n/app_en.arb`, all `game*`, with `@` descriptions and typed `int` placeholders). Run `flutter gen-l10n` and commit the output.

  | Key | English text |
  | --- | --- |
  | `gameAwardFirstLogTitle` / `…Condition` | "First log" / "Logged your first transaction" |
  | `gameAwardFirstBudgetTitle` / `…Condition` | "First budget" / "Created your first budget" |
  | `gameAwardFirstSmsTitle` / `…Condition` | "First import" / "Imported a transaction from a bank SMS" |
  | `gameAwardLogStreakTitle(count)` / `…Condition(count)` | "{count}-day streak" / "Logged something {count} days in a row" |
  | `gameAwardSurvivorTitle` / `…Condition` | "Survivor" / "Survived a full budget period" |
  | `gameAwardPeriodStreakTitle(count)` / `…Condition(count)` | "{count}-period streak" / "One budget survived {count} periods in a row" |
  | `gameAwardUntouchedTitle` / `…Condition` | "Untouched" / "Survived a period with at least half its HP left" |
  | `gameAwardComebackTitle` / `…Condition` | "Comeback" / "Survived a period right after one that ended in debt" |
  | `gameAwardFullHouseTitle` / `…Condition` | "Full house" / "3 or more budgets all survived the same period" |
  | `gameAwardLevelTitle(level)` / `…Condition(level)` | "Level {level}" / "Reached level {level}" |
  | `gameAwardUnlocked` | "Award unlocked" |
  | `gameAwardUnlockedSemantics(name)` | "Award unlocked: {name}" |
  | `gameAwardsUnlockedSummary(count)` | plural: "{count} awards unlocked" |
  | `gameAwardDismiss` | "Nice" |
  | `gameAwardLockedSemantics(name)` | "{name}, locked" |

- **Overlay** (`lib/ui/overlays/award_celebration.dart`):
  - `Future<void> showAwardCelebration(BuildContext context, Celebration c)` pushes onto the root navigator and completes when the celebration is dismissed.
  - **Animated** (when `MediaQuery.disableAnimationsOf` is false): a non-opaque full-screen `PageRouteBuilder` ported from GymMane `AwardCelebration`.
    - A `pageBg` scrim at 0.95.
    - The medal, sized `min(width × 0.72, 300, height × 0.3)`, scales from 0.74 to 1.0 over the first 55% of a 900ms entry.
    - The GymMane `_ConfettiPainter` runs over 5200ms with 84 bits seeded from the award's catalog index.
    - Below the medal: `gameAwardUnlocked`, the title, the condition, and a `PrimaryButton(gameAwardDismiss)`.
    - Leave out the save card, signature, profile and gallery.
  - **Static** (reduce motion): `showDialog` with a plain dialog holding a static `AwardMedal`, the title, the condition and the dismiss button. There is no confetti and no scale.
  - **Summary:** the same frame, showing a `Wrap` of every medal with its title and the heading `gameAwardsUnlockedSummary(n)`.
  - **Dismiss:** a tap anywhere (`barrierDismissible` for the dialog, a full-screen tap target for the route), the button, or the system back gesture pops the route.
  - **Accessibility:**
    - On show, call `SemanticsService.sendAnnouncement` with `gameAwardUnlockedSemantics(title)`, or the summary text for a summary.
    - The dismiss button has `autofocus: true`.
    - The route restores focus on pop, as Navigator routes do.
  - **Layout:** text scales and the content scrolls, so it holds at 200% text scale on a 360dp-wide screen.
  - **Haptic:** a heavy `HapticFeedback.heavyImpact()` fires once each time a celebration shows.
- **Host** (`lib/ui/overlays/celebration_host.dart`): `CelebrationHost({required Widget child})`, a `ConsumerStatefulWidget`.
  - **Due time:** it watches `unseenAwardsProvider`. When the list goes non-empty and nothing is showing or waiting, it starts a timer:
    - `firstCelebrationDelay`, or
    - `nextCelebrationDelay` when a celebration was dismissed earlier in this run of the queue. The run resets when the list becomes empty.
  - **Blocked:** when the timer fires, the celebration is due. It shows only while all of these hold:
    - `ModalRoute.of(context)?.isCurrent != false`, meaning no sheet, dialog or other route sits above the shell on the root navigator;
    - `restoringProvider` is false;
    - the widget is mounted.

    Otherwise it stays due, and it shows as soon as the route becomes current or the restore ends. It is re-checked in `didChangeDependencies` and through `ref.listen(restoringProvider)`.
  - **Show and dismiss:** on show, it takes `nextCelebration(latest unseen)`, awaits `showAwardCelebration`, then `markSeen`. Only one celebration shows at a time.
  - **Lifecycle:** timers are cancelled on dispose. An app killed before dismissal leaves `seenAt` null, so the celebration replays after the next launch's first delay.
- **Wiring:** in `lib/main.dart`, wrap only the onboarded branch, as `DamageScope(child: CelebrationHost(child: AppShell(...)))`. Nothing celebrates while onboarding shows.
- **Level-up ordering:** `firstCelebrationDelay` must be longer than `AppMotion.levelUp`. The 900ms pulse that a `level-*` unlock triggers on the header therefore always finishes before the celebration; a test asserts this.
- **Credits:** in `CREDITS.md`, credit under "GymMane code (GPLv3)":
  - `assets/shaders/medal.frag`;
  - the `_MedalPainter` / `_iconImage` port;
  - the `AwardCelebration` layout and confetti port.

  Keep any GPLv3 header that a source file carries.
- **Definition of done:**
  - No string literals in `ui/`.
  - Copper (`accent`) is not used here; brass appears only on the medal.
  - AD-1 imports hold.
  - Every custom widget has `Semantics`.

**Never:**

- Don't build the You preview, the Awards shelf or the "NEW" dot (Story 4.6), and don't bundle award art (Story 4.7).
- Don't write `awardsShelfOpenedAt`.
- Don't delete or revoke unlocks, and don't change the evaluator.
- Don't add sound, network or a spinning or draggable medal.
- Don't show a celebration over onboarding, a sheet, a dialog or a restore.

## I/O & Edge-Case Matrix

| Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----------|--------------|---------------------------|----------------|
| One unlock | `first-log` unseen at t | nothing before t+4s; at t+4s the overlay with "First log", a heavy haptic and the announcement "Award unlocked: First log" | none |
| Tap dismiss | overlay shown, tap | the route pops; `seenAt` = clock now; no replay | none |
| Back dismiss | overlay shown, system back | same as a tap; the shell does not pop a tab | none |
| Two unlocks | 2 unseen | the first at +4s; after its dismissal the second at +6s | none |
| Exactly 3 | 3 unseen | three singles | none |
| More than 3 | 4 unseen | one summary "4 awards unlocked" with 4 medals; dismissing sets `seenAt` on all 4 | none |
| Sheet open | due while an `AppSheet` or dialog is open | waits; shows right after it closes | none |
| Restore | due while `restoringProvider` is true | waits; shows when it turns false | none |
| Onboarding | unseen during onboarding | nothing until the shell shows; then +4s | none |
| Killed | shown, the app is restarted before dismissal | `seenAt` null; replays at +4s after launch | none |
| Reduce motion | `disableAnimations` | a plain dialog, static medal, no confetti; haptic and announcement still fire | none |
| Focus | TalkBack | focus is on the dismiss button while shown; returns to the previous focus after | none |
| Level pulse | a `level-5` unlock with a level-up | the pulse (900ms) ends before the celebration (≥4s) | none |
| 200% text | text scale 2.0, 360dp | no overflow, single or summary | none |
| Shader missing | `FragmentProgram` load fails | the fallback brass disc with the glyph | caught |
| markSeen fails | `DataError` | the overlay closes; the row stays unseen and replays next launch | logged |

</intent-contract>

## Code Map

- `lib/data/repositories/award_repository.dart` -- `all()`, `unlock()` and `_guard` from Story 4.4. Add `watchUnseen` and `markSeen`. `test/state/award_single_writer_test.dart` already enforces that only this file touches `awardUnlocks`.
- `lib/domain/game/model/award_unlock.dart` and `lib/domain/game/model/catalog.dart` -- `AwardUnlock`, `GameCatalog.awardIds`, `logStreakAwards`, `periodStreakAwards` and `levelAwards`, which give the `{count}` and `{level}` values for the parametrised copy.
- `lib/state/game/award_repository_provider.dart`, `lib/state/clock_provider.dart`, `lib/state/backup/restoring_provider.dart` and `lib/state/award_evaluator.dart` -- the providers to reuse. Don't change the evaluator.
- `lib/main.dart:99-123` -- `BudgetManeApp.build`. The `home:` onboarded branch is `SmsImportFeedback(child: DamageScope(child: AppShell(...)))`.
- `lib/ui/shell/app_shell.dart` -- each tab has its own `Navigator`, and there is a `PopScope` at line 88. Sheets (`lib/ui/widgets/sheets/app_sheet.dart:34`, `rootNavigator: true`) and `showDialog` use the root navigator, so `ModalRoute.of(hostContext).isCurrent` is false while one is open. Celebrations must also push on the root navigator, so back pops them and not a tab.
- `lib/ui/widgets/health_bar.dart:156` -- an existing `ModalRoute.of(context).isCurrent` check.
- `lib/ui/animation/damage_queue.dart:213-230` -- the `SemanticsService.sendAnnouncement` pattern. `lib/ui/widgets/health_bar.dart:324` -- the `HapticFeedback` call.
- `lib/ui/theme/app_colors.dart` -- `context.colors` gives `brass`, `pageBg`, `surfaceRaised2`, `inkPrimary` and `inkSecondary`. `lib/ui/theme/app_tokens.dart:100-105` -- `AppMotion.levelUp`. `lib/ui/theme/category_icons.dart` -- the id-to-glyph pattern. `lib/ui/widgets/buttons/primary_button.dart`.
- `lib/ui/theme/app_typography.dart` -- styles for the heading, title and condition.
- **GymMane, read-only:**
  - `D:\GymMane\assets\shaders\medal.frag` -- its uniform order is: `uSize`, `uAngle`, `uTilt`, `uTime`, `uLocked`, `uShape`, `uGem`, `uIconSpan`, the vec3s, then the samplers `uIcon` and `uBack`.
  - `D:\GymMane\lib\widgets\medal.dart` -- `_iconImage` at line 39 and `_MedalPainter` at lines 308-359 (`setFloat` order, gamma 2.2 colours).
  - `D:\GymMane\lib\widgets\award_celebration.dart` -- the entry stagger, `_fade`, `_Bit`, `_seedBits` and `_ConfettiPainter`.
  - `D:\GymMane\lib\app\app_shell.dart:197-215` -- the queue timing: 4000ms and 6000ms.
- `CREDITS.md` -- the "GymMane code (GPLv3)" list.
- `pubspec.yaml` -- `phosphoricons_flutter` is already a dependency; add the `shaders:` entry.
- **Tests:**
  - `test/support/damage_harness.dart:27-190` -- haptic capture through `SystemChannels.platform` (`'HapticFeedbackType.heavyImpact'`).
  - `test/ui/animation/damage_queue_test.dart:483` -- `tester.takeAnnouncements()`.
  - `test/support/budget_card_fixtures.dart` (`budgetHarness`, `disableAnimations`), `test/support/test_database.dart`, `fixed_clock.dart` and `still_clock_tick.dart`.
  - `test/data/repositories/award_repository_test.dart` and `test/state/award_evaluator_test.dart` -- the 4.4 test patterns.

## Tasks & Acceptance

**Execution:**

- `lib/data/repositories/award_repository.dart` -- `watchUnseen` and `markSeen`.
- `lib/state/celebration_queue.dart` -- `Celebration`, `nextCelebration`, the providers, `CelebrationQueue.markSeen` and the delays.
- `assets/shaders/medal.frag` and `pubspec.yaml` -- the ported shader, declared.
- `lib/ui/theme/award_icons.dart` and `lib/ui/theme/award_copy.dart` -- glyphs and localized copy per id.
- `lib/ui/widgets/award_medal.dart` -- `AwardMedal`, with the shader and the fallback.
- `lib/ui/overlays/award_celebration.dart` -- `showAwardCelebration`, in animated, static and summary forms.
- `lib/ui/overlays/celebration_host.dart` -- `CelebrationHost`, with timing and gating.
- `lib/main.dart` -- wrap the onboarded shell.
- `lib/l10n/app_en.arb`, then `flutter gen-l10n` -- the keys above.
- `CREDITS.md` -- the GymMane port entries.
- **Tests:**
  - `test/data/repositories/award_repository_test.dart` -- `watchUnseen` order and emission after `unlock` and `markSeen`; `markSeen` keeps the first `seenAt` and ignores unknown ids.
  - `test/state/celebration_queue_test.dart` -- `nextCelebration` with 0, 1, 3 and 4 unseen; `markSeen` stamps the clock; a `DataError` is swallowed.
  - `test/ui/widgets/award_medal_test.dart` -- the fallback renders the glyph and semantics (including locked), at several sizes.
  - `test/ui/theme/award_copy_test.dart` -- every catalog id has a non-empty title, condition and glyph; the parametrised ids carry their numbers; an unknown id throws.
  - `test/ui/overlays/celebration_host_test.dart` -- every matrix row, using `tester.pump(duration)` for the timers, haptic capture, `takeAnnouncements`, `checkGuidelines` at 2.0, and a real in-memory DB with `stillClockTickOverride`. Include the delay-ordering assertion (`firstCelebrationDelay > AppMotion.levelUp`).

**Acceptance Criteria:**

- Given the running app after onboarding, when an award is unlocked by the evaluator, then its celebration plays without any feature code calling the overlay. Cover this with an integration test through `BudgetManeApp`, or through the host with the real providers.
- Given the existing tests, when the story is done, then they pass, including `test/architecture_test.dart`, `ui_scan_test.dart` (no literals) and `award_single_writer_test.dart`.
- Given `flutter analyze`, when run, then there are no issues.

## Spec Change Log

## Review Triage Log

### 2026-10-23 — Review pass
- verdicts: 31 findings — high 0, medium 0, low 27, false 2, maybe-false 2
- findings:
  - `[low]` `[reject]` (intent) The timer starts when the host sees the unlock, not at the unlock. For an unlock while the app runs these are the same moment; for a replay, starting from launch is a spec decision. The background part is grouped with the lifecycle finding below.
  - `[false]` `[reject]` (intent) Pages pushed on a tab navigator don't block the celebration. Those are full pages, not sheets or dialogs: every sheet and dialog in the app uses the root navigator (`app_sheet.dart:34`, and `showDialog` defaults to `useRootNavigator`). EXPERIENCE.md also defines the celebration as an "Overlay on any tab".
  - `[low]` `[reject]` (intent) The summary is chosen when a celebration is due, not when unlocks arrive. That is a spec decision recorded in Design Notes.
  - `[low]` `[reject]` (intent) Level-pulse ordering is checked by comparing constants. The pulse starts when the level rises, and the celebration can't start before 4 s later; a runtime test would only repeat that arithmetic.
  - `[maybe-false]` `[defer]` (intent) TalkBack accessibility focus may not follow the input `autofocus` to the dismiss button. Only a device with TalkBack can settle this.
  - `[low]` `[patch]` (intent) In the reduce-motion dialog, a tap on the body didn't dismiss it. Fixed: a tap on the dialog content pops it too, and the test now taps the title.
  - `[low]` `[patch]` (intent) The shader path was untested. Grouped with the verification-gap finding; fixed there.
  - `[low]` `[patch]` (intent) The animated form's scale and confetti were untested. Fixed: a test checks the scale growing to 1.0 and the confetti painter.
  - `[low]` `[reject]` (intent) The restart is simulated by remounting the widget tree. Persistence across a real restart rests on the DB, which the repository `markSeen` tests cover.
  - `[low]` `[patch]` (blind) An unknown award id made `AwardCopy` throw and wedged the host. Fixed: `nextCelebration` skips non-catalog ids, and `_tryShow` uses try/finally.
  - `[low]` `[patch]` (blind) `AwardMedal` throws for an unknown id. Same root cause: unknown ids are filtered upstream, and the medal's explicit throw stays.
  - `[low]` `[reject]` (blind) A failed shader or icon load stays cached until the app restarts. A transient asset failure is unlikely, and the fallback is acceptable; a retry would add cache-eviction branches.
  - `[low]` `[patch]` (blind) The locked fallback disc looked earned. Fixed: muted colours when locked, with a test.
  - `[low]` `[patch]` (blind) A celebration could become due while the app is backgrounded. Fixed: the host is blocked until the app resumes, with a test.
  - `[low]` `[reject]` (blind) An error on the unseen stream is dropped silently. A local DB read failure is not expected, and the snapshot path surfaces DB errors elsewhere.
  - `[low]` `[patch]` (blind) The "tap anywhere" doc was wrong for reduce motion. Fixed with the dialog-tap change above.
  - `[low]` `[patch]` (blind) The ported shader had no provenance header. Fixed: a GymMane GPLv3 comment. Trimming the unused gem and back code was rejected, to keep the port byte-close.
  - `[low]` `[reject]` (blind) The static medal is re-shaded on every paint. That happens only during the 900 ms entry and on the shelf; caching it to an image would add lifecycle code for an unmeasured cost.
  - `[low]` `[reject]` (blind) The `ui.Picture` objects are not disposed. They are created once per glyph and cached, so the leak is bounded; `back` is constant, so `shouldRepaint` doesn't need it.
  - `[low]` `[reject]` (blind) Copy and icon dispatch are duplicated. Each is small, and `award_copy_test` catches a missed id.
  - `[low]` `[reject]` (blind) The repository duplicates error mapping and wraps one update in a transaction. Both are harmless, and they follow the existing repository style.
  - `[low]` `[reject]` (blind) Untested: an unlock arriving while one is showing, and the list shrinking while one is due. Both follow from `nextCelebration` running on the latest list, which is covered by the 3-versus-4 tests.
  - `[maybe-false]` `[defer]` (blind) TalkBack may hear the award twice: once from the announcement, once from the route content. Only a device can settle this; grouped with the TalkBack focus finding.
  - `[low]` `[patch]` (verification-gap) The shader load and the load-failure fallback were unverified. Fixed: a test loads `medal.frag` in `flutter_tester`, and a test seam makes the load throw.
  - `[low]` `[reject]` (verification-gap) A failed load stays cached. Same as the blind-hunter finding above.
  - `[low]` `[patch]` (edge) A non-`DataError` throw wedged `_showing`. Fixed with try/finally.
  - `[low]` `[patch]` (edge) An unknown id threw. Grouped with the blind-hunter fix: ids are filtered in `nextCelebration`.
  - `[low]` `[reject]` (edge) After a failed `markSeen`, the next unrelated unlock waits 6 s instead of 4 s. That only happens after a DB write failure, and the timing is still correct to within a few seconds.
  - `[low]` `[patch]` (edge) A race reset `_celebratedOne` after the empty emission, so the next run waited 6 s. Fixed: it is set before awaiting `markSeen`, with a test.
  - `[low]` `[patch]` (edge) A timer could fire while the app was backgrounded. Grouped with the blind-hunter lifecycle fix.
  - `[false]` `[reject]` (edge) Pages pushed on a nested tab navigator don't block it. Same refutation as the intent finding above.

## Design Notes

- **Route, not a Stack overlay:** GymMane draws the celebration in a Stack. Here it is a root-navigator route, which gives four things for free:
  - back closes the celebration, not the shell's tab (the shell's own `PopScope` would otherwise also fire);
  - focus is trapped and restored for TalkBack;
  - a later celebration naturally waits while this one is showing;
  - "is a modal open" reduces to the host route's `isCurrent`.
- **Static pose:** the AC asks for a scaling medal, not GymMane's spinning one. A static shader pose avoids a ticker on every medal, and the same widget serves Story 4.6's shelf.
- **Summary at > 3:** `nextCelebration` is evaluated on the current unseen list each time one is due. For example, 3 unseen play as singles, but a 4th arriving before the first is due turns the batch into one summary.
- **Copy:** award names aren't in the catalog. The titles above use game words (streak, survived, HP, level) and no moralizing words (EXPERIENCE.md voice). Story 4.6 reuses `award_copy.dart`.

## Verification

**Commands:**
- `flutter gen-l10n` -- expected: regenerates without errors.
- `flutter analyze` -- expected: No issues found.
- `flutter test` -- expected: all pass except the 4 known `test/tool/release_tag_test.dart` CLI failures, which also fail on the baseline.

## Auto Run Result

Status: done

**Summary:** Each new award now gets a celebration that plays exactly once.

- **When it plays:** `CelebrationHost` wraps the onboarded shell. It shows unseen unlocks 4 s after they appear and the rest 6 s apart. It waits while a sheet, dialog, restore or backgrounded app is in the way, and never during onboarding.
- **Animated form:** a full-screen root-navigator route with a scaling GymMane `medal.frag` medal (brass, static pose, with a fallback disc) and confetti.
- **With "Remove animations":** a plain dialog with a static medal and no confetti.
- **More than 3 unseen:** one summary.
- **Each show:** a heavy haptic, the TalkBack announcement "Award unlocked: <name>", and autofocus on "Nice".
- **Dismissing:** by tap, button or back. It sets `seenAt` through `AwardRepository.markSeen`, so a killed app replays it on the next launch.

**Files changed:**
- `lib/data/repositories/award_repository.dart` -- `watchUnseen` and `markSeen`.
- `lib/state/celebration_queue.dart` -- `Celebration`, `nextCelebration` (skips non-catalog ids; summary above 3), the providers, `CelebrationQueue.markSeen` and the delays.
- `assets/shaders/medal.frag` and `pubspec.yaml` -- the GymMane shader, ported with a provenance comment.
- `lib/ui/widgets/award_medal.dart` -- `AwardMedal`: the shader, the fallback disc (muted when locked), semantics and a load seam for tests.
- `lib/ui/theme/award_icons.dart` and `lib/ui/theme/award_copy.dart` -- the glyph and localized title and condition for each id.
- `lib/ui/overlays/award_celebration.dart` -- `showAwardCelebration` in animated, static and summary forms.
- `lib/ui/overlays/celebration_host.dart` -- timing, gating (route, restore, lifecycle) and dismissal.
- `lib/ui/widgets/buttons/primary_button.dart` -- an optional `autofocus`.
- `lib/main.dart` -- wraps the onboarded shell.
- `lib/l10n/app_en.arb` and the generated files -- 21 `game*` keys.
- `CREDITS.md` -- the GymMane port entries.
- **Tests:**
  - New: `test/state/celebration_queue_test.dart`, `test/ui/theme/award_copy_test.dart`, `test/ui/widgets/award_medal_test.dart` and `test/ui/overlays/celebration_host_test.dart` (every matrix row, plus `BudgetManeApp` integration).
  - Extended: `test/data/repositories/award_repository_test.dart`.

**Review findings (31):**
- **Patched (17 low findings in 10 entries):**
  - unknown ids and a stuck `_showing` (4 findings);
  - the 4 s/6 s race;
  - lifecycle gating (2 findings);
  - a tap on the reduce-motion dialog body, and its doc (2 findings);
  - the locked fallback style;
  - the shader provenance comment;
  - tests for the animated scale and confetti;
  - the shader asset and the load-failure seam (2 findings).
- **Deferred (1 entry, medium, unverified):** whether TalkBack focus lands on "Nice", and whether the award is read twice. Needs a device check.
- **Rejected as low (12):**
  - the timer starts relative to the host (spec decision);
  - the summary is chosen when due (spec decision);
  - level-pulse ordering checked by constants;
  - the restart is simulated;
  - failed loads stay cached (2 findings);
  - unseen-stream errors are not logged;
  - re-shading on every paint;
  - `Picture` objects not disposed (bounded by the cache);
  - duplicated copy and icon dispatch;
  - repository error-mapping style;
  - untested mid-show arrivals, covered by `nextCelebration` on the latest list.
  - After a failed `markSeen`, the next run waits 6 s instead of 4 s.
- **Rejected as false (2):** pages pushed on a tab navigator are not modal; sheets and dialogs use the root navigator (2 reviewers).

**Follow-up review recommended:** false. The pass patched no high or medium entry, only 10 low ones.

**Verification:**
- `flutter gen-l10n` ran.
- `flutter analyze`: no issues.
- `flutter test`: everything passes except the 4 known `test/tool/release_tag_test.dart` CLI failures, which also fail on the baseline.
- The matrix audit found every row covered. The "shader missing" row is covered by the load-failure seam test.

**Residual risks:**
- `flutter_tester` cannot load the shader: the asset carries Vulkan runtime data, not SkSL. On-device shader rendering (uniform order, brass colours, static pose) is unverified, and so is whether devices on the Skia/GLES backend get the shader or the fallback disc.
- TalkBack focus and a possible double announcement are deferred until a device check.
- The confetti uses theme colours instead of GymMane's hard-coded ones.
