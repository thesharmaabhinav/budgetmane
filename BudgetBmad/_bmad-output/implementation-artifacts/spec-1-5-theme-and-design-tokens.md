---
title: 'Story 1.5: Theme and design tokens'
type: 'feature'
created: '2026-10-17'
status: 'done'
route: 'dispatch'
baseline_commit: '72226f3e5d02cd0d9b0342aa908dd06d576e431d'
review_loop_iteration: 0
context:
  - '{project-root}/_bmad-output/implementation-artifacts/epic-1-context.md'
  - '{project-root}/_bmad-output/planning-artifacts/ux-designs/ux-BudgetMane-2026-10-15/DESIGN.md'
---

<frozen-after-approval reason="human-owned intent — do not modify unless human renegotiates">

## Intent

**Problem:** Every later UI story needs one shared set of colors, type, spacing, radius and motion tokens and the shared button, FAB, sheet and icon widgets. Without them, screens hard-code values and drift from DESIGN.md.

**Approach:** Port GymMane's `GymColors` theme extension and `AppTheme` into `lib/ui/theme/` and rebuild them on DESIGN.md's tokens for light, dark and AMOLED. Add typography, spacing, radius and motion constants, the shared buttons and FAB, a blurred-scrim sheet and a Phosphor icon helper. Wire light and dark into `MaterialApp` with `ThemeMode.system`. Choosing a theme in Settings comes in Story 1.8.

**Decisions (human, 2026-10-17):** (1) The eight extra user-category swatches are these light/dark pairs, measured as minimum contrast on the four light surfaces / on all dark and AMOLED surfaces: `rose #D2404C/#F07A82` (3.76/5.27), `amber #B26A2E/#E0A06A` (3.45/6.34), `olive #7C8A1E/#BCCB5A` (3.12/7.98), `emerald #2E9466/#6FD3A2` (3.11/7.76), `cyan #1B8FA8/#5CC8DE` (3.11/7.26), `indigo #5B6CD1/#98A4EC` (3.82/5.97), `plum #B054B8/#D894DD` (3.58/6.20), `slate #6E7F8E/#A3B1BD` (3.38/6.46). This spec is their record; DESIGN.md stays unchanged until a correct-course. (2) Keep the full spec (~2000 tokens): it is one goal, with no part that ships separately.

## Boundaries & Constraints

**Always:** Hex values match DESIGN.md frontmatter exactly. AMOLED uses its `-amoled` value where one exists and the dark value otherwise. Fonts and icons are bundled (AD-10). `ui/` imports only Flutter, `phosphoricons_flutter`, `l10n/` and `ui/` (AD-1). Shared widgets take their user-visible text as parameters, so `ui/` has no user-facing literals. Every tappable widget has a hit area of at least 48dp.

**Never:** Material `Icons.*` or emoji as icons. Drop shadows other than `emberShadow` under the FAB. Settings or provider wiring (Story 1.8). Shell or nav pill (Story 1.6). Editing `BudgetBmad/` or DESIGN.md.

## I/O & Edge-Case Matrix

| Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----------|--------------|---------------------------|----------------|
| Light contrast | each light `cat-*` and swatch | ≥ 3:1 against `page-bg`, `surface-base`, `surface-raised`, `surface-raised-2` | test fails |
| AMOLED fallback | token with no `-amoled` value (e.g. `nav-bg`, `ink-primary`) | equals the dark value | N/A |
| Icon request | an icon at 20/24/32, active or not | Regular glyph when inactive, Fill when active; size is one of the three | other sizes can't be expressed |
| Sheet open/close | `showAppSheet` | enters 300ms decelerate, exits 200ms accelerate over a blurred scrim | N/A |

</frozen-after-approval>

## Code Map

- `../GymMane/lib/theme/app_colors.dart` -- `GymColors extends ThemeExtension` with `light/dark/amoled`, `copyWith`, `lerp`, and the `context.gc` extension. Port the pattern under DESIGN.md token names. GymMane's `emberShadow` (light `0x1F1A1713`, dark/AMOLED `0x80000000`) is the only shadow token.
- `../GymMane/lib/theme/app_theme.dart` -- `AppTheme._build(brightness, colors)` and the `d`/`f`/`s` text helpers. Port them; drop the time-picker theme.
- `../GymMane/lib/widgets/glass.dart` -- `showAppSheet`, `_GlassSheetRoute`, `_BlurBarrier` (`kSheetBlur = 14`). Port the sheet route and blur barrier only. Leave out dialogs, the `_GlassCount` hand-off and `EdgeBlur` (which needs a shader asset).
- GymMane theme files carry no license header. Credit the ported code in `CREDITS.md` under a new "GymMane code (GPLv3)" section.
- `lib/main.dart` -- `theme: ThemeData(fontFamily: 'Nunito')`. Replace it with `AppTheme.light`/`AppTheme.dark` and `ThemeMode.system`. `test/widget_test.dart` must still pass.
- `pubspec.yaml` -- Nunito 400–900 is already bundled and `phosphoricons_flutter 1.1.1` is already a dependency, so no pubspec change. Icons are `PhosphorIconsRegular.x` / `PhosphorIconsFill.x` (fonts `PhosphorRegular`/`PhosphorFill`, package `phosphoricons_flutter`).
- Flutter 3.47.7 `ModalBottomSheetRoute(sheetAnimationStyle: AnimationStyle(duration, reverseDuration, curve, reverseCurve))` honours both curves.
- `test/architecture_test.dart` -- already allows `ui/` → Flutter and third-party UI packages. Do not edit it.
- `lib/ui/` -- holds only `.gitkeep`; leave it in place.

## Tasks & Acceptance

**Execution:**
- [x] `lib/ui/theme/app_colors.dart` -- `AppColors` ThemeExtension with every DESIGN.md color token (camelCase) plus `emberShadow`, `light`/`dark`/`amoled`, `copyWith`, `lerp`, and `context.colors`.
- [x] `lib/ui/theme/category_palette.dart` -- `CategoryColor(light, dark)` pairs: `seed` map keyed by the eight slugs, `extraSwatches` list per Decision (1), in that order, and `resolve(Brightness)`.
- [x] `lib/ui/theme/app_typography.dart` -- the nine styles at DESIGN.md sizes, weights, line heights and tracking, family Nunito. `moneyHero`/`moneyRow` add `FontFeature.tabularFigures()`. Add GymMane's `d`/`f`/`s` helpers.
- [x] `lib/ui/theme/app_tokens.dart` -- `AppSpacing` (s1–s7, `marginMobile`, `navClearance`, `fabClearance`, `touchMin`), `AppRadius` (xs–full), `AppMotion` (press 100ms, sheet enter 300ms/`decelerate`, exit 200ms/`accelerate`, hpFill 600ms/`easeOut`, xpFill 400ms, levelUp 900ms), `AppIconSize` enum (20/24/32).
- [x] `lib/ui/theme/app_theme.dart` -- `AppTheme.light/dark/amoled` over `_build`, with Nunito, `scaffoldBackgroundColor = pageBg`, color scheme from tokens, and the extension attached.
- [x] `lib/ui/widgets/app_icon.dart` -- `AppIcon(regular, fill, {active, size, color, semanticLabel})`.
- [x] `lib/ui/widgets/buttons/{primary_button,secondary_button,add_fab}.dart` -- primary: ember, 52 tall, full pill, `onEmber` text; secondary: `surfaceRaised2`, 48 tall, `inkPrimary` text; FAB: ember with a Phosphor `plus`, `emberShadow`, 56dp. Each has a `label` or `semanticLabel` parameter.
- [x] `lib/ui/widgets/sheets/app_sheet.dart` -- `showAppSheet` (`surfaceRaised`, top `AppRadius.xl`, blurred scrim, motion tokens).
- [x] `lib/main.dart`, `CREDITS.md` -- per the Code Map.
- [x] `test/ui/theme/*_test.dart`, `test/ui/widgets/*_test.dart` -- cover every matrix row and every AC below, with a WCAG relative-luminance helper.

**Acceptance Criteria:**
- Given the three palettes, when a test compares them to a hex table copied from DESIGN.md, then every token matches.
- Given the typography tokens, when they are inspected, then sizes and weights match DESIGN.md and only the two money styles carry tabular figures.
- Given each button and the FAB, when pumped, then their sizes and colors match DESIGN.md and each hit area is at least 48×48.
- Given `lib/ui/**`, when a test scans it, then it finds no `Icons.` references and no emoji code points.
- Given `flutter analyze` and `flutter test`, when they run, then they report zero issues and every test passes.

## Implementation Notes

- **Implemented by a subagent** and verified here: `flutter analyze` reports no issues and `flutter test` passes 154 tests.
- **Accelerate curve:** Flutter has no `Curves.accelerate`, so the sheet exit uses `FlippedCurve(Curves.decelerate)`, which is t².
- **Choices DESIGN.md leaves open:**
  - Disabled buttons use a `mutedFill` background with `inkTertiary` text.
  - `ColorScheme.primary` is ember, not GymMane's accent.
  - The FAB is 56dp with GymMane's shadow geometry (blur 10, offset 0,3).
- **Review patches (triage #1–13)** were applied by the same subagent:
  - FAB semantics now carry a tap action.
  - The theme-wide ripple is restored.
  - The full `ColorScheme` and `textTheme` are mapped onto the tokens.
  - Sheets use the root navigator, honour "Remove animations" and no longer remount the barrier.
  - The icon and emoji scan is wider.

## Spec Change Log

## Review Triage Log

| # | Layer | Finding | Verdict | Route | Evidence |
|---|---|---|---|---|---|
| 1 | verification-gap, edge, blind | `AddFab` semantics node has no tap action | medium | patch | `Semantics(excludeSemantics: true)` drops the InkWell's tap and sets no `onTap`, so TalkBack can't activate it. Both guideline checks skip nodes without a tap action. Add `onTap` and a `matchesSemantics(hasTapAction)` test. |
| 2 | blind | Theme-wide transparent `splashColor`/`highlightColor` removes press feedback | medium | patch | `InkWell` falls back to `Theme.splashColor`/`highlightColor` (`ink_well.dart:1038,1097`), so the FAB and every future InkWell show no ripple. EXPERIENCE.md requires one within 100ms. Delete the two lines. |
| 3 | edge, blind | `ColorScheme` roles left at the M3 baseline (`surfaceContainer*`, `surfaceTint`, `onSecondary`, `onError`, `outlineVariant`) | medium | patch | Stock Card, Dialog and TextField would draw lavender containers and tint by ember. Map them onto the surface and ink tokens and make `surfaceTint` transparent. |
| 4 | blind | `textTheme` keeps M3 sizes | medium | patch | `apply()` changes only family and color, so a plain `Text` renders 14sp `bodyMedium`, not `body` 16/400/1.45. Map the body, title and label slots onto `AppTypography`. |
| 5 | verification-gap, blind | Disabled button styling untested; `SecondaryButton` tap unchecked | low | patch | Removing the `disabled*` lines fails no test. Add tests. |
| 6 | verification-gap | Scrim-tap dismissal and `isDismissible: false` untested | low | patch | The barrier override could drop the barrier and every test would still pass. Add tests. |
| 7 | verification-gap | Several mapped theme roles unasserted | low | patch | Removing `error`, `outline` or `secondary` fails no test. Add expects alongside #3. |
| 8 | edge | Blur barrier swaps subtree at sigma 0.3 | low | patch | Returning `barrier` vs `BackdropFilter(child: barrier)` remounts the ModalBarrier mid-transition. Use `BackdropFilter(enabled: …)`. |
| 9 | edge, blind | Sheet ignores "Remove animations" | low | patch | A one-line `AnimationStyle.noAnimation` ternary on `MediaQuery.disableAnimationsOf`, plus a test. |
| 10 | blind | `showAppSheet` uses the nearest navigator | low | patch | Story 1.6's nested tab navigators would put sheets under the nav pill. Direct correction: `rootNavigator: true`. |
| 11 | edge, blind | Icon scan misses U+2300–23FF emoji, `CupertinoIcons.` and `'MaterialIcons'` | low | patch | Direct range and regex extension in `ui_scan_test.dart`. |
| 12 | blind | `contrastRatio` silently accepts translucent colors | low | patch | A one-line `assert(color.a == 1)`. |
| 13 | blind | FAB's GymMane shadow geometry not credited | low | patch | It comes from GymMane `nutrition_screen.dart:378`. Add a CREDITS line and a file comment. The "SPDX header" half is false: GymMane files carry none. |
| 14 | edge, verification-gap | Disabled FAB still paints ember | low | reject | No caller disables the FAB, and the fix adds branches. |
| 15 | edge | `context.colors` crashes without the extension | false | reject | Every `ThemeData` comes from `AppTheme`, and `copyWith` keeps extensions. A loud failure on an unreachable state is correct. |
| 16 | edge | Scan breaks if the cwd isn't the package root | false | reject | `flutter test` always runs from the package root. |
| 17 | blind | No component themes (dialog, input, snackbar…) | low | reject | No such widget exists yet; the stories that add one theme it. It would add surface. |
| 18 | blind | Seed colors defined twice; `CategoryColor` has no `toString` | low | reject | `category_palette_test` pins both copies to each other. The `toString` part is cosmetic. |
| 19 | blind | Dark contrast has no ≥ 3:1 floor | false | reject | The AC requires light only. The dark swatches are pinned to measured values of 5.2 or more, and dark seeds are Kharcha's originals by design. |
| 20 | blind | Guideline test runs in light only; long-label case missing | low | reject | Sizes don't vary by theme, and no long label exists yet. |
| 21 | blind | `blurSigma` parses `ImageFilter.toString()` | low | reject | Flutter is pinned at 3.47.7, and a format change fails the test loudly. |
| 22 | blind | `AppTheme` getters rebuild `ThemeData` | low | reject | Negligible cost; it is read once per `MaterialApp` build. |
| 23 | blind | `AppIcon` doesn't check that regular and fill are the same glyph | low | reject | It would guard a misuse no caller makes, and adds asserts. |
| 24 | edge | Material icons via an `as` alias or typedef | low | reject | An unlikely evasion; #11 covers the realistic forms. |

## Design Notes

- One `AppColors` class with three instances, not per-mode classes: `lerp` keeps theme switches smooth, as in GymMane.
- `label-caps` has no line height in DESIGN.md and the money styles have none either, so they keep Flutter's default.
- The sheet's scrim is black at 0.32 alpha under a blur from 0 to 14 sigma that follows the route animation (GymMane values).

## Verification

**Commands:**
- `flutter analyze` -- expected: "No issues found!"
- `flutter test` -- expected: all pass
