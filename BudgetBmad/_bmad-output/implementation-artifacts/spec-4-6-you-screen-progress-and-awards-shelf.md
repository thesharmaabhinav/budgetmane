---
title: 'Story 4.6: You screen progress and Awards shelf'
type: 'feature'
created: '2026-10-23'
status: 'done'
baseline_revision: 'd1a10d5ace8e93c74275cb656d824f64c7d2eaf3'
review_loop_iteration: 0
followup_review_recommended: false
context:
  - '{project-root}/_bmad-output/implementation-artifacts/epic-4-context.md'
warnings: ['oversized']
deferred: []
---

<intent-contract>

## Intent

**Problem:** The level, total XP, logging streak and the 18 awards appear nowhere outside the Home header and the one-time celebrations. FR28–FR30 and UX-DR28/29 need a progress section and an awards preview on You, and an Awards screen that lists every award with a copper "NEW" dot for unlocks the user hasn't looked at.

**Approach:**
- Add a `totalXpProvider` (the header reuses it) and an awards-shelf state layer: a pure `shelfItems(...)` plus a provider over a new `AwardRepository.watchAll()`.
- Add two You sections, Progress and Awards preview, registered at `YouOrder.progress` and `YouOrder.awards`.
- Add an `AwardsScreen`. It records `awardsShelfOpenedAt` when it opens, but judges "NEW" against the value it had before opening.

## Boundaries & Constraints

**Always:**

- **Repository:** `AwardRepository.watchAll()` returns `Stream<List<AwardUnlock>>` of every row, in catalog order, mapping errors to `DataError` the same way `watchUnseen` does. The repository has no other changes.
- **Settings:** `SettingsNotifier.markAwardsShelfOpened(int atUtcMs)` is `_commit((s) => s.copyWith(awardsShelfOpenedAt: atUtcMs))`. It is the only writer of that field, and only `AwardsScreen` calls it.
- **Model** (`lib/domain/game/model/award_shelf_item.dart`): `final class AwardShelfItem` with `awardId`, `unlockedAt` (int?, UTC ms), `unlockedOn` (DateTime?, the local wall clock of `unlockedAt`) and `isNew` (bool). It has value `==`, `hashCode` and `toString`, and `isUnlocked => unlockedAt != null`.
- **State** (`lib/state/game/awards_shelf_provider.dart`):
  - `List<AwardShelfItem> shelfItems(List<AwardUnlock> unlocks, {required int? openedAt, required Clock clock})`:
    - It returns one item per id in `GameCatalog.awardIds`, in catalog order. Unlock rows with non-catalog ids are ignored.
    - `isNew` holds iff the award is unlocked and either `openedAt == null` or `unlockedAt > openedAt`.
    - `unlockedOn` comes from `localWallClock`.
  - `awardUnlocksProvider`: a `StreamProvider<List<AwardUnlock>>` over `watchAll()`, with no retry.
  - `awardsPreviewProvider`: a `Provider<AsyncValue<List<AwardShelfItem>>>` combining `awardUnlocksProvider` with the live `settingsProvider.awardsShelfOpenedAt` and `clockProvider`.
- **XP:**
  - `lib/state/game/total_xp_provider.dart` defines `totalXpProvider = Provider<AsyncValue<int>>`, built as `gameSnapshotProvider.whenData((s) => totalXp(s, s.nowUtcMs))`.
  - `xpHeaderProvider` derives its level, into and next values from `totalXpProvider` instead of calling `totalXp` itself. Its behaviour and tests stay the same, and the streak still comes from the snapshot.
  - `youProgressProvider` (in the same file as `xpHeaderProvider`, or beside it) is a `Provider<AsyncValue<YouProgressData>>`. `YouProgressData` lives in `lib/domain/game/model/you_progress_data.dart` and holds `header` (`XpHeaderData`) and `totalXp` (int), with value equality.
- **Progress section** (`lib/ui/screens/you/progress_section.dart`, registered at `YouOrder.progress` with id `progress`):
  - **Content:** `LevelBadge(level)`, `XpBar(level, into, next)`, then three lines of text:
    - `gameXpProgress(into, next)`;
    - `gameTotalXp(total)`, "{total} XP total", decimal-formatted;
    - when the streak is above 0, the fire glyph with `gameLogStreakSemantics(count)` as visible text ("12-day logging streak"). It is hidden at 0, as on Home.
  - **Loading or error:** `SizedBox.shrink()`.
  - **Semantics:** one container label, `gameYouProgressSemantics(xpSemantics, total)`: "{xp}, {total} XP total". `xpSemantics` is the existing `XpHeader.semanticsLabel` output, which already includes the streak clause.
- **Awards preview** (`lib/ui/screens/awards/awards_preview_section.dart`, registered at `YouOrder.awards` with id `awards`):
  - **Card:** one tappable card (InkWell, `button: true` semantics, at least `AppSpacing.touchMin` tall) that pushes `AwardsScreen` onto the tab navigator.
  - **Card contents:**
    - the heading `gameAwardsTitle` ("Awards");
    - the count `gameAwardsCount(unlocked, total)`, "{unlocked} of {total} unlocked";
    - a row of up to 4 medals (`AwardMedal`, 48 px): the unlocked items with the newest `unlockedAt` first, then locked items in catalog order to fill the row;
    - a `NewDot` on each new item.
  - **Card semantics:** "Awards, {unlocked} of {total} unlocked", plus `gameAwardsNewCount(n)` ("{n} new", plural) when n > 0.
  - **Never writes:** viewing or building the preview never writes settings.
- **NewDot** (`lib/ui/widgets/new_dot.dart`): a 10-px `accent` (copper) circle with `Semantics(label: gameAwardNew)`, where `gameAwardNew` is "new". It is the only new use of `accent`.
- **Awards screen** (`lib/ui/screens/awards/awards_screen.dart`): a `ConsumerStatefulWidget` with a `Scaffold`, a `BackHeader(gameAwardsTitle)` and a 2-column grid.
  - **On open:** in `initState` it captures `previousOpenedAt = ref.read(settingsProvider).awardsShelfOpenedAt`. After the first frame it calls `markAwardsShelfOpened(ref.read(clockProvider).nowUtcMs())`. A `DataError` is logged in debug and ignored.
  - **Items:** it renders `shelfItems(unlocks, openedAt: previousOpenedAt, clock)` for the screen's lifetime, so dots seen on this visit stay visible until the user leaves. An award that unlocks while the screen is open is new.
  - **Each tile:**
    - an `AwardMedal(size 72, locked: !isUnlocked)`;
    - the title;
    - for a locked award, the condition in `inkSecondary`; for an unlocked one, `gameAwardUnlockedOn(date)` ("Unlocked {date}", `DateFormat.yMMMd(locale)`);
    - a `NewDot` when `isNew`.
  - **Locked look:** a locked medal is desaturated (the shader's `uLocked`, or the muted fallback) and wrapped in a greyscale `ColorFiltered` matrix.
  - **Tile semantics:** the tile is one `MergeSemantics`.
    - Unlocked: "{title}, unlocked {date}", with ", new" when new.
    - Locked: "{title}, locked, {condition}".
  - **Loading or error:** loading shows nothing; an error shows the existing generic load-failure text if one exists (`*LoadFailed`), else nothing.
- **Registration:** `lib/ui/screens/awards/register_awards.dart` defines `registerAwards(r)`, which adds both sections. Add one `registerAwards(r);` call to `buildRegistrations`.
- **l10n:** add these `game*` keys with `@` descriptions and typed `int` placeholders, then run `flutter gen-l10n` and commit the output:
  - `gameTotalXp`;
  - `gameYouProgressSemantics`;
  - `gameAwardsTitle`;
  - `gameAwardsCount`;
  - `gameAwardsNewCount`;
  - `gameAwardNew`;
  - `gameAwardUnlockedOn` (a String `date` placeholder);
  - `gameAwardsPreviewSemantics`;
  - `gameAwardTileUnlockedSemantics` and `gameAwardTileLockedSemantics`.

  Reuse `AwardCopy` and `AwardIcons` from Story 4.5.
- **Definition of done:**
  - No string literals in `ui/`.
  - AD-1 imports hold: `ui/` reads `state/` and `domain/**/model/` only.
  - Colour is never the only signal: "NEW" also has semantics, and locked tiles say "locked".
  - Layouts hold at 200% text on a 360dp-wide screen.
  - The `accent` dot is at least 3:1 against `surfaceRaised` and `pageBg` in every theme.

**Never:**

- Don't set `awardsShelfOpenedAt` from the preview, the celebration or anywhere other than `AwardsScreen`.
- Don't change the celebration queue, `seenAt`, the evaluator or the schema.
- Don't bundle award art (Story 4.7).
- Don't edit `YouScreen` or other features' screens beyond the one registration line.
- Don't persist XP (AD-2).

## I/O & Edge-Case Matrix

| Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----------|--------------|---------------------------|----------------|
| Fresh user | no unlocks, XP 0, streak 0 | Progress: badge 1, "0 / 100 XP", "0 XP total", no streak line; preview "0 of 18 unlocked", 4 locked medals, no dots | none |
| Progress | XP 3200, streak 12 | badge 8, "400 / 800 XP", "3,200 XP total", "12-day logging streak"; TalkBack "Level 8, 400 of 800 XP to level 9, 12-day logging streak, 3,200 XP total" | none |
| Never opened | 2 unlocked, `openedAt` null | both NEW in the preview and on the first shelf visit | none |
| Open shelf | `openedAt` null, open Awards at T | dots still visible this visit; `awardsShelfOpenedAt` = T; back and reopen: no dots | none |
| Later unlock | unlock at T2 > T | NEW in the preview and on the next shelf visit | none |
| Unlock while open | unlock arrives with the screen open | shown unlocked and NEW | none |
| Preview never writes | render You many times | `awardsShelfOpenedAt` unchanged | none |
| Shelf content | 3 unlocked, 15 locked | 18 tiles in catalog order; unlocked ones with "Unlocked Oct 23, 2026"; locked ones desaturated with their condition | none |
| Preview order | 5 unlocked | the 4 newest unlocked medals, newest first | none |
| Unknown row | a `retired-award` row | ignored; still 18 tiles; the count is unaffected | none |
| Save fails | `markAwardsShelfOpened` throws `DataError` | the screen renders normally | logged |
| 200% text | scale 2.0, 360dp | no overflow on You or Awards | none |

</intent-contract>

## Code Map

- `lib/ui/shell/registrations.dart` -- `YouOrder.progress` (0) and `YouOrder.awards` (10) already exist. `buildRegistrations` gets one `registerAwards(r);` line.
- `lib/ui/shell/shell_entries.dart:41-63` -- `YouSection(id, builder)` and `addYouSection`. `lib/ui/screens/you/you_screen.dart` renders the sections in order; no change is needed.
- `lib/ui/screens/categories/register_categories.dart` -- the pattern for a You section that pushes a screen onto the tab's navigator. `lib/ui/screens/categories/categories_screen.dart:64-70` -- the `Scaffold` + `BackHeader` layout.
- `lib/ui/screens/home/xp_header.dart` -- `XpHeader.semanticsLabel(l10n, data)` and the layout of the streak, glyph and `meta` text. Reuse the label; don't change the widget.
- `lib/ui/widgets/level_badge.dart` and `lib/ui/widgets/xp_bar.dart` -- the Story 4.3 widgets.
- `lib/state/game/xp_header_provider.dart` -- currently calls `totalXp` itself; switch it to `totalXpProvider`. Its test is `test/state/game/xp_header_provider_test.dart`.
- `lib/domain/game/model/xp_header_data.dart` -- the header model.
- `lib/data/repositories/award_repository.dart` -- `watchUnseen` (its error mapping and catalog sort) is the pattern for `watchAll`.
- `lib/state/celebration_queue.dart` -- `unseenAwardsProvider`, a `StreamProvider` with `retry: (_, _) => null`.
- `lib/ui/widgets/award_medal.dart` -- `AwardMedal(awardId, size, locked)`, which already has locked semantics.
- `lib/ui/theme/award_copy.dart` -- `AwardCopy.of(l10n, id)` gives `(title, condition)`. `lib/ui/theme/award_icons.dart` has the glyphs.
- `lib/state/settings/settings_provider.dart:82-89` -- `_commit`; add `markAwardsShelfOpened`. `lib/domain/settings/model/app_settings.dart:121` -- the `awardsShelfOpenedAt` field, with a `copyWith` that already supports it.
- `lib/domain/time/rules/local_time.dart` -- `localWallClock(utcMs, clock)`. `lib/state/budget/budget_views_provider.dart:148` -- the pattern for computing local dates in state.
- `lib/ui/screens/budgets/budgets_screen.dart:139` -- `DateFormat` with `l10n.localeName`, and the `MergeSemantics` tile pattern.
- `lib/ui/theme/app_colors.dart` -- `accent`, `inkSecondary`, `surfaceRaised` and `pageBg`. `lib/ui/theme/app_tokens.dart` -- `AppSpacing`, `AppRadius` and `AppIconSize`.
- **Tests:**
  - `test/support/budget_card_fixtures.dart` (`budgetHarness`), `test/support/test_database.dart`, `fixed_clock.dart`, `still_clock_tick.dart` and `contrast.dart`.
  - `test/ui/screens/you_screen_test.dart` and `test/ui/screens/home_xp_header_test.dart` -- the 4.3 patterns.
  - `test/ui/overlays/celebration_host_test.dart` -- inserting unlocks through the repository.

## Tasks & Acceptance

**Execution:**

- `lib/data/repositories/award_repository.dart` -- `watchAll`.
- `lib/state/settings/settings_provider.dart` -- `markAwardsShelfOpened`.
- `lib/domain/game/model/award_shelf_item.dart` and `you_progress_data.dart` -- the models.
- `lib/state/game/awards_shelf_provider.dart` -- `shelfItems`, `awardUnlocksProvider` and `awardsPreviewProvider`.
- `lib/state/game/total_xp_provider.dart` and `lib/state/game/xp_header_provider.dart` -- `totalXpProvider`, the header refactor, and `youProgressProvider`.
- `lib/ui/widgets/new_dot.dart` -- `NewDot`.
- `lib/ui/screens/you/progress_section.dart` -- the Progress section.
- `lib/ui/screens/awards/awards_preview_section.dart` and `awards_screen.dart` -- the preview and the shelf.
- `lib/ui/screens/awards/register_awards.dart` and `lib/ui/shell/registrations.dart` -- the registrations.
- `lib/l10n/app_en.arb`, then `flutter gen-l10n`.
- **Tests:**
  - `test/state/game/awards_shelf_provider_test.dart` -- `shelfItems`: catalog order, NEW with null, earlier and later `openedAt`, unknown ids, local dates.
  - `test/state/game/total_xp_provider_test.dart` -- the total, plus loading and error passing through. Keep `xp_header_provider_test` passing unchanged.
  - `test/data/repositories/award_repository_test.dart` -- `watchAll` order and emission.
  - `test/state/settings/settings_provider_test.dart` -- `markAwardsShelfOpened` persists.
  - `test/ui/screens/you_progress_test.dart` -- the progress matrix rows, semantics, and 200% text.
  - `test/ui/screens/awards_screen_test.dart` -- every awards matrix row through a real in-memory DB and `buildRegistrations`:
    - the You preview and the shelf;
    - opened-at capture and write;
    - the preview never writes;
    - tile semantics;
    - `NewDot` semantics and contrast;
    - a failed save;
    - 200% text with `checkGuidelines`.

**Acceptance Criteria:**

- Given the You tab in the running app (`buildRegistrations`), when it renders, then Progress is the first section and Awards the second, above Categories.
- Given the existing tests, when the story is done, then they pass, including `you_screen_test.dart`, `architecture_test.dart`, `ui_scan_test.dart`, `award_single_writer_test.dart` and `xp_header_provider_test.dart`.
- Given `flutter analyze`, when run, then there are no issues.

## Spec Change Log

## Review Triage Log

### 2026-10-23 — Review pass
- verdicts: 33 findings — high 0, medium 0, low 28, false 5, maybe-false 0
- findings:
  - `[low]` `[patch]` (verification-gap) The preview's catalog-order tie-break for an equal `unlockedAt` was untested, though one evaluation stamps every unlock with the same time. Fixed: a test with three same-time unlocks.
  - `[low]` `[reject]` (intent) Locked medals are greyed rather than shown as a true silhouette. The spec chose a greyscale `locked` medal, and real art arrives in Story 4.7.
  - `[false]` `[reject]` (intent) The dots stay for the visit (capture before write). That is the AC's "clears next time", recorded in Design Notes.
  - `[false]` `[reject]` (intent) NEW is judged on `awardsShelfOpenedAt`, not `seenAt`. The epic and AD-8 name `awardsShelfOpenedAt` explicitly.
  - `[low]` `[reject]` (intent) An unlock at the exact millisecond of the open is not NEW. That is a strict "after", as the epic words it.
  - `[low]` `[reject]` (intent) The new sections push Settings below the fold at 200%, so two tests had to scroll. `YouOrder` puts Progress and Awards first by design (Epic 1); only the tests changed.
  - `[low]` `[reject]` (intent) The Progress section is not tested with real ledger data in the app. The rules→provider path (`total_xp_provider_test`, `xp_header_provider_test`) and the provider→widget path are each covered.
  - `[false]` `[reject]` (intent) The header refactor relies on `requireValue`. Grouped with the blind-hunter finding.
  - `[low]` `[reject]` (intent) The Awards screen's loading and error states are untested. The spec chose "nothing" when no generic `*LoadFailed` exists; the open-recording part is patched below.
  - `[false]` `[reject]` (intent) The grid is built as rows, not a `GridView`. It is 2 columns, its tiles grow with text, and the order is tested.
  - `[low]` `[reject]` (blind) Shelf errors and loading show nothing. That is the spec's choice, and a DB read failure is not expected.
  - `[low]` `[patch]` (blind) A failed or pending read still recorded the open and cleared NEW. Fixed: the open is recorded only once the unlocks have data, with a test.
  - `[low]` `[reject]` (blind) A clock moved backwards or forwards skews NEW. That needs a manual device time change; the fix would add state for a rare case.
  - `[low]` `[reject]` (blind) `previousOpenedAt` may be read before settings load. `bootstrap` awaits `load()` before `runApp`; only a failed load leaves the default, and then a NEW dot on every unlock is harmless.
  - `[low]` `[reject]` (blind) `on Object catch` is too broad. `ui/` can't import `DataError` (AD-1), and other screens use the same pattern.
  - `[false]` `[reject]` (blind) The XP providers' `requireValue` is fragile. `gameSnapshotProvider` builds plain `AsyncValue`s, so `totalXpProvider` holds data exactly when the snapshot does, and `requireValue` can't throw there.
  - `[low]` `[reject]` (blind) The preview hides on error, losing the entry point. A DB read failure is not expected, and the app has no degraded-card pattern.
  - `[low]` `[reject]` (blind) Locked medals are greyed twice. The spec asks for both the `locked` medal and the greyscale filter; the cost is 18 layers at most.
  - `[low]` `[reject]` (blind) The Progress registration lives in the awards file. The spec puts both in `register_awards.dart`; this is cosmetic.
  - `[low]` `[reject]` (blind) The visible streak text reuses the semantics string, and the section imports the Home header for its label. Both strings are identical in English, and reusing the label keeps TalkBack consistent.
  - `[low]` `[reject]` (blind) `previewOf` uses an `indexOf` tie-break. It runs over 18 items, so the cost is negligible.
  - `[low]` `[reject]` (blind) Missing tests for preview NEW updates and non-UTC dates, and the l10n files absent from the diff. `shelfItems` covers NEW and local dates, and the generated files were left out of the review diff on purpose (regenerated by `gen-l10n`).
  - `[low]` `[patch]` (edge) The open was recorded while unlocks were loading. Grouped with the fix above.
  - `[low]` `[patch]` (edge) On error the screen gave no signal and still recorded the open. The open-recording part is fixed above; the empty render is the spec's choice.
  - `[low]` `[reject]` (edge) Failed settings load leaves `awardsShelfOpenedAt` null. Same as the blind-hunter finding.
  - `[low]` `[reject]` (edge) The preview shows every unlock as NEW when settings never loaded. Same root cause.
  - `[low]` `[reject]` (edge) A double tap pushes two Awards screens. That is the app-wide `push` pattern (Categories, Senders), and it is harmless.
  - `[low]` `[reject]` (edge) The preview disappears on error. Same as the blind-hunter finding.
  - `[low]` `[reject]` (edge) A clock moved backwards makes `openedAt` decrease. Same as the blind-hunter finding.
  - `[low]` `[reject]` (edge) An award unlocked while the shelf is open stays NEW on the next visit. Unlocks while that screen is open come only from a midnight or resume tick; re-marking on dispose or arrival would add lifecycle code for a rare case.
  - `[low]` `[reject]` (edge) The code catches `Object` where the spec says `DataError`. Same as the blind-hunter finding.
  - `[low]` `[reject]` (edge) The error state shows nothing. The spec allows this; the open-recording part is patched.
  - `[low]` `[reject]` (edge) `watchUnseen`'s error mapping was refactored into a helper. Behaviour is unchanged, and the shared helper removes duplication.

## Design Notes

- **Capture before write:** the AC says "set to now, so every visible NEW dot clears next time". Writing first and then reading the live value would clear the dots during the very visit that should show them, so the screen judges against the value it captured before writing.
- **One XP computation:** `totalXpProvider` lets the header and the You progress share one `totalXp` per snapshot. The evaluator keeps its own call, as Story 4.4 left it.
- **Preview content:** the epic doesn't fix the preview's contents. The 4 newest unlocks, padded with locked medals, give a returning user what changed and give a new user what's next. The count line answers "what have I earned".

## Verification

**Commands:**
- `flutter gen-l10n` -- expected: regenerates without errors.
- `flutter analyze` -- expected: No issues found.
- `flutter test` -- expected: all pass except the 4 known `test/tool/release_tag_test.dart` CLI failures, which also fail on the baseline.

## Auto Run Result

Status: done

**Summary:** The You tab now shows two new sections, Progress first and an Awards preview second, both above Categories.

- **Progress:** the level badge, the XP bar, "into / next XP", the total XP, and the logging streak (hidden at 0).
- **Awards preview:** "N of 18 unlocked" and up to 4 medals (the newest unlocks first, padded with locked medals in catalog order), with copper NEW dots. It opens the new Awards screen.
- **Awards screen:** all 18 awards in catalog order.
  - Unlocked awards show in colour with "Unlocked <date>".
  - Locked awards are greyed out and show their condition.
  - NEW dots are judged against the opened-at value captured before this visit, so they stay for the visit and clear next time.
  - `awardsShelfOpenedAt` is recorded only once the unlocks have loaded. The preview never writes it.
- **One XP computation:** `totalXpProvider` now feeds both the Home header and Progress.

**Files changed:**
- `lib/data/repositories/award_repository.dart` -- `watchAll`, with a shared error-mapping helper.
- `lib/state/settings/settings_provider.dart` -- `markAwardsShelfOpened`.
- `lib/domain/game/model/award_shelf_item.dart` and `you_progress_data.dart` -- the models.
- `lib/state/game/awards_shelf_provider.dart` -- `shelfItems`, `awardUnlocksProvider` and `awardsPreviewProvider`.
- `lib/state/game/total_xp_provider.dart` and `xp_header_provider.dart` -- `totalXpProvider`, the header moved onto it, and `youProgressProvider`.
- `lib/ui/widgets/new_dot.dart` -- the copper NEW dot.
- `lib/ui/screens/you/progress_section.dart` -- the Progress section.
- `lib/ui/screens/awards/awards_preview_section.dart`, `awards_screen.dart` and `register_awards.dart` -- the preview, the shelf and their registration.
- `lib/ui/shell/registrations.dart` -- one `registerAwards(r);` line.
- `lib/l10n/app_en.arb` and the generated files -- the new `game*` keys, plus two joiners for the NEW semantics.
- **Tests:**
  - New: `test/state/game/awards_shelf_provider_test.dart`, `total_xp_provider_test.dart`, `test/ui/screens/you_progress_test.dart` and `awards_screen_test.dart`.
  - Extended: `award_repository_test.dart` and `settings_provider_test.dart`.
  - Adapted to scroll at 200% text: `settings_screen_test.dart` and `sms_onboarding_settings_test.dart`.

**Review findings (33):**
- **Patched (4 low findings in 2 entries):**
  - The open is recorded only once the unlocks have data (3 findings).
  - A test for the same-time tie-break.
- **Deferred:** none.
- **Rejected as low (24):**
  - Silhouette versus greyscale is a spec decision.
  - A strict "after" for NEW.
  - Settings below the fold at 200% text.
  - Progress is not tested end to end.
  - Empty error and loading states (3 findings).
  - Clock skew (2 findings).
  - A settings load failure gives a null opened-at (3 findings).
  - `catch Object`, because `ui/` can't import `DataError` (2 findings).
  - The preview hides on error (2 findings).
  - The double greyscale.
  - Where the Progress registration lives.
  - Reusing the streak string.
  - The `indexOf` tie-break.
  - Missing preview and time-zone tests.
  - A double-tap push.
  - An unlock while the shelf is open stays NEW next visit.
  - The `watchUnseen` refactor.
- **Rejected as false (5):**
  - The clear timing (2 findings).
  - The NEW source.
  - The grid shape.
  - `requireValue` coupling, because the snapshot `AsyncValue`s are plain.

**Follow-up review recommended:** false. The pass patched only low entries.

**Verification:**
- `flutter gen-l10n` ran.
- `flutter analyze`: no issues.
- `flutter test`: everything passes except the 4 known `test/tool/release_tag_test.dart` CLI failures, which also fail on the baseline.
- The matrix audit found every row covered in `awards_screen_test.dart` and `you_progress_test.dart`.

**Residual risks:**
- An award that unlocks while the shelf is open still shows NEW on the next visit.
- Locked medals are a greyed medal, not a true silhouette. Revisit with the art in Story 4.7.
- The live-unlock tests in `awards_screen_test.dart` need one `runAsync` per write, through the `unlockLive` helper.
