---
title: 'Story 1.1: Bootstrap the Flutter Android project'
type: 'chore'
created: '2026-10-16'
status: 'done'
route: 'dispatch'
baseline_commit: '5a66f96e975505eaf8099782ec4a9b31d2b620c0'
review_loop_iteration: 0
context:
  - '{project-root}/_bmad-output/implementation-artifacts/epic-1-context.md'
---

<frozen-after-approval reason="human-owned intent — do not modify unless human renegotiates">

## Intent

**Problem:** The repo root (`budgetmane/`) still holds the `dart create` console template, so no story can build an Android app on the pinned toolchain, structure and licensing.

**Approach:** Replace the console template in place with `flutter create --platforms=android` output, then pin the Stack dependencies, declare the single `fdroid` flavor, create the spine's folder seed, wire gen-l10n so the app title comes from `AppLocalizations`, bundle Nunito and Phosphor, and add GPLv3 `LICENSE` and `CREDITS.md`.

**Decisions (2026-10-16):**
- `applicationId` and `namespace` are `com.budgetmane.app` (`--org com.budgetmane`), mirroring GymMane.
- The committed `flutter_application/` scratch project is deleted, leaving one Flutter project at the root.
- The user installs the Android SDK plus API 24 and API 36 AVDs before implementation, and implementation runs the APK build and both emulator launches.
- `sqlite3_flutter_libs` must not be a direct dependency; the empty `0.6.0+eol` stub that `drift_flutter` pulls in transitively is accepted in `pubspec.lock` (no `dependency_overrides`).

## Boundaries & Constraints

**Always:** Flutter 3.47.7 / `sdk: ^3.13.0`; `minSdk 24`, `targetSdk 36`, `compileSdk 36`; exact caret pins from the spine's Stack table; `pubspec.lock` committed; no `INTERNET` in `src/main` manifest; fonts and icons ship as assets (no `google_fonts`, no runtime fetching); empty seed folders hold a `.gitkeep`.

**Never:** add `sqlite3_flutter_libs`; add drift tables, Riverpod providers, theme tokens or shell UI (Stories 1.3–1.6); write CI workflows (Story 1.2); wire `src/sms/` into a flavor's source set or add `READ_SMS` (Epic 3); add signing config or keystores (Story 1.15); touch `BudgetBmad/`, `.claude/`, `graphify-out/` or `budgetmane.code-workspace`.

</frozen-after-approval>

## Code Map

- `bin/budgetmane.dart`, `lib/budgetmane.dart`, `test/budgetmane_test.dart`, `CHANGELOG.md`, `README.md` -- console template; delete or replace.
- `pubspec.yaml`, `pubspec.lock`, `analysis_options.yaml`, `.gitignore` -- console versions; replace with Flutter equivalents (`flutter_lints`, Flutter `.gitignore`; keep the `.dart_tool/` ignore).
- `../GymMane/assets/fonts/Nunito-*.ttf` + `Nunito-OFL.txt` -- copy into `assets/fonts/`; reuse GymMane's `fonts:` block (weights 400–900 + italics) in `pubspec.yaml`.
- `../GymMane/LICENSE` -- the GPLv3 text to copy verbatim.
- `../GymMane/l10n.yaml` -- reuse it as is (`arb-dir`/`output-dir: lib/l10n`, `nullable-getter: false`); GymMane commits the generated `app_localizations*.dart`, and we do the same.
- `../GymMane/android/app/build.gradle.kts` -- reference for the Kotlin DSL, Java 17 and `dependenciesInfo { includeInApk = false }` (F-Droid friendly).
- `phosphoricons_flutter` ^1.1.1 (MIT, already in the pub cache) -- bundles the Phosphor TTFs as package font assets; GymMane uses it.

## Tasks & Acceptance

**Execution:**
- [x] repo root -- delete `bin/`, `lib/budgetmane.dart`, `test/budgetmane_test.dart` and `flutter_application/`, then run `flutter create --platforms=android --org com.budgetmane --project-name budgetmane .` -- regenerate in place.
- [x] `android/app/build.gradle.kts` -- set `namespace`/`applicationId`, `compileSdk = 36`, `minSdk = 24`, `targetSdk = 36`; add `flavorDimensions += "distribution"` and `productFlavors { create("fdroid") { dimension = "distribution" } }`; add `dependenciesInfo` off. Move `MainActivity.kt` to match the package.
- [x] `pubspec.yaml` -- description, `version: 0.1.0+1`, `sdk: ^3.13.0`, Stack deps + `phosphoricons_flutter: ^1.1.1`, dev deps `drift_dev`, `build_runner`, `flutter_lints`; `flutter: generate: true`, `default-flavor: fdroid`, Nunito `fonts:` block. Run `flutter pub get` and commit `pubspec.lock`.
- [x] `l10n.yaml`, `lib/l10n/app_en.arb` -- GymMane config; keys `appTitle` ("BudgetMane") and `appPlaceholder`; commit generated files.
- [x] `lib/main.dart` -- `BudgetManeApp` `MaterialApp` with `onGenerateTitle: (c) => AppLocalizations.of(c).appTitle`, localization delegates and supported locales, Nunito `fontFamily`, and a placeholder home showing the l10n placeholder string (no literals).
- [x] `lib/{domain,data,state,ui}/.gitkeep`, `android/app/src/{sms,fdroid}/.gitkeep`, `.github/workflows/.gitkeep` -- folder seed.
- [x] `test/widget_test.dart` -- replace the counter test: pump `BudgetManeApp` and assert the title and placeholder text come from `AppLocalizations`.
- [x] `LICENSE`, `CREDITS.md`, `README.md` -- GPLv3; credits sections for GymMane art (CC BY-SA 4.0), Kharcha code (MIT), Nunito (OFL 1.1), Phosphor icons (MIT); a short README.

**Acceptance Criteria:**
- Given the bootstrap, when `flutter pub get --enforce-lockfile` runs, then it succeeds, `sqlite3_flutter_libs` is not a direct dependency in `pubspec.lock` (only the transitive `0.6.0+eol` stub may appear), and every Stack pin matches.
- Given the merged project, when `flutter analyze` and `flutter test` run, then both pass with zero issues.
- Given the app starts, when the first frame renders, then the window title and visible text come from `AppLocalizations`, with no string literals.
- Given the folder seed, when the tree is listed, then every spine folder exists and `pubspec.yaml` has `default-flavor: fdroid` with exactly one product flavor.
- Given `flutter build apk --debug --flavor fdroid`, when it runs, then it builds and the app launches on an API 24 and an API 36 emulator, with `android/app/build.gradle.kts` setting `minSdk = 24` and `targetSdk = 36`.

## Implementation Notes

- **Template deletions blocked:** the agent's permission policy refused deleting `bin/`, `lib/budgetmane.dart`, `test/budgetmane_test.dart`, `CHANGELOG.md` and `flutter_application/`. The human removed them with `git rm` (2026-10-16).
- **`sqlite3_flutter_libs` in the lockfile:** drift_flutter 0.3.1 (the newest 0.3.x) depends on the empty `sqlite3_flutter_libs 0.6.0+eol` stub (and `sqlcipher_flutter_libs 0.7.0+eol`), so it shows up as a *transitive* entry in `pubspec.lock`. It is not a direct dependency. The AC "absent from `pubspec.lock`" / `grep -c = 0` cannot hold with the pinned drift_flutter; human ruling (2026-10-16): accept the stub; AC amended to "not a direct dependency".
- **Toolchain:** the Flutter 3.47.7 template pins NDK 28.2.13676358, which was installed into the SDK. The user's `api24` AVD is 32-bit x86 (Flutter ships no x86 binaries, so install fails with `INSTALL_FAILED_NO_MATCHING_ABIS`); a new `api24_x86_64` AVD (`system-images;android-24;google_apis;x86_64`) was created and used.

## Spec Change Log

- 2026-10-16: the human ruled that the transitive `sqlite3_flutter_libs 0.6.0+eol` stub is acceptable; the first AC and the matching verification command now check "not a direct dependency" instead of "absent".

## Review Triage Log

| # | Layer | Finding | Verdict | Route | Evidence |
|---|---|---|---|---|---|
| 1 | blind, edge | Fonts, launcher icons, LICENSE missing from diff | false | reject | They exist on disk; the review diff left out binaries and the verbatim LICENSE on purpose; nothing is committed yet. |
| 2 | blind | Kotlin Gradle plugin never applied to `:app` | false | reject | Template output for Flutter 3.47.7; `flutter build apk --debug --flavor fdroid` compiled `MainActivity.kt` and the app launched on API 24 and API 36. |
| 3 | blind | Auto Backup left on (no `allowBackup`) | medium | defer | Real once a ledger exists, but there is no app data until the drift database lands (Story 1.3); deferred. |
| 4 | blind, verification-gap | Nothing checks that the merged release manifest has no `INTERNET` | medium | defer | Gap is real; the intent says "Never: write CI workflows (Story 1.2)", and Story 1.2 owns the network-permission guard. |
| 5 | blind, verification-gap | EOL `sqlite3_flutter_libs` / `sqlcipher_flutter_libs` stubs in the lockfile | false | reject | Human ruling 2026-10-16 accepts the transitive empty stubs; neither package ships native code. |
| 6 | blind | Flutter version not pinned in `pubspec.yaml` | false | reject | The intent fixes `sdk: ^3.13.0`; pinning the toolchain is CI's job (Story 1.2). |
| 7 | blind | Release builds signed with the debug key | low | reject | Template default, commented; signing is Story 1.15 by intent; no release is distributed before then. |
| 8 | blind | Generated-code policy unstated | false | reject | Code Map says to commit the generated `app_localizations*.dart`, as GymMane does. |
| 9 | blind | Delegates hand-listed instead of `AppLocalizations.localizationsDelegates` | low | patch | Real drift risk; direct one-line correction. |
| 10 | blind | No `darkTheme`; light flash after the dark splash | low | reject | Theme tokens are Story 1.5 by intent. |
| 11 | blind | Widget test is narrow | low | reject | Covers the AC; extra cases add complexity for no current behavior. |
| 12 | blind | Template leftovers (`drawable/launch_background.xml`, `.metadata`) | low | reject | Cosmetic `flutter create` output; Flutter tooling expects it. |
| 13 | blind, edge | `CHANGELOG.md` deleted | false | reject | Code Map lists `CHANGELOG.md` as console template to delete or replace. |
| 14 | edge | Missing italic faces at weights 500/700/800/900 | low | reject | Mirrors GymMane's font block per Code Map; GymMane ships no other italic files to copy. |

## Verification

**Commands:**
- `flutter pub get --enforce-lockfile` -- expected: success
- `flutter analyze` -- expected: "No issues found!"
- `flutter test` -- expected: all pass
- `grep -A5 '^  sqlite3_flutter_libs:' pubspec.lock` -- expected: `dependency: transitive`, version `0.6.0+eol`
- `flutter build apk --debug --flavor fdroid` -- expected: produces `app-fdroid-debug.apk`
- `flutter run --flavor fdroid -d <api24-emulator>` and `-d <api36-emulator>` -- expected: the app launches showing the localized placeholder
