---
title: 'Story 6.3: F-Droid metadata and recipe'
type: 'feature'
created: '2026-10-25'
status: 'done'
baseline_revision: 'c968fff954b4ee1dac7dc5e550a2da1ef9ad0f38'
review_loop_iteration: 0
followup_review_recommended: false
context:
  - '{project-root}/BudgetBmad/_bmad-output/implementation-artifacts/epic-6-context.md'
  - '{project-root}/docs/spikes/fdroid-repro.md'
  - '{project-root}/docs/release.md'
warnings: [oversized]
deferred:
  - summary: >-
      The epic's `fdroid build` run and the `apksigcopier compare` against the CI-built APK for the same tag have not been executed.
    evidence: |-
      fdroidserver's build needs Linux (its buildserver VM, where `sudo:` runs); this machine has no WSL distro or Docker, and no `v<version>` tag or GitHub Release exists yet. The recipe passes `fdroid readmeta`, `fdroid lint` and `fdroid rewritemeta` (with a dummy key in a scratch copy), and `fdroid scanner` on the three locally built APKs. docs/release.md section 6 gives the steps for Story 6.6.
    location: >-
      metadata/com.budgetmane.app.yml
    severity: medium
  - summary: >-
      The launcher icon has no adaptive (API 26+) or monochrome layer, so some launchers shrink the transparent medal onto a plate.
    evidence: |-
      Only the legacy mipmap-*/ic_launcher.png files exist, as with Flutter's template icon before this story; there is no mipmap-anydpi-v26/ic_launcher.xml.
    location: >-
      android/app/src/main/res/
    severity: low
---

<intent-contract>

## Intent

**Problem:** BudgetMane has no store listing and no finished F-Droid recipe. `docs/spikes/fdroid-repro.md` holds only a draft with placeholders, there's no `fastlane/` directory, and the launcher icon is still Flutter's template icon (byte-identical to `flutter_tools/templates/app/android.tmpl/.../mipmap-xxxhdpi/ic_launcher.png`). So Story 6.6 can't submit to F-Droid.

**Approach:** Add Fastlane metadata in GymMane's layout, with:
- an app icon rendered by a dev-time tool from the production brass medal shader, written both as the store icon and as the launcher mipmaps;
- four phone screenshots captured on an emulator by an integration test over seeded demo data;
- the final recipe `metadata/com.budgetmane.app.yml`, tied to `pubspec.yaml`'s version, with one build per ABI and verification against the GitHub Release APKs;
- a host test that keeps the recipe and the metadata consistent with `pubspec.yaml`, `build.yml` and the spike;
- `docs/release.md` updated with the F-Droid steps and the AD-12 migration rule.

## Boundaries & Constraints

**Always:**
- Recipe values come from the repo: `versionName` and the build number from `pubspec.yaml` (now `0.1.0+1`, so versionCodes 11/12/13); `commit: v<versionName>`; `srclibs: [flutter@<FLUTTER_VERSION from build.yml>]`; `ndk: 28.2.13676358`.
- Each build entry has `output: build/app/outputs/flutter-apk/app-<abi>-fdroid-release.apk` and `binary: https://github.com/thesharmaabhinav/budgetmane/releases/download/v%v/app-<abi>-fdroid-release.apk`.
- The build command is exactly the spike's command, the jni `sed` patch is exactly the spike's, and `PUB_CACHE` is `<workspace>/.pub-cache`.
- The source is relocated to `/home/runner/work/budgetmane/budgetmane`: a `sudo:` step creates the directory, gives it to the build user and bind-mounts the build directory onto it. `prebuild` and `build` `cd` there first, so `output` paths still resolve in the build directory and the pub cache stays inside the scanned tree (no `scandelete` of `.pub-cache`).
- Top-level fields: `AllowedAPKSigningKeys`, `AutoUpdateMode: Version`, `UpdateCheckMode: Tags ^v[0-9.]+$`, `VercodeOperation` (`10*%c+1/2/3`), `UpdateCheckData` reading `pubspec.yaml`, `CurrentVersion`, and `CurrentVersionCode` (the highest code, 13).
- Store text limits (F-Droid/Fastlane): `title.txt` ≤ 50 characters, `short_description.txt` ≤ 80, `full_description.txt` ≤ 4000, each `changelogs/<versionCode>.txt` ≤ 500.
- The listing text is factual: offline, no `INTERNET`, budgets as health bars, XP/levels/awards, SMS capture via notification access plus Paste SMS, backup export; no claims about features that don't exist yet (restore is Story 6.4: don't list it).
- Changelogs exist for exactly the current build's three versionCodes. The icon is a 512×512 PNG. Screenshots `1.png`–`4.png` show Home, Budget detail, Inbox and Awards, in that order.
- The icon tool and the screenshot test are dev-time only, live outside `test/`, and are skipped by plain `flutter test`. CREDITS.md credits the medal-shader icon (CC BY-SA 4.0, same as the rendered badges). Keep GymMane GPLv3 headers on any ported file.

**Never:** No change to `lib/` app behaviour, the drift schema, manifests, Gradle files or workflows. No new pub dependency (`yaml` and `integration_test` are already dev deps). No `INTERNET`. No real personal data in screenshots. Don't invent the release certificate: `AllowedAPKSigningKeys` holds the literal marker `RELEASE_CERT_SHA256` until the key exists, and `docs/release.md` says Story 6.6 replaces it. Don't tag, push or create releases. Don't touch `BudgetBmad/` (except this spec), `.claude/` or `graphify-out/`.

</intent-contract>

## Code Map

- `pubspec.yaml:4` -- `version: 0.1.0+1`; the source of `versionName` and the build number.
- `.github/workflows/build.yml:18` -- `FLUTTER_VERSION: '3.47.7'`; must equal the recipe's `flutter@` srclib.
- `docs/spikes/fdroid-repro.md` -- "Build command", "jni", "Workspace path and `PUB_CACHE`" and "Draft F-Droid recipe" sections; "Story 1.15 must" lists the Story 6.3 items. Update that checklist and point to the new recipe; keep the measured results untouched.
- `android/app/build.gradle.kts:35-58,338-346` -- the per-ABI versionCode `flutter.versionCode*10 + abi` (armeabi-v7a 1, arm64-v8a 2, x86_64 3); `applicationId = "com.budgetmane.app"`; minSdk 24.
- `android/app/src/main/res/mipmap-{mdpi,hdpi,xhdpi,xxhdpi,xxxhdpi}/ic_launcher.png` -- Flutter template icons (48/72/96/144/192 px) to replace with the rendered icon; keep the filenames.
- `tool/badge_art/render_badges_test.dart` + `README.md` -- the pattern to copy for the icon tool: an env-var output dir, skipped without it, `--enable-impeller`, `_loadPhosphorFill()`, `AwardMedalShaderPainter(shader, icon, back, locked)` → `toImage` → PNG.
- `lib/ui/widgets/award_medal.dart:251,279` -- `AwardMedalShaderPainter.iconImage(IconData)` and `backImage()`. Use `PhosphorIconsFill.heart` (health) as the glyph.
- `../GymMane/fastlane/metadata/android/en-US/` -- the layout to follow: `title.txt`, `short_description.txt`, `full_description.txt`, `changelogs/<code>.txt`, `images/icon.png`, `images/phoneScreenshots/<n>.png`. Read-only; the text is GymMane's and must not be copied.
- `lib/main.dart` -- `bootstrap(db)` returns `(container, smsCapture)`; `BudgetManeApp(registrations: buildRegistrations(smsCapture:))`. The screenshot test boots through these with `AppDatabase(driftDatabase(name: 'store_screenshots'))` (never the real `budgetmane` DB; same idea as `integration_test/sqlite_source_test.dart`) and a fixed `clockProvider` override.
- `test/ui/screens/inbox_screen_test.dart:40-80`, `budget_detail_screen_test.dart:90-170`, `awards_screen_test.dart:60-90` -- how to seed categories, budgets (`budgetRepositoryProvider`), transactions (`transactionRepositoryProvider`), pending SMS (`pasteSmsCommand`-style bodies such as the `_swiggy`/`_dmart` constants) and unlocks (`AwardRepository`), and how to navigate to each screen (`NavPill`, budget card tap).
- `test_driver/integration_test.dart` -- the existing driver; add a screenshot driver beside it.
- `test/credits_test.dart` -- the CREDITS section helper; screenshots and the icon aren't under `assets/`, so no forced listing, but add the icon credit by hand.
- `test/tool/release_tag_test.dart` -- where host tests for release tooling live.
- `docs/release.md` -- current steps 1–5; extend it.

## Tasks & Acceptance

**Execution:**
- `tool/app_icon/render_app_icon_test.dart` + `tool/app_icon/README.md` -- When `APP_ICON_OUT` is set, render the brass, unlocked medal with the `PhosphorIconsFill.heart` glyph, on a transparent background, at 512, 192, 144, 96, 72 and 48 px. Write `icon-<px>.png`. Skipped without the variable. The README gives the command and the copy targets.
- `fastlane/metadata/android/en-US/images/icon.png` and the five `android/app/src/main/res/mipmap-*/ic_launcher.png` -- the rendered PNGs (512 for the store; 48/72/96/144/192 for mdpi to xxxhdpi).
- `integration_test/store_screenshots_test.dart` + `test_driver/screenshot_driver.dart` -- Seed a throwaway DB (pass `driftDatabase(name: 'store_screenshots')` to `bootstrap`, then delete the DB on teardown) with:
  - a fixed clock;
  - onboarding done;
  - three budgets (one healthy, one hurt, one near debt);
  - about 15 transactions in INR over the current period;
  - two pending SMS in the Inbox;
  - XP enough for a mid level, and several award unlocks.

  Boot `BudgetManeApp`, call `convertFlutterSurfaceToImage()`, then capture `1` Home, `2` Budget detail, `3` Inbox and `4` Awards with `binding.takeScreenshot`. The driver's `onScreenshot` writes `fastlane/metadata/android/en-US/images/phoneScreenshots/<name>.png`. Run it in `--profile` on the `Pixel_5` AVD, so there's no debug banner. Add a header comment with the run command.
- `fastlane/metadata/android/en-US/{title,short_description,full_description}.txt` and `changelogs/{11,12,13}.txt` -- listing text within the limits; the changelogs describe the first release's features.
- `metadata/com.budgetmane.app.yml` -- The recipe, per Boundaries:
  - metadata fields: `Categories: [Money]`, `License: GPL-3.0-only`, `AuthorName`, `SourceCode`, `IssueTracker`, `Changelog` (GitHub releases URL), `AutoName: BudgetMane`, `RepoType: git`, `Repo`;
  - three `Builds` entries (11/12/13) with `sudo`, `prebuild`, `build`, `output`, `binary`, `srclibs` and `ndk`;
  - the update-check and signing fields.
- `test/tool/fdroid_metadata_test.dart` -- Host test (runs in plain `flutter test`). It parses the recipe with `package:yaml` and checks every **Always** rule against `pubspec.yaml`, `build.yml` and the spike's build command (it extracts the fenced `sh` line under "## Build command"). It checks the Fastlane files exist and are non-empty within their limits. It checks the changelogs are exactly `{build*10+1, +2, +3}`, and that `icon.png` and `phoneScreenshots/1-4.png` are PNGs (`icon.png` 512×512 from the IHDR bytes).
- `docs/release.md` -- Add:
  - (a) the bump step now also adds the three `changelogs/<code>.txt` and updates the recipe's `Builds`/`Current*` (the test fails otherwise);
  - (b) "F-Droid" steps: lint with `fdroid lint`, check the recipe locally with `fdroid build -v -l com.budgetmane.app` on Linux with fdroidserver in an `fdroiddata` checkout, compare against the CI APK with `apksigcopier compare`, replace `RELEASE_CERT_SHA256` in `AllowedAPKSigningKeys` with the lowercase, colon-free certificate SHA-256, then open the `fdroiddata` merge request (Story 6.6);
  - (c) a "Schema changes" rule: from `v1.0.0`, every table change bumps `schemaVersion` via `dart run drift_dev make-migrations` (AD-12), and a backup's `schemaVersion` must open on newer apps;
  - (d) regenerating screenshots and the icon.
- `docs/spikes/fdroid-repro.md` -- Tick the Story 6.3 items that are done, and replace the "Draft F-Droid recipe" body with a pointer to `metadata/com.budgetmane.app.yml`. Keep the results tables.
- `CREDITS.md` -- Credit the app icon (medal shader port, Phosphor heart, CC BY-SA 4.0) and note that the screenshots show the CC BY-SA badge art.

**Acceptance Criteria:**
- Given the repo, when `fastlane/metadata/android/en-US/` is listed, then it has `title.txt`, `short_description.txt`, `full_description.txt`, `changelogs/11.txt`, `12.txt` and `13.txt`, a 512×512 `images/icon.png`, and `images/phoneScreenshots/1.png`–`4.png` showing Home, Budget detail, Inbox and Awards from the real app.
- Given `metadata/com.budgetmane.app.yml`, when `fdroid lint com.budgetmane.app` runs in a scratch fdroiddata layout (`metadata/` + minimal `config.yml`), then it reports no errors, and `fdroid readmeta` parses it.
- Given the recipe, when it is read, then each ABI build uses the spike's flags at the CI workspace path, outputs `app-<abi>-fdroid-release.apk`, and declares `binary:` URLs to the GitHub Release plus `AllowedAPKSigningKeys`, so F-Droid verifies its build against the release APKs.
- Given a `pubspec.yaml` version bump without updating the recipe or changelogs, when `flutter test` runs, then `test/tool/fdroid_metadata_test.dart` fails.
- Given the local release build (`flutter build apk --release --flavor fdroid --split-per-abi --split-debug-info=build/symbols`), when it finishes, then the three APKs exist at the recipe's `output` paths, show the new launcher icon, and `fdroid scanner` on each APK reports no problems.
- Given `docs/release.md`, when it is read, then it states the release and F-Droid steps, including that from `v1.0.0` every schema change needs an AD-12 drift migration.

## Spec Change Log

## Review Triage Log

### 2026-10-25 — Review pass
- verdicts: 35 findings — high 0, medium 3, low 25, false 7, maybe-false 0
- findings:
  - `[medium]` `[defer]` (intent 1) the epic's `fdroid build` + match against the CI APK for a tag is not run — needs Linux and a tagged release (Story 6.6); recorded in `deferred`; lint/readmeta/rewritemeta and the APK scanner run instead.
  - `[low]` `[reject]` (intent 2) the shipped marker makes `fdroid lint`/`readmeta` fail, contradicting the AC — the marker is required by the intent contract, so the fix is a spec edit; verified lint, readmeta and rewritemeta are clean with a 64-hex key in a scratch fdroiddata layout.
  - `[low]` `[reject]` (intent 3) which screen each screenshot shows is not asserted on the host — checked by hand (all four opened and correct); the drive asserts the screen types; a distinct-bytes check was added with blind 13.
  - `[low]` `[reject]` (intent 4) `lib/main.dart` and the mipmaps are outside the epic's shared files — the mipmaps are the spec's icon task; `bootstrap` gains only an optional, default-empty `overrides` with no behaviour change, now tested.
  - `[medium]` `[patch]` (verification-gap 1) recipe build command and jni sed checked against the spike only, not the workflows — new `workflows` group asserts release.yml and build.yml `run` lines equal the spike's command and patch.
  - `[low]` `[patch]` (verification-gap 2) `binary:` names not tied to release.yml uploads — test asserts `apks/app-<abi>-fdroid-release.apk` in the `gh release create` step and matches each `binary:`.
  - `[low]` `[patch]` (verification-gap 3) launcher mipmaps unchecked — test asserts 48/72/96/144/192 px square PNGs.
  - `[low]` `[patch]` (verification-gap 4) `bootstrap(overrides:)` untested — `test/main_test.dart` case added.
  - `[low]` `[reject]` (verification-gap 5) cert test accepts the marker indefinitely — by design until the key exists; docs/release.md section 6 step 1 tells Story 6.6 to replace it, and lint rejects the marker.
  - `[false]` `[reject]` (blind 1) screenshot command lacks `--flavor fdroid` — `pubspec.yaml` sets `flutter: default-flavor: fdroid`.
  - `[low]` `[defer]` (blind 2) no adaptive/monochrome launcher icon — pre-existing (the template icon was legacy-only too); recorded in `deferred`.
  - `[low]` `[patch]` (blind 3) spike checklist ticks unexercised items — relocation and scanner items set back to `[ ]`: "drafted in Story 6.3; verified by the first `fdroid build`, Story 6.6".
  - `[low]` `[patch]` (blind 4) no `MaintainerNotes` — added for the bind mount, in-tree `.pub-cache`, jni sed and SQLite source build; rewritemeta and lint still clean.
  - `[low]` `[reject]` (blind 5) `sudo:` mount assumes the working directory and is unguarded — a missing mount fails loudly at `cd` or `pub get`; docs now say where it runs.
  - `[low]` `[reject]` (blind 6) cert placeholder test — same as verification-gap 5.
  - `[low]` `[patch]` (blind 7) "from step 1" self-reference — now "from section 1".
  - `[low]` `[patch]` (blind 8) award ids unchecked, fixed 3 s wait — ids now asserted against `GameCatalog.awardIds`; the fixed wait stays (dev-time tool, output inspected by hand).
  - `[low]` `[patch]` (blind 9) the screenshot drive installs over `com.budgetmane.app` — docs now say dedicated AVD only.
  - `[false]` `[reject]` (blind 10) pre-release versions ignored by `UpdateCheckMode` — intended: pre-releases are GitHub-only; F-Droid takes stable `v` tags.
  - `[low]` `[reject]` (blind 11) `UpdateCheckData` regex unanchored — `pubspec.yaml` has one `version:` key; anchoring risks changing fdroidserver's matching for no current gain.
  - `[medium]` `[patch]` (blind 12) recipe not checked against release.yml — grouped with verification-gap 1 and 2.
  - `[low]` `[patch]` (blind 13) screenshots could be four copies of one screen — pairwise distinct-bytes assertion added.
  - `[false]` `[reject]` (blind 14) replacing changelogs loses old versions' notes — F-Droid reads fastlane from each version's own commit, where its changelog remains.
  - `[low]` `[reject]` (blind 15) real merchant brands in screenshots — they appear as plain transaction names; changing them needs a new emulator run for no listing requirement.
  - `[false]` `[reject]` (blind 16) `GPL-3.0-only` unconfirmed — no "any later version" wording in `lib/` or `android/`; LICENSE is plain GPLv3.
  - `[low]` `[reject]` (edge 1) a local build without `sudo:` leaves no mount — fails loudly at `cd`; docs now point to the buildserver.
  - `[low]` `[patch]` (edge 2) the docs' local `fdroid build -l` skips `sudo:` — docs now say `fdroid build --server -v -l com.budgetmane.app`.
  - `[low]` `[reject]` (edge 3) the evaluator may outlast the 3 s wait — same as blind 8; screenshots inspected, no overlay.
  - `[low]` `[reject]` (edge 4) 30×100 ms settle may capture a loading state — screenshots inspected; dev-time tool.
  - `[low]` `[reject]` (edge 5) the driver writes relative to the working directory — `flutter drive` runs from the repo root, as documented.
  - `[false]` `[reject]` (edge 6) a malformed pubspec version crashes the test — a loud failure on an invalid version is the desired outcome.
  - `[false]` `[reject]` (edge 7) pre-release tag mismatch — same as blind 10.
  - `[false]` `[reject]` (edge 8) rewritemeta would re-wrap lines — ran `fdroid rewritemeta`: file unchanged apart from CRLF.
  - `[low]` `[reject]` (edge 9) the lint AC cannot pass with the marker — same as intent 2.
  - `[low]` `[patch]` (edge 10) scanner item ticked without a source scan — same as blind 3.

## Design Notes

**Unverifiable here:** the epic's `fdroid build` check needs Linux (F-Droid's build runs in a Linux VM or container, and this machine has no WSL distro or Docker). It also needs a `v<version>` tag and a GitHub Release, which don't exist until Story 6.6. This story verifies everything else locally: `fdroid lint`/`readmeta` on the recipe, `fdroid scanner` on the built APKs, the consistency test, and the real release build. It records the `fdroid build` + `apksigcopier compare` run as a documented Story 6.6 step. The certificate fingerprint is treated the same way, because the release key's SHA-256 lives only in the `RELEASE_CERT_SHA256` repository variable.

**Relocation:** F-Droid builds in `/home/vagrant/build/com.budgetmane.app`. The CI APKs embed paths under `/home/runner/work/budgetmane/budgetmane`, so the recipe bind-mounts the build dir there (as root in `sudo:`) instead of copying it. The scanner still sees the in-tree `.pub-cache`, and `output` stays valid.

```yaml
    sudo:
      - mkdir -p /home/runner/work/budgetmane/budgetmane
      - mount --bind "$PWD" /home/runner/work/budgetmane/budgetmane
```

**Icon:** there is no icon in the UX docs. A brass medal with a heart glyph reuses the award art's own shader (health = budget) and keeps the store icon and the installed launcher icon identical.

## Verification

**Commands:**
- `flutter analyze` -- expected: No issues found.
- `flutter test` -- expected: all pass, including `test/tool/fdroid_metadata_test.dart`.
- `APP_ICON_OUT=<scratch dir> flutter test --enable-impeller tool/app_icon/render_app_icon_test.dart` -- expected: six PNGs, copied to the store icon and the mipmaps.
- `flutter drive --profile -d <Pixel_5 emulator> --driver=test_driver/screenshot_driver.dart --target=integration_test/store_screenshots_test.dart` -- expected: `1.png`–`4.png` written. Open each one and check it shows the named screen with seeded data.
- `flutter build apk --release --flavor fdroid --split-per-abi --split-debug-info=build/symbols` -- expected: three APKs at the recipe's `output` paths.
- In a scratch dir holding `metadata/com.budgetmane.app.yml` and a `config.yml`, with fdroidserver 2.4.5 from a scratch venv: `fdroid readmeta` and `fdroid lint com.budgetmane.app` -- expected: no errors. Then `fdroid scanner <each built APK>` -- expected: no problems.

**Manual checks:**
- Open `fastlane/.../icon.png` and the four screenshots, and check they are correct (no debug banner, no overflow, readable).

## Auto Run Result

Status: done

**Summary:** Story 6.3 adds the F-Droid store listing, the final recipe, an app icon and the release docs.
- `fastlane/metadata/android/en-US/` follows GymMane's layout. The screenshots of Home, Budget detail, Inbox and Awards are captured from the real app over seeded demo data on the `api36` (Pixel 5) emulator.
- The icon is a brass medal with a heart glyph, rendered from the award shader. It also replaces Flutter's template launcher icon.
- `metadata/com.budgetmane.app.yml` has one build per ABI at the CI workspace path, with `binary:` verification against the GitHub Release APKs.
- A host test keeps the recipe in step with `pubspec.yaml`, the spike and both workflows.

**Files changed:**
- `fastlane/metadata/android/en-US/**` -- title, descriptions, changelogs 11/12/13, `icon.png`, `phoneScreenshots/1-4.png`.
- `metadata/com.budgetmane.app.yml` -- the F-Droid recipe, with `MaintainerNotes`; it keeps the cert marker until Story 6.6.
- `tool/app_icon/{render_app_icon_test.dart,README.md}` + `android/app/src/main/res/mipmap-*/ic_launcher.png` -- the icon tool and the rendered launcher icons.
- `integration_test/store_screenshots_test.dart`, `test_driver/screenshot_driver.dart` -- screenshot capture.
- `lib/main.dart` -- optional `overrides` on `bootstrap` (default empty), for the fixed clock.
- `test/tool/fdroid_metadata_test.dart`, `test/main_test.dart` -- consistency tests for the recipe, listing and workflows; a test for `bootstrap`'s overrides.
- `docs/release.md`, `docs/spikes/fdroid-repro.md`, `CREDITS.md` -- the bump, F-Droid, schema-change and screenshot steps; the checklist; the icon credit.

**Review findings:** 35 findings.
- **Patched:** 12 rows in 11 entries. Medium: workflow and release-asset consistency tests. Low: the mipmap, distinct-screenshot and `bootstrap` tests; the spike checklist items unticked; `MaintainerNotes`; doc fixes; award-id asserts.
- **Deferred:** `fdroid build` + `apksigcopier compare` not run (medium); no adaptive launcher icon (low).
- **Rejected as low:** the lint AC vs the marker (spec-level; verified clean with a real-format key), host-level screenshot content, edits outside the shared files, the cert marker test, the unguarded mount, fixed waits, the unanchored regex, brand names, the relative driver path.
- **Rejected as false:** missing `--flavor` (it's the default flavor), pre-release tags, changelog loss, the license id, the malformed-version crash, rewritemeta re-wrapping.

**Follow-up review recommendation:** false. Patched entries by verdict: high 0, medium 1, low 10.

**Verification:**
- `flutter analyze`: no issues found.
- `flutter test`: 1918 passed after the patches (1913 before).
- The icon render and the screenshot drive both ran, and I inspected the PNGs by hand.
- `flutter build apk --release --flavor fdroid --split-per-abi --split-debug-info=build/symbols` produced the three APKs at the recipe's `output` paths.
- fdroidserver 2.4.5: `fdroid scanner` is clean on all three APKs. `readmeta`, `lint` and `rewritemeta` are clean with a dummy 64-hex key and `config/categories.yml` in a scratch fdroiddata layout.

**Residual risks:**
- The epic's `fdroid build` run and the match against a tagged CI APK aren't done: there's no Linux here and no tag yet. Whether the `sudo:` bind mount works inside fdroidserver's buildserver is unconfirmed.
- `AllowedAPKSigningKeys` holds the `RELEASE_CERT_SHA256` marker, so lint fails on the repo copy until Story 6.6.
- The screenshots show "new" dots on the awards and the "SMS capture is off" card.
- This run did not update `sprint-status.yaml`.
