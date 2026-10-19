---
title: 'Story 1.15: Signed release workflow'
type: 'feature'
created: '2026-10-18'
baseline_revision: '4b5cb7c3a41fd0c271af4172835cfa54a12ff387'
status: 'done'
review_loop_iteration: 0
followup_review_recommended: true
context:
  - '{project-root}/_bmad-output/implementation-artifacts/epic-1-context.md'
  - '{project-root}/../docs/spikes/fdroid-repro.md'
warnings: ['oversized']
deferred:
  - summary: >-
      Pin third-party GitHub Actions (subosito/flutter-action, actions/setup-java, checkout, artifact actions) to full commit SHAs, at least in release.yml where the release keystore is on disk.
    evidence: |-
      release.yml's build job runs subosito/flutter-action@v2 and other tag-pinned actions in the same job that writes the release keystore and passwords; a moved tag would run code next to the key. Tag pinning is the repo-wide convention inherited from build.yml, so this is a pre-existing hardening gap, not introduced by Story 1.15.
    location: >-
      .github/workflows/release.yml
    severity: medium
---

<intent-contract>

## Intent

**Problem:** There is no way to ship BudgetMane: release builds are signed with the debug key, split-per-abi APKs get Flutter's `abi × 1000 + code` versionCodes instead of AD-13's `code × 10 + abi`, and no workflow turns a `v<semver>` tag into a GitHub Release.

**Approach:** Port GymMane's signing (`android/key.properties`, written only by CI from Secrets) and per-ABI versionCode into `android/app/build.gradle.kts`, and add `.github/workflows/release.yml`: on a `v*` tag push it validates the tag with a small tested Dart tool, builds the split APKs exactly as the Story 1.7 spike records, checks them, and publishes a GitHub Release (pre-release below `v1.0.0` or with a suffix).

## Boundaries & Constraints

**Always:**
- Build command exactly `flutter build apk --release --flavor fdroid --split-per-abi --split-debug-info=build/symbols`; no `--build-name`/`--build-number`; `PUB_CACHE=${{ github.workspace }}/.pub-cache`; flutter-action `cache: false`; jni `--build-id=none` sed on the workspace pub cache only; the same no-download / prebuilt-hash / build-id checks as `repro-build` (extracted to one shared script both workflows call).
- Tag rule: `^v(0|[1-9]\d*)\.(0|[1-9]\d*)\.(0|[1-9]\d*)(-[0-9A-Za-z-]+(\.[0-9A-Za-z-]+)*)?$`, no leading zeros in numeric pre-release identifiers, no `+build` part. The tag without `v` must equal the `pubspec.yaml` version name (the part before `+`), so the APK's versionName is the tag. Pre-release iff major is 0 or a suffix exists.
- ABI codes (GymMane): `armeabi-v7a` 1, `arm64-v8a` 2, `x86_64` 3. `versionCode = flutter.versionCode × 10 + abi`, set through `androidComponents.onVariants` output `versionCode`; Flutter's own ABI override is turned off with `force-version-code-ignoring-abi=true` in `android/gradle.properties`. Non-split (universal) outputs keep `flutter.versionCode`.
- Signing: if `android/key.properties` exists, the `release` signing config uses its `storeFile`/`storePassword`/`keyAlias`/`keyPassword` (a missing key fails the build with a message naming it); otherwise release builds keep the debug key (local and `build.yml` builds). CI writes the keystore and `key.properties` from secrets `RELEASE_KEYSTORE_BASE64`, `RELEASE_KEYSTORE_PASSWORD`, `RELEASE_KEY_ALIAS`, `RELEASE_KEY_PASSWORD`; the keystore goes to `$RUNNER_TEMP`, never the workspace. A missing secret fails the job before building.
- After the build, CI fails unless every APK verifies with `apksigner` and its signer SHA-256 equals repo variable `RELEASE_CERT_SHA256` (one key forever, AD-13), each APK's `versionCode` (`aapt2 dump badging`) equals pubspec build × 10 + abi, and no APK declares `android.permission.INTERNET`.
- Before publishing, if an earlier GitHub Release exists, the new `arm64-v8a` versionCode must be greater than that release's `arm64-v8a` APK versionCode.
- Least privilege: the build job has `contents: read`; only the publish job has `contents: write`. Publishing uses the runner's `gh` CLI (no third-party release action). Assets keep Flutter's names `app-<abi>-fdroid-release.apk`. Pre-release notes are exactly `Pre-release: may require reinstall; data may not carry over`.
- The release workflow also runs `flutter analyze` and `flutter test` before building.
- `build.yml`'s repro jobs also run on `v*` tag pushes, so each released commit has a repro proof.
- `docs/release.md` (new) documents: creating the keystore, the four secrets and the variable, bumping `pubspec.yaml`, tagging, and the manual install-over check.

**Never:**
- A keystore, `key.properties` or certificate passwords in the repo; `key.properties` stays gitignored (already in `android/.gitignore`).
- The F-Droid recipe, Fastlane metadata or emulator `integration_test` job (Stories 6.3/6.6; the emulator item stays in `deferred-work.md`).
- Changing the build command, hook settings, NDK, `applicationId`, flavors or any `lib/` code.
- Renaming APKs or using GymMane's `workflow_dispatch` trigger.

## I/O & Edge-Case Matrix

| Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----------|--------------|---------------------------|----------------|
| v0 tag | `v0.1.0`, pubspec `0.1.0+1` | prerelease true; release notes = pre-release text; 3 APKs with codes 11/12/13 | N/A |
| rc tag | `v1.2.3-rc.1`, pubspec `1.2.3-rc.1+7` | prerelease true | N/A |
| stable tag | `v1.0.0`, pubspec `1.0.0+20` | prerelease false; notes empty | N/A |
| Bad semver | `v1.2`, `1.2.3`, `v01.2.3`, `v1.2.3-01`, `v1.2.3+5`, `v1.2.3-` | tag job fails; nothing built | tool exits non-zero with message |
| Pubspec mismatch | `v0.2.0`, pubspec `0.1.0+1` | tag job fails | message names both versions |
| Missing secret | any secret empty | build job fails before `flutter build` | `::error::` names the secret |
| Wrong key | signer ≠ `RELEASE_CERT_SHA256` (or variable unset) | build job fails; nothing published | `::error::` with both fingerprints |
| No version bump | earlier release arm64 code ≥ new code | publish job fails before creating the release | `::error::` with both codes |
| Local build | no `key.properties` | release APKs debug-signed; codes `code×10+abi` | N/A |

</intent-contract>

## Code Map

- `android/app/build.gradle.kts` -- `buildTypes.release` uses `signingConfigs.getByName("debug")` with a "Story 1.15" comment; `androidComponents { onVariants(selector().withBuildType("release")) … }` already exists for the manifest check (add versionCode in a separate `onVariants` over all variants, or the same block if release-only is enough — split APKs only exist for `--split-per-abi`). Imports at top: add `java.util.Properties`, `com.android.build.api.variant.FilterConfiguration`.
- GymMane reference (read-only): `../GymMane/android/app/build.gradle.kts:11-14,45-75` (key.properties loading, release signingConfig, `abiCodes` map) and `../GymMane/.github/workflows/build-apk.yml` (signing step, jni patch). GymMane uses the legacy `applicationVariants` API; BudgetMane uses `androidComponents` (AGP 9.1, `android.newDsl=false`).
- Flutter `packages/flutter_tools/gradle/src/main/kotlin/FlutterPlugin.kt:657-677` -- with `split-per-abi`, sets `versionCodeOverride = abi(1/2/4) × 1000 + code` via the legacy API unless project property `force-version-code-ignoring-abi` is true (`FlutterPluginUtils.kt:59,321`).
- `android/gradle.properties` -- add `force-version-code-ignoring-abi=true` with a comment.
- `.github/workflows/build.yml:155-214` -- jni patch and "Check SQLite was compiled from source" (inline bash); move the check body to `tool/ci/check_native_libs.sh` (args: build log path) and call it from both workflows. `repro-build.if` (`:130-135`) gains `startsWith(github.ref, 'refs/tags/v')`. Header comment "Signing and releases arrive in Story 1.15" updated.
- `docs/spikes/fdroid-repro.md` -- source of the build command and checks; tick the Story 1.15 items done here (signing, keep checks, PUB_CACHE) and leave recipe/emulator items to 6.3/6.6 with a note.
- `pubspec.yaml:4` -- `version: 0.1.0+1`; read by the tag tool via regex (`yaml` is not a direct dependency).
- `CREDITS.md` "GymMane code (GPLv3)" list -- add the ported signing/ABI-versionCode Gradle code and release workflow steps.

## Tasks & Acceptance

**Execution:**
- [x] `tool/release_tag.dart` (new) -- pure `ReleaseTag parseReleaseTag(String tag, String pubspecVersion)` (throws `FormatException` with a message) returning `version`, `prerelease`; `main(args)` = `[tag, pubspecPath]`, reads `version:` from the pubspec, prints `prerelease=<bool>` and `build_number=<n>` lines for `$GITHUB_OUTPUT`, exits 1 with the message on error. No package imports beyond `dart:io`.
- [x] `test/tool/release_tag_test.dart` (new) -- every tag row of the matrix (valid, invalid, mismatch) plus pubspec parsing.
- [x] `android/app/build.gradle.kts`, `android/gradle.properties` -- signing from `key.properties`; per-ABI versionCode; Flutter override off.
- [x] `tool/ci/check_native_libs.sh` (new, executable bit via `git update-index --chmod=+x`) + `.github/workflows/build.yml` -- extracted check; tag trigger for repro jobs.
- [x] `.github/workflows/release.yml` (new) -- jobs `tag` → `build` → `publish` per Always.
- [x] `docs/release.md` (new), `docs/spikes/fdroid-repro.md`, `CREDITS.md` -- docs and credits.

**Acceptance Criteria:**
- Given `flutter build apk --release --flavor fdroid --split-per-abi --split-debug-info=build/symbols` locally with no `key.properties`, when `aapt2 dump badging` reads the three APKs, then their versionCodes are 11, 12, 13 and none lists `android.permission.INTERNET`.
- Given a throwaway keystore in a local `android/key.properties`, when the same build runs, then `apksigner verify --print-certs` shows that key's SHA-256 on every APK; with the file removed the APKs are debug-signed again.
- Given `release.yml`, when read, then on `push: tags: ['v*']` the `tag` job runs first and gates `build`, and the build steps match the spike's command, `PUB_CACHE`, `cache: false`, jni patch and native-lib checks.
- Given `flutter analyze` and `flutter test`, when run, then zero issues and all pass; `bash -n` passes on the new script.

## Spec Change Log

## Review Triage Log

### 2026-10-19 — Review pass
- verdicts: 27 findings — high 0, medium 3, low 20, false 3, maybe-false 1
- findings:
  - `[medium]` `[patch]` (verification-gap) `tool/release_tag.dart` `main()` stdout is never tested; renaming `prerelease=` would publish v0.x tags as full releases — Patched: CLI tests via `Process.run` assert exact stdout for v0/v1 tags, exit 1 + stderr on mismatch, and the repo's own pubspec.
  - `[maybe-false]` `[reject]` (edge) `dart run` could print hook lines to stdout and corrupt `$GITHUB_OUTPUT` — Locally stdout is exactly the three key lines (hook noise goes to stderr); if it did happen the tag job fails loudly, so at most low. Settle by the first real tag run.
  - `[low]` `[reject]` (edge) A `v*` tag on a non-main commit is released — Tags are pushed only by maintainers following `docs/release.md`; the fix adds a guard step plus full-history fetch.
  - `[low]` `[reject]` (edge) Two tags pushed at once can both pass the bump check — Not an everyday event; the fix adds a cross-tag concurrency lock.
  - `[false]` `[reject]` (edge) Newest release by `createdAt` may not hold the highest versionCode — Every published release had to beat its predecessor, so by induction the newest one holds the max.
  - `[low]` `[patch]` (edge) Re-running publish after a partial `gh release create` fails with "already exists" — Patched with the blind retry row: `docs/release.md` retry now runs `gh release delete <tag> --cleanup-tag --yes`.
  - `[low]` `[patch]` (edge) `uses-permission-sdk-23` INTERNET passes the APK check — Patched: regex matches both forms; harness case added (Gradle's merged-manifest check already caught it).
  - `[low]` `[patch]` (edge) Non-Latin-1 or leading-space passwords mangled by `Properties.load(InputStream)` — Patched: Gradle reads `key.properties` as UTF-8; verified a build signed with password `pässwörd1`. Leading whitespace left as is (unlikely).
  - `[low]` `[reject]` (edge) An ABI outside `abiCodes` keeps the base versionCode — Flutter 3.47.7 splits only the three mapped ABIs; the fix adds a branch for an unreachable case.
  - `[low]` `[reject]` (edge) A stale `android/key.properties` fails debug builds at configuration — Failing loudly on a broken signing file is correct; deferring to the task graph adds complexity.
  - `[low]` `[reject]` (blind) Release can be built from any commit — Same as the edge non-main row.
  - `[low]` `[patch]` (blind) Docs present the tag-push repro proof as a gate — Patched: `docs/release.md` says it runs in parallel, does not block publishing, and must be checked before announcing.
  - `[medium]` `[patch]` (blind) `--split-debug-info` symbols are discarded, so release stack traces can't be symbolized — Patched: `build` uploads `build/symbols` as `release-symbols` (90 days).
  - `[low]` `[reject]` (blind) No SHA256SUMS or fingerprint in release notes — Not asked by the story; users can read the signer with `apksigner`; adds release surface.
  - `[medium]` `[defer]` (blind) Third-party actions pinned by tag next to the release key; build checkout persists credentials — Tag pinning is the pre-existing repo convention (build.yml); deferred. The persisted token is read-only (`contents: read`).
  - `[low]` `[patch]` (blind) Retry docs miss deleting an already-created release — Patched (see edge row).
  - `[low]` `[patch]` (blind) `key.properties` escaping handles only backslashes — Patched with the edge UTF-8 row.
  - `[low]` `[reject]` (blind) Harness doesn't cover `check_native_libs.sh`; jq stub hides the filter locally — The native-libs script is moved code already proven by CI repro runs; CI runners have real jq, which the harness uses when present.
  - `[low]` `[patch]` (blind) Tracking not updated (sprint-status still backlog, tasks unticked) — Patched: `sprint-status.yaml` 1-15 → review; tasks ticked at finalize. The `deferred-work.md` emulator entry stays open as written.
  - `[low]` `[patch]` (blind) PKCS12 keystores can't have a separate key password — Patched: `docs/release.md` states `RELEASE_KEY_PASSWORD` must equal `RELEASE_KEYSTORE_PASSWORD`.
  - `[low]` `[reject]` (blind) Version-bump check runs last; tag job installs full Flutter — Efficiency only; both still fail before publishing.
  - `[low]` `[reject]` (intent) `release.yml` is never run end to end — Needs a real tag push with secrets; recorded as a residual risk.
  - `[low]` `[reject]` (intent) Gradle signing/versionCode have no automated test — Verified by local builds (11/12/13, release-key and debug signing) and re-checked on real APKs by `check_release_apks.sh` in every release run.
  - `[low]` `[reject]` (intent) Install-over is checked by proxy (pinned cert + higher versionCode) — By design; the device step is manual in `docs/release.md` §5.
  - `[false]` `[reject]` (intent) Behaviour beyond the epic (tag = pubspec, pinned cert, analyze/test) — These are the spec's stated rules, not defects.
  - `[false]` `[reject]` (intent) F-Droid recipe items moved, not done — Epic 6 Story 6.3 owns the recipe and `fdroid build`; the emulator job stays deferred.
  - `[low]` `[patch]` (intent) Process state differs from the work — Same root cause as the blind tracking row; patched there.

## Design Notes

- **Why force-ignore + new API:** Flutter applies its `×1000` ABI override through the legacy variant API after our build script runs, so a GymMane-style legacy override would be overwritten. Turning Flutter's off by its documented property and setting the code in `onVariants` gives one owner. F-Droid builds read the same `gradle.properties`, so codes match.
- **Why tag == pubspec name:** the spike forbids `--build-name`, so the tag can't set the version; requiring a match stops a `v0.2.0` release that installs as `0.1.0`.
- **Why a pinned cert variable:** "installs over the previous APK signed with the same key" can't be checked on a device in CI; pinning the fingerprint and requiring a higher versionCode than the previous release are the two conditions Android checks on update. A real device install stays a manual step in `docs/release.md`.

## Verification

**Commands:**
- `dart run tool/release_tag.dart v0.1.0 pubspec.yaml` -- expected: `prerelease=true`, `build_number=1`.
- `dart run tool/release_tag.dart v0.2.0 pubspec.yaml` -- expected: exit 1, mismatch message.
- `flutter build apk --release --flavor fdroid --split-per-abi --split-debug-info=build/symbols` then `aapt2 dump badging` per APK -- expected: versionCode 11/12/13.
- `flutter analyze` -- expected: "No issues found!"
- `flutter test` -- expected: all pass.

## Auto Run Result

**Summary:** Pushing a `v<semver>` tag now produces a signed GitHub Release. `.github/workflows/release.yml` runs `tag` → `verify` → `build` → `publish`:
- `tag`: `tool/release_tag.dart` checks the tag is semver with no `+build`, that it equals the `pubspec.yaml` version name, and decides pre-release (major 0 or a suffix).
- `verify`: `flutter analyze` and `flutter test`.
- `build`: checks secrets, builds the split APKs with the Story 1.7 spike's exact command, settings and native-lib checks, and signs them from GitHub Secrets (keystore in `$RUNNER_TEMP`). Every APK must carry the signer pinned in `RELEASE_CERT_SHA256`, versionCode `build × 10 + abi`, versionName = tag, and no INTERNET. It also uploads the debug symbols.
- `publish`: requires a versionCode above the previous release's, then runs `gh release create`. Pre-releases get the "may require reinstall" notes.

Gradle signs from a gitignored `android/key.properties` when one exists (debug key otherwise). It sets per-ABI versionCodes through `androidComponents`, with Flutter's own `×1000` override turned off.

**Files changed:**
- `.github/workflows/release.yml` (new) -- the tag-triggered signed release.
- `.github/workflows/build.yml` -- uses the shared native-lib script, runs the repro jobs on `v*` tags, and runs the release-check harness in `verify`.
- `android/app/build.gradle.kts` -- release signing from `key.properties` (read as UTF-8); per-ABI versionCode.
- `android/gradle.properties` -- `force-version-code-ignoring-abi=true`.
- `tool/release_tag.dart` (new) + `test/tool/release_tag_test.dart` (new) -- the tag/pubspec check and its unit and CLI tests.
- `tool/ci/check_native_libs.sh`, `check_release_secrets.sh`, `check_release_apks.sh`, `check_version_bump.sh` (new) -- CI checks moved out of the workflows; `tool/ci/test/run_tests.sh` (new) is their stub-based harness.
- `docs/release.md` (new) -- keystore, secrets, bump, tag, retry and the manual install-over check.
- `docs/spikes/fdroid-repro.md`, `CREDITS.md`, `.gitattributes` -- spike checklist status, GymMane credit, LF for `*.sh`.

**Review findings:** 27 (high 0, medium 3, low 20, false 3, maybe-false 1).
- Patched: 2 medium and 8 low rows (some share a fix).
  - Medium: CLI tests for the tag tool's `$GITHUB_OUTPUT` lines; the release debug symbols are now uploaded.
  - Low: `uses-permission-sdk-23` INTERNET check; key.properties read as UTF-8; three `docs/release.md` fixes (delete the release on retry, repro jobs don't gate publishing, PKCS12 needs one password); sprint-status updated.
- Deferred: SHA-pinning third-party actions (medium, pre-existing convention).
- Rejected, each with its reason in the Review Triage Log:
  - 12 low: a tag on a non-main commit ×2, two concurrent tags, an unmapped ABI, a stale key.properties failing debug builds, no checksum file, untested native-libs script and jq stub, version-bump check ordering, never run end to end, no Gradle test, install-over checked by proxy.
  - 3 false: newest release holds the max code by induction; extra rules are the spec's; F-Droid items belong to 6.3.
  - 1 maybe-false: hook noise on stdout.

**Follow-up review recommended:** true. Patched counts: high 0, medium 2, low 8. The unverified risk is that `release.yml` has never run on GitHub. The `$GITHUB_OUTPUT` wiring, the real `gh release list`/`jq` filter, `apksigner` output on the runner and the symbols upload are exercised only by stubs and local runs until the first `v0.1.0` tag push.

**Verification:**
- `dart run tool/release_tag.dart v0.1.0 pubspec.yaml` prints `version=0.1.0`, `prerelease=true`, `build_number=1`; with `v0.2.0` it exits 1 with a mismatch message.
- Local split build with no `key.properties`: `aapt2` shows versionCodes 11/12/13 and no INTERNET.
- Build with a throwaway PKCS12 key whose password is `pässwörd1`: `check_release_apks.sh` passes on the real APKs (signer matches, codes 11/12/13).
- `flutter analyze`: "No issues found!". `flutter test`: 551 passed.
- `bash tool/ci/test/run_tests.sh`: 23 passed (jq stub locally). `bash -n` is clean on every script.

**Residual risks:**
- First real release: the secrets and `RELEASE_CERT_SHA256` must be set, and the workflow has not yet run on GitHub.
- Install-over on a real device is a manual step (`docs/release.md` §5).
- The emulator `integration_test` job is still deferred (`deferred-work.md`). Third-party actions are still tag-pinned.
