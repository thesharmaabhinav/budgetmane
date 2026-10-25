# Credits

BudgetMane is licensed under the GNU GPLv3 (`LICENSE`). It builds on the
following work, each under its own license.

## GymMane art

Artwork reused from [GymMane](https://github.com/InlitX/GymMane) is
licensed under [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/),
and BudgetMane's copy stays under that same license. Each reused asset is
listed here when it is added, with any changes made.

Copied from GymMane's `assets/badges/`, by InlitX, CC BY-SA 4.0, unchanged:

- `firstStep.webp` → `assets/badges/first-log.webp`
- `firstStep_off.webp` → `assets/badges/first-log_off.webp`
- `streak7.webp` → `assets/badges/log-streak-7.webp`
- `streak7_off.webp` → `assets/badges/log-streak-7_off.webp`
- `streak30.webp` → `assets/badges/log-streak-30.webp`
- `streak30_off.webp` → `assets/badges/log-streak-30_off.webp`
- `streak100.webp` → `assets/badges/log-streak-100.webp`
- `streak100_off.webp` → `assets/badges/log-streak-100_off.webp`

Rendered with BudgetMane's port of GymMane's `medal.frag` (GPLv3), in brass
with the award's Phosphor glyph, by `tool/badge_art/render_badges_test.dart`
(see `tool/badge_art/README.md`), by the BudgetMane authors, CC BY-SA 4.0:

- `assets/badges/first-budget.webp` and `assets/badges/first-budget_off.webp`
- `assets/badges/first-sms.webp` and `assets/badges/first-sms_off.webp`
- `assets/badges/log-streak-365.webp` and `assets/badges/log-streak-365_off.webp`
- `assets/badges/survivor.webp` and `assets/badges/survivor_off.webp`
- `assets/badges/period-streak-3.webp` and `assets/badges/period-streak-3_off.webp`
- `assets/badges/period-streak-6.webp` and `assets/badges/period-streak-6_off.webp`
- `assets/badges/period-streak-12.webp` and `assets/badges/period-streak-12_off.webp`
- `assets/badges/untouched.webp` and `assets/badges/untouched_off.webp`
- `assets/badges/comeback.webp` and `assets/badges/comeback_off.webp`
- `assets/badges/full-house.webp` and `assets/badges/full-house_off.webp`
- `assets/badges/level-5.webp` and `assets/badges/level-5_off.webp`
- `assets/badges/level-10.webp` and `assets/badges/level-10_off.webp`
- `assets/badges/level-20.webp` and `assets/badges/level-20_off.webp`
- `assets/badges/level-30.webp` and `assets/badges/level-30_off.webp`

The app icon is rendered the same way: BudgetMane's port of GymMane's
`medal.frag` (GPLv3), in brass, unlocked, with the Phosphor `heart` glyph
(MIT), by `tool/app_icon/render_app_icon_test.dart` (see
`tool/app_icon/README.md`), by the BudgetMane authors, CC BY-SA 4.0:

- `fastlane/metadata/android/en-US/images/icon.png`
- `android/app/src/main/res/mipmap-{mdpi,hdpi,xhdpi,xxhdpi,xxxhdpi}/ic_launcher.png`

The store screenshots in
`fastlane/metadata/android/en-US/images/phoneScreenshots/` show the award
art above, which stays under CC BY-SA 4.0.

## GymMane code (GPLv3)

Code ported from [GymMane](https://github.com/InlitX/GymMane) under the
GNU GPLv3, the same license as BudgetMane:

- `lib/ui/theme/app_colors.dart`: the `GymColors` theme extension pattern
  (three instances, `copyWith`, `lerp`, a `BuildContext` getter), renamed
  `AppColors` and rebuilt on DESIGN.md's tokens.
- `lib/ui/theme/app_theme.dart` and `lib/ui/theme/app_typography.dart`:
  `AppTheme._build` and the `d` / `f` / `s` text helpers; the time-picker
  theme was dropped.
- `lib/ui/widgets/sheets/app_sheet.dart`: `showAppSheet`, the glass sheet
  route and its blur barrier; dialogs, the glass hand-off counter and
  `EdgeBlur` were left out.
- `lib/ui/widgets/buttons/add_fab.dart`: the `emberShadow` geometry (blur 10,
  offset 0,3) from `lib/screens/nutrition_screen.dart`.
- `lib/ui/shell/glass_surface.dart`: `GlassSurface` from
  `lib/widgets/glass.dart` (blur, tint, top sheen, hairline border); the tint
  is `navBg` and `BackdropFilter.grouped` became a plain `BackdropFilter`.
- `lib/ui/shell/nav_pill.dart` and `lib/ui/shell/app_shell.dart`: the floating
  nav pill, its selection blob (slide only, without drag), placement, back
  handling, overlay style and keyboard hiding from `lib/app/app_shell.dart`
  (`_NavBar`, `_LiquidPill`), rebuilt on per-tab navigators and registries;
  the play FAB, drop shadows and edge blur were left out.
- `lib/ui/widgets/rows/pref_row.dart`,
  `lib/ui/widgets/headers/back_header.dart`,
  `lib/ui/screens/settings/settings_screen.dart`,
  `lib/ui/screens/settings/settings_sheet_parts.dart`,
  `lib/ui/screens/about/about_screen.dart` and
  `lib/ui/screens/backup/backup_screen.dart`: the
  settings layout from `lib/screens/settings_screen.dart` (`_group`,
  `_prefRow` and `_choiceSheet`: a `label-caps` header over a rounded card,
  icon / label / value / caret rows at least 52 high, and a choice sheet with
  the current option checked), re-styled with BudgetMane's tokens.
- `assets/shaders/medal.frag`: GymMane's `assets/shaders/medal.frag`,
  unchanged apart from a provenance comment.
- `lib/ui/widgets/award_medal.dart`: `_MedalPainter` (uniform order, gamma
  2.2 colors) as `AwardMedalShaderPainter`, `_iconImage`, and the
  `Image.asset` art path of `Medal`, from `lib/widgets/medal.dart`; the
  shader is painted in one static pose (no ticker, spin or drag) with a
  single brass palette, a round shape and no gem; `MedalSpin` and the
  back-face text were left out.
- `lib/ui/overlays/award_celebration.dart` and
  `lib/ui/overlays/celebration_host.dart`: the `AwardCelebration` layout
  (scrim, medal scale, staggered `_fade`) and the confetti (`_Bit`,
  `_seedBits`, `_ConfettiPainter`) from `lib/widgets/award_celebration.dart`,
  and the 4s / 6s celebration queue timing from `lib/app/app_shell.dart`;
  the celebration is a root-navigator route, the confetti uses theme colors,
  and the save card, signature, profile and gallery were left out.
- `.github/workflows/build.yml` (`repro-build`): the `sed` patch that adds
  `--build-id=none` to the `-Wl,` link options in `jni`'s `CMakeLists.txt`,
  from GymMane's `.github/workflows/build-apk.yml`, so `libdartjni.so` builds
  reproducibly.
- `android/app/build.gradle.kts`: release signing from `android/key.properties`
  (falling back to the debug key without it) and the per-ABI versionCode map
  (`armeabi-v7a` 1, `arm64-v8a` 2, `x86_64` 3, `code × 10 + abi`), from
  GymMane's `android/app/build.gradle.kts`; the versionCode moved to
  `androidComponents.onVariants`, with Flutter's own override turned off.
- `.github/workflows/release.yml`: the jni `sed` patch, the signing step that
  writes the keystore and `key.properties` from GitHub Secrets, and the
  reproducible build command, from GymMane's `.github/workflows/build-apk.yml`;
  the keystore moved to `$RUNNER_TEMP`, the trigger is a `v*` tag push, and
  publishing uses the `gh` CLI.

## SQLite

The Android build compiles the [SQLite](https://sqlite.org) 3.54.0
amalgamation vendored unchanged in `third_party/sqlite/` (see its README).
SQLite is in the [public domain](https://sqlite.org/copyright.html).

## Kharcha code

Code ported from [Kharcha](https://github.com/EliteOneDev/kharcha) is used
under the MIT License:

- `lib/domain/ledger/model/category_seed.dart`: the eight seeded categories.
- `lib/ui/theme/category_palette.dart`: the eight seed category hues.
- `lib/domain/parsing/model/banks.dart`: Kharcha's default SMS senders (from
  `mobile/src/lib/model.ts`), merged into the bank registry's sender keys.
- `lib/domain/parsing/rules/parse_sms.dart` and
  `lib/domain/parsing/model/parsed_sms.dart`: the SMS parser, from
  `mobile/src/lib/parser.ts`.
- `test/fixtures/sms/generic.yaml`: the parser test cases, from
  `mobile/test/parser.test.mjs`.

Its permission notice, below, also ships as
`assets/licenses/kharcha-MIT.txt` for the app's third-party licenses page.

> Copyright (c) 2026 Kharcha contributors
>
> Permission is hereby granted, free of charge, to any person obtaining a copy
> of this software and associated documentation files (the "Software"), to deal
> in the Software without restriction, including without limitation the rights
> to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
> copies of the Software, and to permit persons to whom the Software is
> furnished to do so, subject to the following conditions:
>
> The above copyright notice and this permission notice shall be included in
> all copies or substantial portions of the Software.
>
> THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
> IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
> FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
> AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
> LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
> OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
> SOFTWARE.

## Bank SMS fixtures

The verified bank fixtures `test/fixtures/sms/sbi.yaml`,
`test/fixtures/sms/hdfc.yaml`, `test/fixtures/sms/bob.yaml` and
`test/fixtures/sms/union_bank.yaml` hold real bank alerts from the SMS backups
in [mhsuhail00/Filtrix](https://github.com/mhsuhail00/Filtrix) at commit
`181605f682db85aaf16a7f027c58a60b8ba51908` (`sms-20250722210237.xml` and
`sms-20250724144910.xml`), under the GNU GPLv3. The messages were redacted
before use: account and card digits, references, person names, private
merchant and place names, personal VPAs, ATM terminal ids and balances were
replaced. Each fixture file lists the permalink of every message it uses.

## Fonts

Nunito, by the Nunito Project Authors, under the SIL Open Font License 1.1.
The license text ships as `assets/fonts/Nunito-OFL.txt`. The bundled font
files, unchanged:

- `assets/fonts/Nunito-Regular.ttf`
- `assets/fonts/Nunito-Italic.ttf`
- `assets/fonts/Nunito-Medium.ttf`
- `assets/fonts/Nunito-SemiBold.ttf`
- `assets/fonts/Nunito-SemiBoldItalic.ttf`
- `assets/fonts/Nunito-Bold.ttf`
- `assets/fonts/Nunito-ExtraBold.ttf`
- `assets/fonts/Nunito-Black.ttf`

## Icons

[Phosphor Icons](https://phosphoricons.com), bundled through the
`phosphoricons_flutter` package, under the MIT License.
