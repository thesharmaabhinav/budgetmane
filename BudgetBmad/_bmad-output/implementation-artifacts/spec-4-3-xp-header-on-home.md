---
title: 'Story 4.3: XP header on Home'
type: 'feature'
created: '2026-10-22'
status: 'done'
baseline_revision: '1d6258f47c10de1e2b0dae0438a55793c375f2bb'
review_loop_iteration: 0
followup_review_recommended: false
context:
  - '{project-root}/_bmad-output/implementation-artifacts/epic-4-context.md'
warnings: ['oversized']
deferred: []
---

<intent-contract>

## Intent

**Problem:** Story 4.2 derives XP, level and the logging streak, but nothing shows them. FR26–FR28 need the level, XP progress and logging streak on Home every time the app opens.

**Approach:** Add a pure `XpHeaderData` model and an `xpHeaderProvider` derived from `gameSnapshotProvider` with the 4.2 rules. Build the reusable widgets `XpBar` and `LevelBadge` and compose them into an `XpHeader`. Register it in Home's existing `HomeSlot.xpHeader` slot. The header has `game*` l10n, TalkBack labels, a 400ms bar animation, a 900ms level-up pulse and reduce-motion handling.

## Boundaries & Constraints

**Always:**

- **Model and state:**
  - `lib/domain/game/model/xp_header_data.dart`: a `final class XpHeaderData` with `level`, `xpIntoLevel`, `xpForNextLevel` and `logStreak`, all `int`, with value `==`, `hashCode` and `toString`. It has no imports from `rules/`.
  - `lib/state/game/xp_header_provider.dart`: `xpHeaderProvider = Provider<AsyncValue<XpHeaderData>>`, built as `ref.watch(gameSnapshotProvider).whenData(...)`.
    - It computes `xp = totalXp(s, s.nowUtcMs)`, then `level(xp)`, `xpIntoLevel(xp)` and `xpForNextLevel(xp)`, and `logStreak(s)`.
    - Errors (including a `StateError` from `totalXp`) pass through as `AsyncError`.
    - Nothing is persisted (AD-2).
- **`LevelBadge` (`lib/ui/widgets/level_badge.dart`):**
  - **Look:** an `ember` circle with the level number in `AppTypography.display` in `onEmber`, formatted with `NumberFormat.decimalPattern(l10n.localeName)`. The circle is at least 56 logical px across and grows with the text (padding `AppSpacing.s2`), so it holds the number at 200% text scale.
  - **Pulse:** a scale of 1.0 → 1.15 → 1.0 (ease in, then ease out) over `AppMotion.levelUp` (900ms). It plays only when `didUpdateWidget` sees `level > oldWidget.level`, and only when `MediaQuery.disableAnimationsOf(context)` is false. It never plays on first build or on a level drop.
  - **Tests:** expose a `static const Key` for tests and a `@visibleForTesting` `scale` getter on its state.
- **`XpBar` (`lib/ui/widgets/xp_bar.dart`):**
  - **Look:** 6px tall, a `mutedFill` track, an `accent` fill and `AppRadius.full` corners, painted the way `HealthBar` paints.
  - **Input:** `level`, `xpIntoLevel` and `xpForNextLevel`. The bar animates a continuous position `p = level + xpIntoLevel / xpForNextLevel` and paints `p − floor(p)`. When it lands exactly on a new level it shows that level's fraction, so `xpIntoLevel` 0 shows empty.
  - **Animation:**
    - Any change animates from the currently shown position to the new one over `AppMotion.xpFill` (400ms) with `Curves.easeOut`, in both directions.
    - Crossing a level wraps the bar through full to empty (or empty to full when going down) instead of sliding backwards.
    - A change mid-animation retargets from the current position.
    - With reduce motion the bar jumps.
    - There is no message or other effect on a drop.
- **`XpHeader` (`lib/ui/screens/home/xp_header.dart`):** a `ConsumerWidget` watching `xpHeaderProvider`. While loading or on error it renders `SizedBox.shrink()`; the health card already reports load failures.
  - **Layout:** a top padding of `AppSpacing.s4`, then a Row of `LevelBadge` and an `Expanded` Column. The column holds the `XpBar`, then a `Wrap` of:
    - the progress text `l10n.gameXpProgress(into, next)` in `AppTypography.meta` in `inkSecondary` (e.g. "400 / 800 XP");
    - the streak: `PhosphorIconsRegular.fire` at `AppIconSize.small` in `inkPrimary` plus the decimal-formatted streak in `meta`. It is shown only when `logStreak > 0`.
  - **Semantics:** the whole header is one `Semantics(container: true, label: …, excludeSemantics: true)`. A static `XpHeader.semanticsLabel(AppLocalizations, XpHeaderData)` builds:
    - `gameXpSemantics`: "Level {level}, {into} of {next} XP to level {nextLevel}";
    - and, when the streak is above 0, joined by `gameXpSemanticsWithStreak` ("{xp}, {streak}"), the plural `gameLogStreakSemantics`: "{count, plural, =1{1-day logging streak} other{{count}-day logging streak}}".

    Example: "Level 8, 400 of 800 XP to level 9, 12-day logging streak".
- **Registration:** `lib/ui/screens/home/register_xp_header.dart` defines `registerXpHeader(r)`, which registers `HomeSlot.xpHeader` exactly as `register_health_card.dart` does. Add one `registerXpHeader(r);` line to `buildRegistrations` in `lib/ui/shell/registrations.dart`.
- **l10n:** add `gameXpProgress`, `gameXpSemantics`, `gameLogStreakSemantics` and `gameXpSemanticsWithStreak` to `lib/l10n/app_en.arb` with `@` descriptions. Use typed `int` placeholders with `"format": "decimalPattern"` where shown as numbers. Run `flutter gen-l10n` and commit the output.
- **Definition of done:**
  - No string literals in `ui/`.
  - Colour is never the only signal: the text carries the numbers.
  - The layout holds at 200% text scale.
  - The fill (`accent` on `mutedFill`) is at least 3:1, and the meta text is at least 4.5:1 on the page background, in light, dark and amoled.
  - AD-1 imports hold: `ui/` reaches only `state/` and `domain/**/model/`.

**Never:**

- Don't add awards, celebrations, haptics, or the You-screen sections (Stories 4.4–4.6).
- Don't persist XP or level, and don't add new providers beyond `xpHeaderProvider`.
- Don't edit other features' screens; only add the registration line.

## I/O & Edge-Case Matrix

| Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----------|--------------|---------------------------|----------------|
| Level 8 example | total XP 3200, streak 12 | badge "8", text "400 / 800 XP", flame "12"; TalkBack "Level 8, 400 of 800 XP to level 9, 12-day logging streak" | none |
| Fresh user | XP 0, streak 0 | badge "1", "0 / 100 XP", empty bar, no streak; TalkBack "Level 1, 0 of 100 XP to level 2" | none |
| Streak 1 | streak 1 | "…, 1-day logging streak" | none |
| Thousands | XP 4600 (L10, 100/1000) | "100 / 1,000 XP" | none |
| XP up | 3200 → 3240 | bar animates 0.50 → 0.55 over 400ms; no pulse | none |
| Level up | 3550 (L8) → 3650 (L9) | bar wraps through full to the new fraction over 400ms; badge pulses for 900ms | none |
| Correction down | 3650 → 3550 | bar animates down, wrapping back; badge shows 8; no pulse, no message | none |
| Reduce motion | disableAnimations, XP up and level up | bar jumps; no pulse | none |
| Loading / error | provider loading or `AsyncError` | header renders nothing | no crash |
| 200% text | text scale 2.0, 360 dp wide | no overflow; badge grows | none |

</intent-contract>

## Code Map

- `lib/ui/shell/shell_entries.dart:39` -- `enum HomeSlot { xpHeader, healthCard, … }`. `xpHeader` already exists and is first. `AppRegistrations.homeSlots` is a `SlotRegistry` whose `register` throws when a slot is filled twice.
- `lib/ui/screens/home/register_health_card.dart` -- the registration pattern to copy.
- `lib/ui/shell/registrations.dart:70-80` -- `buildRegistrations`; add `registerXpHeader(r);` next to `registerHealthCard(r);`.
- `lib/ui/screens/home/home_screen.dart` -- renders the slots in enum order inside a ListView. No change.
- `lib/ui/screens/home/health_card.dart` -- `ConsumerWidget` loading and error handling, `surfaceRaised`, `AppSpacing.s4` top padding.
- `lib/ui/widgets/health_bar.dart` -- the `AnimationController`, `didUpdateWidget` retargeting from `_ratio.value`, the `CustomPainter` with `mutedFill` track and RRect fill, the `Semantics(container, label, excludeSemantics)` pattern, the static `semanticsLabel(l10n, data)`, and static test keys.
- `lib/ui/animation/damage_shake.dart` -- the single-controller pulse pattern (`forward(from: 0)`, `AnimatedBuilder`, a test getter).
- `lib/ui/widgets/budget_card.dart:67` -- the `PhosphorIconsRegular.fire` and streak-number `Row` pattern.
- `lib/ui/theme/app_tokens.dart:100-101` -- `AppMotion.xpFill` (400ms) and `levelUp` (900ms), which have no doc comments; add one-line docs and `xpFillCurve = Curves.easeOut`. Also `AppSpacing`, `AppRadius.full` and `AppIconSize`.
- `lib/ui/theme/app_colors.dart` -- `context.colors` gives `ember`, `onEmber`, `accent`, `mutedFill`, `inkPrimary`, `inkSecondary` and the page background.
- `lib/ui/theme/app_typography.dart` -- `AppTypography.display`, documented as the level number, and `meta`.
- `lib/state/budget/home_health_provider.dart` and `lib/state/budget/budget_views_provider.dart:39` -- the `whenData` provider pattern. `lib/state/game_snapshot_provider.dart` is the source.
- `lib/domain/game/rules/xp.dart:56` (`totalXp`), `lib/domain/game/rules/level.dart` (`level`, `xpIntoLevel`, `xpForNextLevel`) and `lib/domain/game/rules/terms.dart` (`logStreak`) -- the 4.2 and 4.1 rules. Only `state/` may import them.
- `lib/l10n/app_en.arb` -- conventions: `…Semantics` keys, `@` descriptions, plurals (`budgetStreakSemantics` at about line 669), and joiners (`budgetSemanticsWithNote`). There are no `game*` keys yet.
- **Tests:**
  - `test/support/budget_card_fixtures.dart:69` -- `budgetHarness(child, {disableAnimations})`.
  - `test/ui/widgets/health_bar_test.dart` -- animation and 200% test style.
  - `test/ui/screens/home_health_test.dart` -- DB and slot integration, `checkGuidelines` at 2.0 scale.
  - `test/support/contrast.dart` -- `contrastRatio`.
  - `test/support/still_clock_tick.dart`, `onboarded.dart` and `fixed_clock.dart`.
  - `test/ui/screens/home_screen_test.dart` -- slot order.

## Tasks & Acceptance

**Execution:**

- `lib/domain/game/model/xp_header_data.dart` -- the model. `ui/` may only read models.
- `lib/state/game/xp_header_provider.dart` -- the provider, the one place that turns the snapshot into header data.
- `lib/ui/theme/app_tokens.dart` -- doc comments on `xpFill` and `levelUp`, and add `xpFillCurve`.
- `lib/ui/widgets/xp_bar.dart` -- `XpBar` with its painter, continuous wrap animation and reduce motion.
- `lib/ui/widgets/level_badge.dart` -- `LevelBadge` with the pulse.
- `lib/ui/screens/home/xp_header.dart` -- `XpHeader` with layout, semantics and loading/error handling.
- `lib/ui/screens/home/register_xp_header.dart` and `lib/ui/shell/registrations.dart` -- fill the `xpHeader` slot.
- `lib/l10n/app_en.arb`, then `flutter gen-l10n` -- the four `game*` keys and the generated `lib/l10n/app_localizations*.dart`.
- **Tests:**
  - `test/state/game/xp_header_provider_test.dart` -- from a `GameSnapshot` override, check the data matches the 4.2 rules (including the level-8 example), and that loading and error pass through.
  - `test/ui/widgets/xp_bar_test.dart` -- check:
    - the fraction painted;
    - a 400ms animation up and down;
    - the wrap on a level up;
    - retargeting mid-animation;
    - reduce motion jumps;
    - the 200% layout.
  - `test/ui/widgets/level_badge_test.dart` -- check:
    - the number;
    - a 900ms pulse on a level up only;
    - no pulse on first build, a level drop or reduce motion;
    - the 200% size growth.
  - `test/ui/screens/home_xp_header_test.dart` -- check:
    - the matrix rows through the provider override;
    - `semanticsLabel` strings (streak 0, 1, 12);
    - the header renders first on Home via the registry;
    - loading and error render nothing;
    - 2.0 scale with `checkGuidelines`;
    - contrast ratios in every theme.

**Acceptance Criteria:**

- Given the existing tests, when the story is done, then they pass unchanged, including `home_screen_test.dart` slot order and `test/architecture_test.dart`.
- Given `flutter analyze`, when run, then there are no issues.

## Spec Change Log

## Review Triage Log

### 2026-10-22 — Review pass
- verdicts: 26 findings — high 0, medium 2, low 16, false 8, maybe-false 0
- The verification-gap reviewer reported no findings.
- findings:
  - `[low]` `[reject]` (intent) No end-to-end test links a real snapshot change to the header animation. The provider is a plain `whenData`, so each half is tested: rules to data in the provider test, and data to widget through the `Notifier` override that updates without remounting. The real app path also renders it in `all_transactions_screen_test`.
  - `[low]` `[reject]` (intent) "Always on Home" is shown only indirectly. The registration is asserted, and the full app (`buildRegistrations`) renders the header in `all_transactions_screen_test`.
  - `[low]` `[reject]` (intent) The visible streak is hidden at 0. That is a spec decision recorded in Design Notes, so the fix would be a spec edit.
  - `[false]` `[reject]` (intent) "Copper" is implemented as `accent`. DESIGN.md defines `accent` as copper (#9E4E27 / #D9A184).
  - `[low]` `[reject]` (intent) The header shows nothing while loading or on error. Grouped with the blind-hunter finding on silent failures.
  - `[false]` `[reject]` (intent) "Remove animations" is read as `MediaQuery.disableAnimations`. That is the codebase convention (HealthBar) and the OS "Remove animations" switch.
  - `[false]` `[reject]` (intent) The wrap animation is the spec's own design. It is a refinement inside the AC's "animates over 400ms", not a divergence.
  - `[low]` `[patch]` (intent) Accessibility is checked against light theme tokens only. The contrast unit test already covers all three themes; badge contrast was added. Grouped with the blind-hunter contrast finding.
  - `[false]` `[reject]` (intent) There is no hook for sequencing the pulse before a celebration. That is Story 4.5's scope by the epic.
  - `[medium]` `[patch]` (blind) A multi-level jump strobes the bar through several wraps in 400ms. Fix: the sweep is capped at one level span, with tests for jumps of 3 up and 3 down.
  - `[low]` `[patch]` (blind) There are no asserts for `xpForNextLevel > 0` or `0 ≤ into < next`. Fix: asserts in `XpBar` and `XpHeaderData`.
  - `[low]` `[reject]` (blind) No TalkBack announcement on a level-up. The AC requires the label only. Announcements belong to the celebration (Story 4.5, UX-DR41), and this would add surface beyond the story.
  - `[low]` `[reject]` (blind) The header vanishes silently on error and loses widget state on recovery. The spec chose an empty render on error, and the health card reports snapshot errors. The one XP-only error (a missing limit, `StateError`) also breaks the budget views, so the health card shows it too.
  - `[low]` `[reject]` (blind) The semantics join `"{xp}, {streak}"` builds a sentence from fragments. It follows the existing `budgetSemanticsWithNote` convention, and the app ships English only.
  - `[false]` `[reject]` (blind) The header recomputes on every clock tick. `clockTickProvider` ticks only at local midnight, on resume and on time changes, and XP really does change at midnight (days end).
  - `[low]` `[patch]` (blind) The provider test is tautological. Fix: hard-coded catalog values, an exact boundary (3600 gives level 9, 0 / 900), and the streak cases for yesterday and neither day.
  - `[low]` `[patch]` (blind) There is no dark or amoled header coverage, and the badge text isn't checked. Fix: `onEmber` on `ember` ≥ 3:1 in all three themes.
  - `[false]` `[reject]` (blind) Large levels at large text scale are untested. A 4-digit level needs more than 49,000,000 XP; at about 9,000 XP a year a level stays at 2 digits for decades, and 2 digits at 2.0 scale is tested.
  - `[false]` `[reject]` (blind) The spec file is untracked. The workflow commits it at finalize.
  - `[low]` `[patch]` (blind) A comment in `all_transactions_screen_test` gives the wrong reason. Fix: reworded.
  - `[medium]` `[patch]` (edge) A multi-level jump flickers the bar. Same as the blind-hunter finding.
  - `[low]` `[patch]` (edge) `xpForNextLevel` 0 gives NaN. Same as the asserts finding.
  - `[low]` `[reject]` (edge) A wide number's box diagonal exceeds the circle. Glyph ink sits inside the box, and the 200% test confirms the text stays within the circle for realistic 2-digit levels.
  - `[false]` `[reject]` (edge) An unbounded badge squeezes the Row. It needs an unreachable 4-digit level; level 10 at 2.0 on 360dp passes with no overflow.
  - `[low]` `[reject]` (edge) A brief error loses badge and bar state. Same as the blind-hunter finding on silent failures.
  - `[low]` `[reject]` (edge) The AC says existing tests "pass unchanged", yet two changed. Both changes follow from filling the slot (a probe into a filled slot, and the fold). The fix would be a spec edit; the result section records it.

## Design Notes

- **Level number style:** the AC and `AppTypography.display`'s doc both say `display`. DESIGN.md's `level-badge` token says `headline`, so `display` wins. No badge diameter is specified: 56 px is the smallest circle that fits two digits of `display`.
- **Hidden zero streak:** the streak is hidden at 0 so the visual matches TalkBack, which drops the clause at 0.
- **Continuous position:** `p = level + fraction` makes a level-up a forward fill through the boundary and a correction a backward slide. A plain tween between fractions would look like a drop at every level-up.
- **Cost:** the provider runs `totalXp` once per snapshot emit (Riverpod memoizes). Story 4.2 deferred measuring that cost on a device; it is still open, now that the header triggers it.

## Verification

**Commands:**
- `flutter gen-l10n` -- expected: regenerates `lib/l10n/app_localizations*.dart` without errors.
- `flutter analyze` -- expected: No issues found.
- `flutter test` -- expected: all pass except the 4 known `test/tool/release_tag_test.dart` CLI failures, which also fail on the baseline (`dart run` build hooks in this environment).

## Auto Run Result

Status: done

**Summary:** Home's `xpHeader` slot now shows:
- the level in an ember badge;
- a 6px copper XP bar, which animates over 400ms in both directions, wraps through level boundaries and moves at most one level per animation;
- "into / next XP" in `meta`;
- the logging streak with a Phosphor flame, hidden at 0.

It is fed by `xpHeaderProvider`, which applies the 4.2 rules to `gameSnapshotProvider`. A level-up pulses the badge for 900ms. With reduce motion the bar jumps and the badge doesn't pulse. TalkBack reads one label, for example "Level 8, 400 of 800 XP to level 9, 12-day logging streak".

**Files changed:**
- `lib/domain/game/model/xp_header_data.dart` -- the header model, with asserted invariants.
- `lib/state/game/xp_header_provider.dart` -- turns the snapshot into header data.
- `lib/ui/widgets/xp_bar.dart` -- `XpBar` and its painter, with continuous-position animation.
- `lib/ui/widgets/level_badge.dart` -- `LevelBadge` with the pulse.
- `lib/ui/screens/home/xp_header.dart` and `register_xp_header.dart` -- the header and its slot registration.
- `lib/ui/shell/registrations.dart` -- one `registerXpHeader(r);` line.
- `lib/ui/theme/app_tokens.dart` -- `xpFill` and `levelUp` docs, and `xpFillCurve`.
- `lib/l10n/app_en.arb` and the generated `app_localizations*.dart` -- four `game*` keys.
- New tests: `test/state/game/xp_header_provider_test.dart`, `test/ui/widgets/xp_bar_test.dart`, `test/ui/widgets/level_badge_test.dart` and `test/ui/screens/home_xp_header_test.dart`.
- Existing tests adapted because the slot is now filled (the AC said "pass unchanged"):
  - `test/ui/shell/app_shell_test.dart` -- the probe uses bare registrations, because `buildRegistrations()` now fills `xpHeader`.
  - `test/ui/screens/all_transactions_screen_test.dart` -- scrolls "See all" into view.
  - `test/ui/screens/home_recent_test.dart` -- "two deletes queue two snackbars" got a taller test surface. The header pushed the second row's Delete under the first snackbar. Both rows share one fixed timestamp, so their order is random, and the test failed about half the time. It passed 6 of 6 on the baseline worktree, failed 2–3 of 4 before the fix, and passed 8 of 8 after.

**Review findings (26):**
- **Patched (7 findings in 5 entries):** 1 medium entry (the multi-level jump strobe, found by two reviewers) and 4 low entries:
  - asserts on the invariants;
  - a non-tautological provider test;
  - badge contrast;
  - a test comment.
- **Rejected as low (11):**
  - no end-to-end snapshot animation test;
  - indirect "always on Home" evidence;
  - the streak hidden at 0 (a spec decision);
  - no TalkBack announcement on level-up (Story 4.5's scope);
  - empty render on error (twice);
  - the semantics fragment join (existing convention);
  - the text box diagonal;
  - error recovery losing state;
  - the "unchanged tests" claim, recorded above.
- **Rejected as false (8):**
  - copper is `accent`;
  - the reduce-motion flag;
  - the wrap animation is the spec's design;
  - the celebration hook (Story 4.5);
  - recompute per clock tick (ticks are rare);
  - 4-digit levels (unreachable);
  - the untracked spec (committed now);
  - the unbounded badge (unreachable).
- The verification-gap reviewer reported no findings.

**Follow-up review recommended:** false. Only one medium entry was patched, and its fix has direct tests sampling the painted fraction.

**Verification:**
- `flutter gen-l10n` produced no further changes.
- `flutter analyze`: no issues.
- `flutter test`: everything passes except the 4 known `test/tool/release_tag_test.dart` CLI failures, which also fail on the baseline.

**Residual risks:**
- The on-device cost of `totalXp`, deferred from Story 4.2, is still unmeasured, and it now runs on each snapshot emit while Home is shown.
- On a level-up that also unlocks a `level-*` award, the badge pulse comes first and the celebration follows; Story 4.5 has to sequence that.
