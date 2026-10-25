---
title: 'Story 6.1: About and credits'
type: 'feature'
created: '2026-10-25'
status: 'done'
baseline_revision: '8adf5f8b9ba295acc3228dab69067d03efefceaf'
review_loop_iteration: 0
followup_review_recommended: true
context:
  - '{project-root}/BudgetBmad/_bmad-output/implementation-artifacts/epic-6-context.md'
warnings: [oversized]
deferred:
  - summary: >-
      The budgetmane/platform client throws SmsChannelError and its provider lives in state/sms/, so About (and Story 6.2's backup manifest) depend on SMS-named code.
    evidence: |-
      Pre-existing: hasNotify() already used SmsChannelError and platformChannelClientProvider sits in lib/state/sms/sms_capture_available_provider.dart; appVersion() follows that pattern. A rename to PlatformChannelError and a move to lib/state/platform/ would touch SMS files outside this story.
    location: >-
      lib/state/about/app_version_provider.dart:4
    severity: low
---

<intent-contract>

## Intent

**Problem:** The You tab reserves `YouOrder.about` but nothing registers there, so the user cannot see which version they run, read the GPLv3, or see who made the reused art, code, font and icons. `CREDITS.md` also misses some Kharcha-derived files and the individual Nunito font files, and nothing stops a new asset landing uncredited.

**Approach:** Register an "About" You section that pushes an About screen showing version and build number (from `BuildConfig` over the existing `budgetmane/platform` channel), a row opening the bundled GPLv3 text, a row opening Flutter's offline license page, and a credits group. Complete `CREDITS.md` and add a test that fails when any file under `assets/` is not named in it.

## Boundaries & Constraints

**Always:** All user text through `AppLocalizations`, keys prefixed `about*`. The GPLv3 text is the repo-root `LICENSE`, bundled as a Flutter asset and read with `rootBundle`; nothing is fetched. The version is `BuildConfig.VERSION_NAME`; the build number is the pubspec build number (`flutter.versionCode`) via a new `BuildConfig.BUILD_NUMBER` field, never the per-ABI versionCode. The About screen follows the Settings screen layout (`BackHeader`, `PrefGroup`, `PrefRow`, `ShellInsets.scroll`). UI DoD: TalkBack labels / `Semantics`, 200% font scale without overflow, contrast via theme tokens.

**Never:** No new pub dependency (no `package_info_plus`, no `url_launcher`); no links that open a browser; no edits to `YouScreen` or other features' screens; no `INTERNET`; do not touch `BudgetBmad/`, `.claude/`, `graphify-out/`.

## I/O & Edge-Case Matrix

| Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----------|--------------|---------------------------|----------------|
| Version known | channel returns `{name: '0.1.0', buildNumber: 1}` | Version row value reads "0.1.0 (build 1)" | No error expected |
| Version loading | future pending | Version row value shows `aboutVersionUnknown` ("—") | — |
| Channel fails | `MissingPluginException` / `PlatformException` / bad reply | `appVersion()` throws `SmsChannelError`; screen shows "—", no crash | caught by provider's `AsyncError` |
| Asset uncredited | a file under `assets/` whose path is absent from `CREDITS.md` | credits test fails naming the path | — |

</intent-contract>

## Code Map

- `lib/ui/shell/registrations.dart` -- `YouOrder.about = 60` already reserved; `buildRegistrations` is where `registerAbout(r)` is added.
- `lib/ui/screens/settings/register_settings.dart` -- golden pattern for a You-section registrar (`PrefGroup` + `PrefRow` pushing a `MaterialPageRoute`); categories/senders add `Padding(bottom: AppSpacing.s4)` between groups.
- `lib/ui/screens/settings/settings_screen.dart` -- layout pattern for a pushed screen; row keys as `static const Key`.
- `lib/ui/widgets/rows/pref_row.dart` -- `PrefRow` (requires `onTap`, shows caret) and `PrefGroup`; no non-tappable info row exists, so the version line needs its own small row in the About screen file.
- `android/app/src/main/kotlin/com/budgetmane/app/PlatformChannel.kt` -- `budgetmane/platform` handler; add `"appVersion"` returning `mapOf("name" to BuildConfig.VERSION_NAME, "buildNumber" to BuildConfig.BUILD_NUMBER)`.
- `android/app/build.gradle.kts` -- `defaultConfig` sets `versionCode = flutter.versionCode`; per-ABI codes are applied later, so add `buildConfigField("int", "BUILD_NUMBER", flutter.versionCode.toString())` there.
- `lib/data/platform/platform_channel_client.dart` -- `hasNotify()` is the pattern (error mapping to `SmsChannelError`, `missingPlugin`, `badReply`); `test/data/platform/platform_channel_client_test.dart` is the test pattern.
- `lib/state/sms/sms_capture_available_provider.dart:21` -- `platformChannelClientProvider` to reuse; Story 6.2's backup manifest will reuse the new version provider.
- `CREDITS.md` -- GymMane art/code, Kharcha, Fonts, Icons sections; missing: `lib/domain/ledger/model/category_seed.dart`, `lib/domain/parsing/model/banks.dart` (Kharcha default senders), `lib/ui/theme/category_palette.dart` (Kharcha seed hues), and each `assets/fonts/Nunito-*.ttf`.
- `pubspec.yaml` -- `flutter.assets` lists only `assets/badges/`; version `0.1.0+1`.
- `test/architecture_test.dart` -- enforces AD-1 imports; new files must pass it.

## Tasks & Acceptance

**Execution:**
- `android/app/build.gradle.kts` -- add `BUILD_NUMBER` buildConfigField in `defaultConfig` -- build number independent of per-ABI codes.
- `android/app/src/main/kotlin/com/budgetmane/app/PlatformChannel.kt` -- add `appVersion` method; update KDoc.
- `lib/domain/settings/model/app_version.dart` -- new immutable `AppVersion(name, buildNumber)` with `==`/`hashCode` -- pure model the UI may import.
- `lib/data/platform/platform_channel_client.dart` -- add `Future<AppVersion> appVersion()` mirroring `hasNotify()` errors; reject a reply that is not a map with a `String` name and `int` buildNumber as `badReply`.
- `lib/state/about/app_version_provider.dart` -- `FutureProvider<AppVersion>` over `platformChannelClientProvider`.
- `pubspec.yaml` -- add `LICENSE` to `flutter.assets`.
- `lib/l10n/app_en.arb` + `flutter gen-l10n` -- `aboutTitle`, `aboutYouLink`, `aboutVersion`, `aboutVersionValue(version, build)`, `aboutVersionUnknown`, `aboutLicense`, `aboutLicenseValue` ("GPLv3"), `aboutLicenseTitle`, `aboutThirdPartyLicenses`, `aboutCreditsGroup`, and one credit line each for GymMane art (CC BY-SA 4.0), GymMane code (GPLv3), Kharcha code (MIT), Nunito (SIL OFL 1.1), Phosphor Icons (MIT).
- `lib/ui/screens/about/register_about.dart` -- `kAboutSectionId = 'about'`, `registerAbout(r)` at `YouOrder.about` with an info icon `PrefRow` pushing `AboutScreen`.
- `lib/ui/screens/about/about_screen.dart` -- `ConsumerWidget`: `BackHeader(aboutTitle)`; group with version info row, `aboutLicense` row → `LicenseTextScreen`, `aboutThirdPartyLicenses` row → `showLicensePage` with `applicationName: l10n.appTitle` and `applicationVersion` set to the formatted version when known; credits `PrefGroup` of wrapped text lines.
- `lib/ui/screens/about/license_text_screen.dart` -- `BackHeader(aboutLicenseTitle)` + the `LICENSE` asset text (`FutureBuilder` over `DefaultAssetBundle.of(context).loadString('LICENSE')`), selectable, scrollable.
- `lib/ui/shell/registrations.dart` -- call `registerAbout(r)`.
- `CREDITS.md` -- add the missing Kharcha-derived files and list every `assets/fonts/` file (TTFs and `Nunito-OFL.txt`).
- `test/credits_test.dart` -- walk `assets/` recursively; for each file, expect `CREDITS.md` contains its `/`-separated relative path.
- `test/data/platform/platform_channel_client_test.dart` -- `appVersion` happy path and failure mapping (missing plugin, `PlatformException`, bad reply).
- `test/ui/screens/about_screen_test.dart` -- section registered at `YouOrder.about` in `buildRegistrations()`; About screen renders version value, GPLv3 row opens license text loaded from the asset, third-party row opens `LicensePage`, credits name GymMane/CC BY-SA 4.0 and Kharcha/MIT; channel failure shows "—"; 200% text scale has no overflow.

**Acceptance Criteria:**
- Given the You screen built from `buildRegistrations()`, when it renders, then an "About" row is shown as a registered You section after Settings.
- Given the About screen with the version provider resolved, when it renders, then it shows the app version and build number, a GPLv3 row whose screen shows the full bundled `LICENSE` text, a row opening Flutter's `LicensePage`, and credits for GymMane art (CC BY-SA 4.0) and Kharcha code (MIT).
- Given `CREDITS.md`, when `flutter test` runs, then it names every reused GymMane file and asset, every Kharcha-derived file, Nunito (OFL) and Phosphor (MIT), and `test/credits_test.dart` fails if a file under `assets/` is not mentioned.

## Spec Change Log

## Review Triage Log

### 2026-10-25 — Review pass
- verdicts: 27 findings — high 0, medium 6, low 14, false 7, maybe-false 0
- findings:
  - `[medium]` `[patch]` (verification-gap) Kotlin `appVersion` reply keys/types untested; Dart tests mock their own shape — extracted `PlatformChannel.appVersionReply()` and added `android/app/src/test/kotlin/com/budgetmane/app/PlatformChannelTest.kt` pinning keys, `String` name, `Int` buildNumber = `BuildConfig.BUILD_NUMBER`.
  - `[low]` `[patch]` (verification-gap) credits test uses bare substring match — test now requires each asset path wrapped in backticks.
  - `[medium]` `[patch]` (intent A) version verified only at the mocked Dart channel — same root as the Kotlin test gap; fixed by the same JVM test.
  - `[medium]` `[patch]` (intent B) `lib/ui/screens/about/about_screen.dart` has a GymMane layout header but is not in CREDITS.md — added to the settings-layout bullet.
  - `[false]` `[reject]` (intent B) test files mentioning GymMane/Kharcha are unlisted — they name or compare against the sources in test titles; none contains copied code (`award_medal_art_test.dart` reads `../GymMane` only to compare bytes).
  - `[low]` `[patch]` (intent C) `contains('MIT License')` satisfied by the Kharcha section — test now checks the `## Icons` section itself for Phosphor and MIT, and `## Fonts` for Nunito/OFL.
  - `[medium]` `[patch]` (intent D) project-only licenses absent from `LicenseRegistry` — grouped with blind #1; fixed there.
  - `[medium]` `[patch]` (blind 1) Kharcha MIT notice and Nunito OFL not shipped in the APK — added `assets/licenses/kharcha-MIT.txt`, declared it and `assets/fonts/Nunito-OFL.txt`, registered both once via `LicenseRegistry.addLicense` in `registerAbout`, with a test.
  - `[low]` `[patch]` (blind 2) badge-art credit attributes all art to InlitX though 28 of 36 files are BudgetMane renders — reworded to "from and based on GymMane art by InlitX".
  - `[low]` `[patch]` (blind 3) GymMane code credit names only theme/shell/settings — reworded to "Code ported from GymMane, GPLv3".
  - `[low]` `[reject]` (blind 4) license screen blank while loading or on failure — a bundled asset loads in milliseconds and its presence is tested; adding loading/error branches is not worth it.
  - `[low]` `[reject]` (blind 5) whole GPLv3 in one `SelectableText` — ~35 kB laid out once on an infrequently opened screen; splitting adds complexity for negligible gain.
  - `[false]` `[reject]` (blind 6) `', '` literal in the info row's Semantics label — identical to the established `PrefRow` pattern (`'$label, $value'`); the project's l10n rule targets user-visible copy and analyze/architecture tests pass.
  - `[low]` `[reject]` (blind 7) TalkBack reads "—" and a failure is not retried — the channel is local and deterministic (`BuildConfig`), so the unknown state is not met on a real build; a spoken label needs a new key and branch.
  - `[low]` `[defer]` (blind 8) `SmsChannelError` and `platformChannelClientProvider` live under SMS naming — pre-existing design from `hasNotify`; deferred.
  - `[low]` `[patch]` (blind 9) weak MIT assertion — same as intent C; fixed there.
  - `[low]` `[patch]` (blind 10) substring path match — same as verification-gap other; fixed there.
  - `[low]` `[reject]` (blind 11) About uses top padding instead of the bottom-padding pattern — the Settings registrar has no bottom gap, so the fix means editing another feature's registrar; the visual result is correct today.
  - `[false]` `[reject]` (blind 12) `AppVersion` under `domain/settings/model/` — no named harm; the import is a single path that 6.2 can reuse as-is.
  - `[low]` `[patch]` (blind 13) double blank line in CREDITS.md — replaced with the line naming the bundled Kharcha notice asset.
  - `[low]` `[reject]` (edge 1) license asset load failure leaves a blank screen — same as blind 4.
  - `[false]` `[reject]` (edge 2) blank while loading — same as blind 4; asset load completes within a frame or two.
  - `[false]` `[reject]` (edge 3) no retry on a transient channel failure — `BuildConfig` reads cannot fail transiently; failure only happens on hosts without the channel.
  - `[false]` `[reject]` (edge 4) `LicensePage` without a version while unknown — matches the spec ("when known"); reviewer marked it noted-only.
  - `[low]` `[patch]` (edge 5) substring path match — same as verification-gap other; fixed there.
  - `[medium]` `[patch]` (edge 6) `about_screen.dart` missing from CREDITS.md — same as intent B; fixed there.
  - `[false]` `[reject]` (edge 7) credits test checks only `assets/` — that is exactly the guard the intent asks for ("a test fails if a file under `assets/` is not mentioned").

## Design Notes

Build number source: `defaultConfig.versionCode` is overwritten per ABI later (`code × 10 + abi`), so `BuildConfig.VERSION_CODE` is ambiguous; a dedicated `BUILD_NUMBER` field equals the pubspec `+N` on every output. Error type: `SmsChannelError` is already the `budgetmane/platform` client's error type (see `hasNotify`), so reuse it rather than adding a second one.

## Verification

**Commands:**
- `flutter gen-l10n` -- expected: regenerated `lib/l10n/app_localizations*.dart` committed.
- `flutter analyze` -- expected: No issues found.
- `flutter test` -- expected: all pass, including `test/credits_test.dart` and `test/architecture_test.dart`.
- `cd android && ./gradlew :app:compileFdroidDebugKotlin` -- expected: BUILD SUCCESSFUL (Kotlin and BuildConfig field compile).

## Auto Run Result

Status: done

**Summary:** Added an About You section (at `YouOrder.about`) that pushes an About screen with the version and pubspec build number (from a new `BuildConfig.BUILD_NUMBER` over `budgetmane/platform`), the bundled GPLv3 text, Flutter's offline licenses page (now also carrying Kharcha's MIT notice and Nunito's OFL), and a credits group. Completed `CREDITS.md` and added a test that fails when any file under `assets/` is not named in it.

**Files changed:**
- `android/app/build.gradle.kts` -- `BUILD_NUMBER` buildConfigField (pubspec `+N`, not the per-ABI code).
- `android/app/src/main/kotlin/com/budgetmane/app/PlatformChannel.kt` -- `appVersion` method via `appVersionReply()`.
- `android/app/src/test/kotlin/com/budgetmane/app/PlatformChannelTest.kt` -- pins reply keys and types.
- `lib/domain/settings/model/app_version.dart` -- `AppVersion` model.
- `lib/data/platform/platform_channel_client.dart` -- `appVersion()` with error mapping.
- `lib/state/about/app_version_provider.dart` -- `appVersionProvider`.
- `lib/ui/screens/about/{register_about,about_screen,license_text_screen}.dart` -- section, screen, GPLv3 text screen, bundled license registration.
- `lib/ui/shell/registrations.dart` -- `registerAbout(r)`.
- `lib/l10n/app_en.arb` + generated `app_localizations*.dart` -- `about*` keys.
- `pubspec.yaml` -- `LICENSE`, `assets/licenses/`, `assets/fonts/Nunito-OFL.txt` assets.
- `assets/licenses/kharcha-MIT.txt` -- Kharcha MIT notice.
- `CREDITS.md` -- Kharcha file list, every Nunito file, `about_screen.dart`.
- `test/credits_test.dart`, `test/ui/screens/about_screen_test.dart`, `test/data/platform/platform_channel_client_test.dart` -- tests.

**Review findings:** 27 findings. 18 rows triaged `patch`, in 9 entries: Kotlin reply test; backtick-exact asset match; `about_screen.dart` in CREDITS; section-scoped license assertions; bundled Kharcha/Nunito licenses in `LicenseRegistry`; badge-art wording; GymMane code wording; CREDITS blank line. 1 deferred (SMS-named platform error/provider, pre-existing). Rejected: test files are not derived code (false); license-screen loading/error branches and single-`SelectableText` layout (low, not worth the complexity); `', '` semantics separator matches `PrefRow` (false); "—" spoken / no retry (low, local deterministic channel); top-vs-bottom padding (low, needs another feature's file); `AppVersion` folder (false, no named harm); `LicensePage` without version while unknown (false, matches spec); assets-only guard (false, exactly the intent).

**Follow-up review recommendation:** true. Patched entries by verdict: high 0, medium 3, low 6. Unverified risk: the new native path (`BuildConfig.BUILD_NUMBER` over `budgetmane/platform`) and the bundled license entries on Flutter's licenses page have only been checked in host tests and a JVM test, never in an installed APK.

**Verification:** `flutter gen-l10n` (output committed); `flutter analyze` -- No issues found; `flutter test` -- 1872 passed (the earlier run's one failure was the timing benchmark `budget_views_benchmark_test.dart` under parallel load; it passed alone twice at a median of about 30 ms and passed in the final full run); `./gradlew :app:compileFdroidDebugKotlin :app:testFdroidDebugUnitTest` -- exit 0 (with `JAVA_HOME` set to Android Studio's jbr). Generated `BuildConfig.BUILD_NUMBER = 1` confirmed.

**Residual risks:** Not run on a device or emulator. `sprint-status.yaml` not updated by this run (6-1 still `backlog`). Pre-existing SkSL `fwidth` warning from `medal.frag` prints during tests.

