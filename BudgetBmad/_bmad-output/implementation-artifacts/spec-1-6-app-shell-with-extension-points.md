---
title: 'Story 1.6: App shell with extension points'
type: 'feature'
created: '2026-10-17'
status: 'done'
route: 'dispatch'
baseline_commit: 'fbcc73df9dfa907649823a37bfd955fb81ad1b5e'
review_loop_iteration: 0
context:
  - '{project-root}/_bmad-output/implementation-artifacts/epic-1-context.md'
  - '{project-root}/_bmad-output/planning-artifacts/ux-designs/ux-BudgetMane-2026-10-15/DESIGN.md'
---

<frozen-after-approval reason="human-owned intent — do not modify unless human renegotiates">

## Intent

**Problem:** The app opens on a placeholder. Every later story needs a stable frame (a floating nav pill, Home and You tabs, back handling) and registries to plug tabs, Home slots, You sections and onboarding steps into, without editing shell files. Merging this story opens Lane B.

**Approach:** Build `AppShell` in `lib/ui/shell/`: one nested `Navigator` per registered tab inside an `IndexedStack`, under a glass nav pill rebuilt from GymMane's `_NavBar` and `GlassSurface`. Add Flutter-free generic registries in `lib/state/registries/` and Flutter-typed entries in `lib/ui/shell/`. A single composition root, `lib/ui/shell/registrations.dart`, is the one file later epics append to. Register only Home and You.

**Decisions (human, 2026-10-17):**
1. The pill gets GymMane's selection blob behind the active item. It slides to the new tab on a switch and can't be dragged. Its color is `inkPrimary` at 0.07 alpha in light and 0.10 in dark. GymMane's shader edge blur is deferred (see `deferred-work.md`).
2. Keep the full spec, about 2,600 tokens. It is one goal, and splitting it would leave the shell with nothing to render.

## Boundaries & Constraints

**Always:** `lib/state/registries/` imports only the Dart SDK (AD-1's import table gives `state/` no Flutter). All text comes from ARB keys prefixed `app*`, including "99+". Tokens come from Story 1.5 (`AppColors`, `AppTypography.navLabel`, `AppSpacing`, `AppRadius`, `AppIcon`). Each nav item hit area is at least 48×48. Tab state survives tab switches.

**Never:** Material `Icons.*`, emoji or drop shadows on the pill. A FAB, dead buttons or placeholder content in the Home or You slots. Registering Budgets, Inbox or Insights. Settings or theme switching (Story 1.8). The onboarding screen or command (Story 1.14). Editing `test/architecture_test.dart` or `BudgetBmad/`.

## I/O & Edge-Case Matrix

| Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----------|--------------|---------------------------|----------------|
| Badge zero | badge stream emits 0, or none supplied | no badge; semantics label is the tab label alone | N/A |
| Badge count | emits 5 / 150 | shows "5" / "99+" in `onReview` on `review`; TalkBack reads "Home, 5 messages need review" / "Home, 150 messages need review" | N/A |
| Badge singular | emits 1 | TalkBack reads "…, 1 message needs review" (ARB plural) | N/A |
| Back, sheet open | `showAppSheet` open over a tab | sheet closes; tab and stack unchanged | N/A |
| Back, pushed route | a route pushed on You's navigator | pops to You's root | N/A |
| Back, tab root | You at its root | switches to Home | N/A |
| Back, Home root | Home at its root | `SystemNavigator.pop` | N/A |
| Registry order | two items registered with orders 20 and 10 | returned 10 then 20 | duplicate id or duplicate order throws `ArgumentError` |
| Home slot reused | two widgets registered for one slot | N/A | throws `ArgumentError` |
| Keyboard open | `viewInsets.bottom > 0` | nav pill hidden | N/A |
| Blob slide | switching tabs | blob animates to the new item over a named duration; with "Remove animations" on it jumps | N/A |

</frozen-after-approval>

## Code Map

- `lib/main.dart` -- Replace `_PlaceholderHome` with `AppShell(registrations: buildRegistrations())` and wrap the app in `ProviderScope`. Before `runApp`, call `WidgetsFlutterBinding.ensureInitialized()`, `SystemChrome.setPreferredOrientations([portraitUp])` and `setEnabledSystemUIMode(SystemUiMode.edgeToEdge)` (GymMane `lib/main.dart` L19-26).
- `android/app/src/main/AndroidManifest.xml` -- Add `android:screenOrientation="portrait"` to the activity (at line 7) so the app never opens in landscape.
- `../GymMane/lib/app/app_shell.dart` -- Reference only; don't copy it. It uses a global `fit` route string, has no per-tab navigators, and every name in it is GymMane's.
  - Reuse the placement: `Positioned(left/right: 18, bottom: 18 + viewPaddingOf.bottom)`.
  - Reuse `PopScope(canPop:false)` + `SystemNavigator.pop()` at L243-260. Sheets are root routes, so they pop before the shell's `PopScope` runs.
  - Reuse the `AnnotatedRegion<SystemUiOverlayStyle>` with transparent bars at L261 and L477-495.
  - Reuse hiding the pill when the keyboard is open.
- `../GymMane/lib/app/app_shell.dart` `_LiquidPill` (L797-901) -- The blob's geometry is radius 24 with a vertical inset of 10. Port the slide only, without the drag handling.
- `../GymMane/lib/widgets/glass.dart` L290-340 `GlassSurface`, which uses `ClipRRect` → `BackdropFilter(blur 16)` → tint → top white gradient → hairline border. Port it as `GlassSurface` with the tint set to `colors.navBg`, which is already translucent. GymMane files carry no license header. Add a line to `CREDITS.md`'s "GymMane code (GPLv3)" section.
- `lib/ui/widgets/sheets/app_sheet.dart` -- `showAppSheet` already uses the root navigator (1.5 triage #10). The back tests drive it.
- `lib/ui/theme/*` -- `AppColors` has `navBg`, `ember`, `inkSecondary`, `review` and `onReview`. `AppTypography.navLabel` is 12/700. `AppSpacing.navClearance` is 96. Missing tokens go in the shell file as named constants: pill height 64, which keeps `16 + 64 ≤ 96`, and blur 16.
- `lib/l10n/app_en.arb` -- Remove `appPlaceholder`. Add `appTabHome` "Home", `appTabYou` "You", `appNavBadgeOverflow` "99+", and `appNavBadgeSemantics` "{tab}, {count, plural, =1{1 message needs review} other{{count} messages need review}}". Then run `flutter gen-l10n`.
- `test/widget_test.dart` -- Asserts the placeholder text. Change it to assert the title and that the shell shows the Home tab.

## Tasks & Acceptance

**Execution:**
- [x] `lib/state/registries/ordered_registry.dart` -- Add `OrderedRegistry<T>`: `register(id, order, T)`, an `entries` list sorted by order, and `ArgumentError` on a duplicate id or order. Also `SlotRegistry<S extends Enum, T>`: `register(slot, T)`, `operator [](slot)` returning `T?`, and `ArgumentError` when a slot is reused.
- [x] `lib/state/registries/onboarding_step_registry.dart` -- Add `typedef OnboardingWrite = Future<void> Function()`. Add `OnboardingStep<W>(id, order, W widget, OnboardingWrite? write)`, and `OnboardingStepRegistry<W>` over `OrderedRegistry` whose `steps` returns the steps sorted, writes included. The callback takes no arguments so that Story 1.14's command can run each write inside one zone-scoped `db.transaction`.
- [x] `lib/ui/shell/shell_entries.dart` -- Add `TabEntry(id, label: String Function(AppLocalizations), IconData regular, fill, WidgetBuilder root, Stream<int> Function(WidgetRef)? badgeCount)`, `enum HomeSlot { xpHeader, healthCard, reviewPrompt, totals, recent }`, `YouSection(id, WidgetBuilder)` and `AppRegistrations`, which holds the tab, Home slot, You section and onboarding registries.
- [x] `lib/ui/shell/registrations.dart` -- Add `buildRegistrations()`, the composition root. Give the tabs order constants Home 0, Budgets 10, Inbox 20, Insights 30, You 40, and register Home (`house`) and You (`user`). Its doc comment says that later epics add one `registerX(r)` call here.
- [x] `lib/ui/shell/app_shell.dart` -- `AppShell` is a `ConsumerStatefulWidget` with an `IndexedStack` of per-tab `Navigator`s and the matrix's back order. It also adds the overlay-style region, hides the pill when the keyboard is open, and sets `ShellInsets.scrollBottom(context)` to `navClearance + viewPaddingOf.bottom`.
- [x] `lib/ui/shell/nav_pill.dart`, `lib/ui/shell/glass_surface.dart` -- The pill, the sliding blob and the badge, per the matrix and Decision 1. The blob animates with an `AnimatedPositioned` and honours `MediaQuery.disableAnimationsOf`. Each item is wrapped in `Semantics(button, selected, label)` and fills an equal share of the width.
- [x] `lib/ui/screens/home/home_screen.dart`, `lib/ui/screens/you/you_screen.dart` -- Each is a `ListView` padded by `ShellInsets.scrollBottom`. Home walks `HomeSlot.values` and skips empty slots. You lists its sections in order.
- [x] `lib/main.dart`, `AndroidManifest.xml`, `lib/l10n/*`, `CREDITS.md`, `test/widget_test.dart` -- Make the changes in the Code Map.
- [x] `test/state/registries/*_test.dart`, `test/ui/shell/*_test.dart`, `test/ui/screens/*_test.dart` -- Cover every matrix row and every AC below. Register the onboarding test's two fake steps out of order. Drive back with `tester.binding.handlePopRoute()` and mock `SystemChannels.platform`.

**Acceptance Criteria:**
- Given the default registrations, when the app starts, then the pill shows Home then You with `nav-label` text. The active tab shows a Fill icon in `ember` and the inactive tab a Regular icon in `inkSecondary`.
- Given fake Home entries registered in reverse slot order, when Home renders, then they appear in `HomeSlot` order and empty slots add no widgets.
- Given two You sections registered out of order, when You renders, then they appear sorted.
- Given scrolled content, when it is laid out, then its bottom padding equals `navClearance` plus the gesture inset, and the pill's bottom edge sits above that inset.
- Given the nav pill, when it is checked against `androidTapTargetGuideline` and `labeledTapTargetGuideline`, then both pass.
- Given `flutter analyze` and `flutter test`, when they run, then they report zero issues and all tests pass.

## Implementation Notes

- **Implemented by a subagent** and verified here: `flutter analyze` reports no issues and `flutter test` passes 197 tests.
- **Choices the spec left open:**
  - The pill margin is GymMane's 18 (`kNavPillMargin`). With the pill at 64, the total of 82 stays under `navClearance`.
  - The blob is at most 72 wide.
  - The badge uses three named geometry constants.
  - Nav items use `FittedBox(scaleDown)`, so labels hold at 200% font scale.
  - While the keyboard is open the pill is hidden with `Visibility(maintainState: true)`, so badge subscriptions survive.
- **Outside the spec's file list:** `test/ui/theme/app_theme_test.dart` pumped the old placeholder. It now wraps the app in `ProviderScope` and passes registrations.
- **Review patches (triage #1–6):**
  - Registrations are built once in `main()` and passed to `BudgetManeApp`.
  - `ShellInsets` and `kNavPillMargin` moved to `shell_insets.dart`.
  - New tests cover the composition-root wiring, the overlay style per theme, the top and side list padding, and the glass tint and blur.
- **Left for the human:** `lib/state/.gitkeep` and `lib/ui/.gitkeep` are now redundant. The deletion policy blocks agents, so `git rm` them if wanted.

## Spec Change Log

## Review Triage Log

| # | Layer | Finding | Verdict | Route | Evidence |
|---|---|---|---|---|---|
| 1 | edge, blind | `BudgetManeApp.build` calls `buildRegistrations()` on every rebuild, and the shell has no `didUpdateWidget`, so it ignores every instance after the first | low | patch | `main.dart` `home: AppShell(registrations: buildRegistrations())`. Story 1.8 will rebuild the app on theme changes. Direct correction: build it once in `main()` and pass it in. |
| 2 | blind | `ShellInsets` lives in `app_shell.dart`, so screens import the whole shell and `registrations → screens → app_shell` forms an import cycle | low | patch | `home_screen.dart`/`you_screen.dart` import `../../shell/app_shell.dart` only for padding. Move `ShellInsets` and `kNavPillMargin` to `shell_insets.dart`; no new surface. |
| 3 | verification-gap | Composition-root wiring of Home slots and You sections is untested | medium | patch | Filed evidence: no test registers through `AppRegistrations` and then finds the widget in the shell. Add a shell-level test. |
| 4 | verification-gap, blind | System-bar overlay style per theme is untested | low | patch | Filed evidence: no test reads `AnnotatedRegion<SystemUiOverlayStyle>`. Add light and dark assertions. |
| 5 | verification-gap | `ShellInsets.scroll` top and side padding is unpinned | low | patch | Filed evidence: the tests assert only `.bottom`. Assert `.top` (the status-bar inset) and the sides (`marginMobile`). |
| 6 | verification-gap | The pill's glass tint and blur are untested | low | patch | Filed evidence: no test finds `GlassSurface`. Assert `tint == navBg` and `blur == kNavPillBlur` in light and dark. |
| 7 | verification-gap, blind | Startup orientation and edge-to-edge calls in `main()` are untested and unawaited | low | defer | Filed disposition: defer. Testing it needs a `configureSystemUi()` extraction. The manifest already locks orientation. |
| 8 | edge | Light theme on API 24–25: transparent nav bar with dark icons, which those versions can't draw, may leave white buttons on a light page | maybe-false | defer | `systemNavigationBarIconBrightness` needs API 26, and minSdk is 24. Settle it by running on an API 24/25 emulator to see whether Flutter's edge-to-edge adds a scrim. If true, medium. |
| 9 | edge, blind | Zero registered tabs divides by zero and causes a `RangeError` | false | reject | `buildRegistrations()` always registers Home and You. A loud failure on an unreachable state is correct. |
| 10 | edge, blind | Badge stream captured once in `initState` goes stale if its provider rebuilds; a single-subscription stream throws on remount | low | reject | The spec's Design Notes choose to call it once and read with `ref.read`. `Visibility(maintainState)` prevents a remount, and the fix would edit the spec. |
| 11 | edge | Badge stream error silently shows 0 | low | reject | No stream exists until Epic 3. Fixing it adds a branch. |
| 12 | edge | `setState` after an unmounted `await maybePop()` | low | reject | The shell is the app root and isn't disposed during back. Fixing it adds a guard for an undemonstrated state. |
| 13 | blind | Back switches to index 0, not to the tab with id `home` | low | reject | `TabOrder.home = 0` is the lowest order, so it fails only if someone registers a tab with a negative order. A lookup would also make `app_shell` import `registrations`. |
| 14 | blind | Per-tab navigators have no `HeroController` | low | reject | No `Hero` exists, and adding one needs controller state per navigator. |
| 15 | blind | Re-tapping the active tab doesn't pop to root, and switching tabs doesn't unfocus | low | reject | Neither is in DESIGN.md or EXPERIENCE.md. It would be a new feature. |
| 16 | blind | Badge semantics are Inbox-specific but available to every tab | low | reject | The AC fixes this wording, and only Inbox will carry a badge. |
| 17 | blind | Visible and spoken counts are formatted differently | false | reject | Visible counts above 99 show "99+", so no number with grouping digits is ever displayed. TalkBack reads the raw integer correctly. |
| 18 | blind | "99+" defined in both ARB and `kNavBadgeMax` | low | reject | Changing the cap is unlikely, and a placeholder adds ARB surface. |
| 19 | blind | Tab roots don't avoid the keyboard | low | reject | No tab root has a text field. Sheets and pushed pages handle their own insets. |
| 20 | blind | `AppRegistrations` lacks `addHomeSlot` and `addOnboardingStep` | low | reject | Cosmetic. The registries' own `register` is the entry point, and the fix adds public surface. |
| 21 | blind | `FittedBox(scaleDown)` cancels large font scale in the pill | low | reject | Per the definition of done, the layout must hold at 200%, and it does. The GymMane pattern is the same. |
| 22 | blind | `TickerMode`, back from a route pushed on Home, and `PopScope` inside a tab are untested; the order test is tautological | low | reject | The matrix's back rows are covered. The rest are framework behaviour or cosmetic. |

## Design Notes

- **Registry split:** generic ordering lives in Flutter-free `state/registries` (onboarding writes must reach Story 1.14's `state/commands`). Widget-typed entries live in `ui/shell`. Dart has no auto-discovery, so `registrations.dart` is the only file later epics touch. Appending one line each keeps the conflicts between lanes trivial.
- **Badge stream:** `badgeCount(ref)` is called once per tab in `initState`/`didChangeDependencies`, not in `build`, and then rendered with a `StreamBuilder`. Inbox (Epic 3) will pass `(ref) => ref.read(reviewCountProvider.stream)`.
- **Back order:** sheets close first because they are root-navigator routes above the shell. The shell's `PopScope` handles only the tab stack.

## Verification

**Commands:**
- `flutter gen-l10n` -- expected: regenerates `lib/l10n/app_localizations*.dart` without errors.
- `flutter analyze` -- expected: "No issues found!"
- `flutter test` -- expected: all pass.
