---
title: 'Story 1.7: F-Droid reproducibility spike'
type: 'chore'
created: '2026-10-17'
status: 'done'
route: 'dispatch'
baseline_commit: '9351c4593481108db5a3b9912e30aa918b227ee7'
review_loop_iteration: 0
context:
  - '{project-root}/_bmad-output/implementation-artifacts/epic-1-context.md'
---

<frozen-after-approval reason="human-owned intent — do not modify unless human renegotiates">

## Intent

**Problem:** The release APK gets SQLite from `package:sqlite3` 3.7.1's build hook. By default the hook downloads prebuilt `libsqlite3.<abi>.android.so` files from GitHub during the build, and `.dart_tool/hooks_runner/shared/sqlite3/build/download-*` shows this already happens here. F-Droid rejects prebuilt binaries, and nothing yet proves that two clean builds of the same commit are byte-identical (AD-13, NFR4, assumption A6).

**Approach:**
- Switch the Android build to the hook's `source: source` mode, so it compiles a pinned SQLite amalgamation that lives in the repo.
- Apply `--build-id=none` to every native library built from source: sqlite3 through the hook's `additional_flags`, and `jni` 1.1.0's `libdartjni.so` through GymMane's `sed` patch of its `CMakeLists.txt`.
- Prove reproducibility in CI. Two independent runners each build the release APKs at the same workspace path that F-Droid uses, then a third job compares them with `apksigcopier compare`.
- Record the exact flags and settings in `docs/spikes/fdroid-repro.md` for Story 1.15.

**Decisions (human, 2026-10-17):**
1. Vendor the SQLite 3.54.0 amalgamation (`sqlite3.c`, `sqlite3.h`) in `third_party/sqlite/`, with a README that gives the version, URL and SHA3-256.
2. The repro jobs run on pushes to `main`, on pull requests, and on `workflow_dispatch`. A branch push whose head commit message contains `[repro]` also runs them, since `workflow_dispatch` needs the workflow on `main` first.
3. Prove the library loads at runtime with `integration_test` (SDK dev dependency). One test opens `AppDatabase` and asserts `sqlite_version()` is `3.54.0`, run with `--profile` on the `api36` emulator.
4. The agent may push this branch to `origin` (no PR) to run CI, and records the run link and hashes in the doc.

## Boundaries & Constraints

**Always:**
- The vendored SQLite version equals the one `sqlite3` 3.7.1 bundles (3.54.0). The hook's default compile options stay on.
- The build command is exactly `flutter build apk --release --flavor fdroid --split-per-abi --split-debug-info=build/symbols`.
- Version name and code come only from `pubspec.yaml`.
- `PUB_CACHE` is the fixed workspace path.

**Never:**
- `sqlite3_flutter_libs` as a direct dependency, or `source: system` (Android's `libsqlite.so` is not a public NDK library).
- Any prebuilt `.so` in the repo.
- Patching the global pub cache on a dev machine.
- Release signing or keystores (Story 1.15).
- Changing `lib/`, the schema, or `BudgetBmad/`.
- Shipping a workaround if the outputs differ. A failure ends with a correct-course on the architecture spine.

## I/O & Edge-Case Matrix

| Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----------|--------------|---------------------------|----------------|
| Source compile | release build, Android target | each `app-<abi>-fdroid-release.apk` has `lib/<abi>/libsqlite3.so` built by the hook, whose sha256 is not in `asset_hashes.dart` | the CI step fails if any `sqlite3/build/download-*` dir exists or the build log mentions `github.com/simolus3` |
| Host tests | `flutter test` on Windows/Linux | still uses the hook's default (prebuilt) host library | N/A (test-only, never shipped) |
| Repro match | two runners, same commit | `apksigcopier compare` passes for all three ABIs | the compare job fails and names the ABI |
| Repro mismatch | outputs differ | `diffoscope` output is attached as an artifact and the cause goes in the doc | the story ends with a correct-course and no workaround |

</frozen-after-approval>

## Code Map

- `pubspec.yaml` -- Add a top-level `hooks.user_defines.sqlite3` block:
  - `source: {android: source, default: sqlite3}`
  - `path: third_party/sqlite/sqlite3.c`, relative to the workspace root
  - `additional_flags: ['-Wl,--build-id=none']`
  
  Parsing is at `sqlite3-3.7.1/lib/src/hook/compile/description.dart` L19-133, and the defaults apply unless `default_options: false`.
- `sqlite3-3.7.1/hook/build.dart` -- Reference only. The `CompileSqlite` branch passes `additionalFlags` to `CBuilder`.
- `jni-1.1.0/src/CMakeLists.txt` L52-55 -- `-Wl,` link options. GymMane's patch is `sed -i -e 's/-Wl,/-Wl,--build-id=none,/' "$PUB_CACHE"/hosted/pub.dev/jni-*/src/CMakeLists.txt` (`../GymMane/.github/workflows/build-apk.yml` L108-112). It is applied only to the CI workspace `PUB_CACHE`.
- `.github/workflows/build.yml` -- The existing `verify` and `release-build` jobs stay as they are. `env.PUB_CACHE` is already `${{ github.workspace }}/.pub-cache` (path `/home/runner/work/budgetmane/budgetmane`, which F-Droid relocates to).
- `android/app/build.gradle.kts` -- Has no native config, so it is probably unchanged. Release is still signed with the debug key, which is why the comparison uses `apksigcopier compare` rather than `cmp`.
- `.gitignore` -- `/build/` already ignores `build/symbols`.
- `CREDITS.md` -- Add SQLite (public domain) and the `jni` patch from GymMane.

## Tasks & Acceptance

**Execution:**
- [x] `third_party/sqlite/` -- Add `sqlite3.c` and `sqlite3.h` from `sqlite-amalgamation-3540000.zip`, and a README with the version, URL and SHA3-256 checked against sqlite.org.
- [x] `pubspec.yaml` -- Add the hook user-defines from the Code Map, then run `flutter pub get` (the lockfile is unchanged).
- [x] `.github/workflows/build.yml` -- Add a `repro-build` matrix job (`[a, b]`). Gate it with a job `if:` set by Decision 2, and add `workflow_dispatch` to `on:`. Each run does:
  - checkout, Java 17 and Flutter
  - `pub get --enforce-lockfile`
  - the jni `sed` patch
  - the exact build command
  - the no-download check
  - upload of the 3 APKs as `apks-<run>`

  Then add a `repro-compare` job (`needs: repro-build`) that installs pinned `apksigcopier` and runs `apksigcopier compare` per ABI. On a mismatch it also runs `diffoscope` and uploads the report.
- [x] `pubspec.yaml`, `integration_test/sqlite_source_test.dart` -- Add `integration_test: {sdk: flutter}` to dev_dependencies. Add a test that opens `AppDatabase.open()` and asserts `SELECT sqlite_version()` is `3.54.0`, then closes it. Make sure `test/architecture_test.dart` still passes.
- [x] `docs/spikes/fdroid-repro.md` -- Record:
  - the Flutter, NDK and AGP versions
  - the exact build command
  - the hook settings
  - the jni patch
  - `PUB_CACHE` and the workspace path
  - the comparison method
  - the local and CI results with run links and hashes
  - a draft F-Droid recipe (`prebuild` sed, `build` command, `output` pattern)
  - a "Story 1.15 must" checklist
- [x] `CREDITS.md` -- Add the credits from the Code Map.

**Acceptance Criteria:**
- Given a clean local release build on Windows, when it finishes, then `.dart_tool/hooks_runner/shared/sqlite3/build/` holds no new `download-*` dir and the APK's `libsqlite3.so` hash matches none in `asset_hashes.dart`.
- Given the `api36` emulator, when `flutter drive --profile --driver=test_driver/integration_test.dart --target=integration_test/sqlite_source_test.dart` runs (or the `flutter test integration_test --profile` equivalent), then the test passes.
- Given the branch pushed with a `[repro]` commit, when `repro-compare` runs, then all three ABIs match and the doc links the run.
- Given `flutter analyze` and `flutter test`, when they run, then they report zero issues and all tests pass.

## Implementation Notes

- **Implemented by a subagent** and verified here against the diff. `flutter analyze` reports no issues and `flutter test` passes 197 tests. The `sqlite3.c` SHA3-256 matches sqlite.org's 3.54.0 release log.
- **CI proof:** [run 39058574529](https://github.com/thesharmaabhinav/budgetmane/actions/runs/39058574529) on `5bc8bce` (`[repro]`) passed all five jobs, and `repro-compare` matched all three ABIs. The branch was pushed with no PR (Decision 4), and the run was polled read-only through the Actions API.
- **Choices the spec left open:**
  - `.gitattributes` marks `third_party/sqlite/sqlite3.* -text`, because `autocrlf=true` would otherwise break the hash.
  - The repro jobs use `cache: false`, so the jni patch never reaches a shared cache.
  - The build-id `readelf` check covers both `libsqlite3.so` and `libdartjni.so`.
- **Lockfile:** `integration_test` adds five SDK and transitive entries (`flutter_driver`, `fuchsia_remote_debug_protocol`, `integration_test`, `sync_http`, `webdriver`). The hook settings changed nothing.
- **Matrix coverage:**
  - Source compile: covered by the `repro-build` check step, which ran green, and by the local build.
  - Host tests: covered by `flutter test`, which ran on the prebuilt host DLL.
  - Repro match: covered by `repro-compare`.
  - Repro mismatch: the `diffoscope` path runs only on failure, so it has not run.
- **Local caveat:** `flutter test` re-creates `download-2d389501`, the Windows host DLL. The "no new download-*" check therefore holds only right after a build. Local builds keep a build-id in `libdartjni.so`, because the patch is CI-only.

## Spec Change Log

## Review Triage Log

| # | Layer | Finding | Verdict | Route | Evidence |
|---|---|---|---|---|---|
| 1 | verification-gap | The vendored `sqlite3.c` and `sqlite3.h` are never checked against the README SHA3-256 values | medium | patch | Filed evidence: no job hashes `third_party/sqlite/`. An altered file would pass `repro-compare` and the prebuilt-hash check. Fix: a hash step in `verify`. |
| 2 | verification-gap, blind | The runtime-load integration test never runs in CI | medium | defer | Filed evidence: no workflow mentions `integration_test`, and the test ran once by hand on x86_64. CI needs an emulator, which fits Story 1.15's release workflow. |
| 3 | blind, edge | The draft recipe never relocates the source to `/home/runner/work/budgetmane/budgetmane`, which contradicts the doc | low | patch | The recipe only sets `PUB_CACHE=$(pwd)/.pub-cache`, while F-Droid builds under its own dir. GymMane's comment says F-Droid relocates, so the step must be in the recipe. Fix is doc-only. |
| 4 | blind, edge | The draft recipe has `versionCode: 1` for the split arm64 APK | low | patch | `--split-per-abi` offsets per-ABI versionCodes, so F-Droid's check would fail as written. Mark it a placeholder. |
| 5 | blind | The NDK is not pinned; it comes only from `flutter.ndkVersion` | low | patch | NDK clang now decides the `libsqlite3.so` bytes, and F-Droid installs the NDK the recipe names. Add `ndk:` and a checklist item. |
| 6 | blind | `scandelete: .pub-cache` is unexplained | low | patch | scandelete runs after prebuild, so it would delete the pub cache that `build` needs. Remove it. |
| 7 | blind, edge | The integration test opens the production `budgetmane` database | low | patch | `AppDatabase.open()` is `driftDatabase(name: 'budgetmane')`, so a profile run over an installed app opens or migrates the real ledger. Direct correction: a throwaway name. |
| 8 | blind, edge | `sqlite_version()` cannot tell the source build from the prebuilt one | low | reject | On Android, the CI hash and no-download checks prove the only bundled `libsqlite3.so` is the hook-built one. The test proves it loads. A compile-option probe would add surface beyond Decision 3. |
| 9 | blind | The prebuilt-hash `grep` passes silently if `asset_hashes.dart` changes format | low | reject | Needs a future `package:sqlite3` format change, and the fix adds a guard. The no-download check still applies. |
| 10 | blind | No assertion that the workspace path equals F-Droid's | low | reject | Needs a repo rename. A mismatch would still compare equal between the runners, and only the recipe parity depends on it. |
| 11 | blind | PR plus `[repro]` push runs the matrix twice | low | reject | Rare, and costs runner minutes only. |
| 12 | blind | The diffoscope step runs on any failure and hides diffoscope's own errors with `\|\| true` | low | reject | Only diagnostic, on an already-failed job. |
| 13 | blind | `apksigcopier` has no hash pin | low | reject | The workflow pins actions by tag and not by hash either, so this matches house practice. |
| 14 | edge | The non-verbose build log may never print the simolus3 URL | maybe-false | reject | Settle by checking whether hooks print download URLs without `-v`. If they don't, the grep is redundant, but the `download-*` and hash checks still catch a fetch, so at most low. |
| 15 | edge | `nullglob` passes if the hook output dir moves | low | reject | Needs a hooks_runner layout change, and the hash check still catches prebuilts. The fix adds a guard. |
| 16 | edge | The jni `grep` matches any `-Wl,` line, not just the Android one | low | reject | The `readelf` build-id check on `libdartjni.so` catches a miss. |

## Design Notes

- **Host keeps prebuilt.** A source build on Windows hosts would need MSVC on every dev machine, and host libraries never ship. The per-OS `source` map keeps `flutter test` working as today.
- **Why CI is the proof.** This machine has no Docker or WSL distro. The F-Droid build server reproduces at `/home/runner/work/budgetmane/budgetmane` with the same `PUB_CACHE`, so two GitHub runners model it exactly. Local Windows builds prove only the source compile.

## Verification

**Commands:**
- `flutter build apk --release --flavor fdroid --split-per-abi --split-debug-info=build/symbols` -- expected: succeeds, compiling `sqlite3.c` (seen in `.dart_tool/hooks_runner/` output, no `download-*`).
- `unzip -l build/app/outputs/flutter-apk/app-arm64-v8a-fdroid-release.apk | grep libsqlite3.so` -- expected: present.
- `flutter analyze` / `flutter test` -- expected: no issues / all pass.
