---
title: 'Story 1.2: CI guardrails'
type: 'chore'
created: '2026-10-16'
status: 'done'
route: 'dispatch'
baseline_commit: '42a51b1a74911aa9c11b061c5bf3bb95b6e3fd49'
review_loop_iteration: 0
context:
  - '{project-root}/_bmad-output/implementation-artifacts/epic-1-context.md'
---

<frozen-after-approval reason="human-owned intent — do not modify unless human renegotiates">

## Intent

**Problem:** Nothing enforces AD-1, AD-10 or AD-12 automatically, so a layer leak, an `INTERNET` permission merged in by a plugin, or a stale `*.g.dart` file can land on `main` unnoticed.

**Approach:** Add a GitHub Actions workflow `build.yml`, run on every push and pull request, that pins Flutter 3.47.7, verifies that generated code is fresh, analyzes, tests and assembles every flavor's release build. Add `test/architecture_test.dart`, which scans every import under `lib/`. Add a Gradle check, hooked into each release variant's merged manifest, that fails on `INTERNET`, and on `READ_SMS` in a flavor that has not opted into `src/sms/`.

## Boundaries & Constraints

**Always:** `FLUTTER_VERSION: '3.47.7'` is set once in the workflow `env`. `flutter pub get --enforce-lockfile`. `PUB_CACHE` is fixed at `${{ github.workspace }}/.pub-cache`, as in GymMane. Java 17 (temurin). The manifest check runs inside every release build, local builds included, not only in CI. The architecture test resolves relative and `package:budgetmane/` imports and checks `export` and conditional URIs too.

**Never:** add signing, a release or tag job, `--split-per-abi` publishing or artifact upload (Story 1.15). Add any `pubspec.yaml` dependency (that includes `analyzer` and `path`). Wire `src/sms/` into a source set or add `READ_SMS` (Epic 3). Touch `BudgetBmad/`, `.claude/`, `graphify-out/` or `budgetmane.code-workspace`.

## I/O & Edge-Case Matrix

| Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----------|--------------|---------------------------|----------------|
| Bootstrap code | current `lib/` | architecture test passes | N/A |
| Domain leak | `lib/domain/x/model/a.dart` imports `package:flutter/…`, `dart:ui`, `package:drift/…`, `package:drift_flutter/…`, `package:riverpod/…`, `package:flutter_riverpod/…` or `dart:io` | violation reported | test fails, naming the file and the URI |
| Domain reaching into shells | domain file imports `lib/data/`, `state/`, `ui/` or `l10n/` (relative or package URI) | violation | test fails |
| Model reaching into rules | `domain/**/model/` imports `domain/**/rules/` | violation | test fails |
| UI leak | `lib/ui/…` imports `domain/**/rules/`, any `domain/` path not under `/model/`, `data/`, or drift | violation | test fails |
| UI allowed | `lib/ui/…` imports `domain/money/model/money.dart`, `state/…`, Flutter or `l10n/` | no violation | N/A |
| Lower layers | `data/` imports `state/` or `ui/`; `state/` imports `ui/` | violation | test fails |
| Release has INTERNET | the merged release manifest of any flavor contains `android.permission.INTERNET` | build fails | Gradle error names the variant and the permission |
| READ_SMS without opt-in | `READ_SMS` in the manifest of a flavor not listed in `smsFlavors` | build fails | Gradle error names the variant |
| Stale generated code | committed `*.g.dart` or `lib/l10n/app_localizations*.dart` differs from the regenerated output, or a generated file is uncommitted | CI job fails | prints the `git status` and `git diff` |

</frozen-after-approval>

## Code Map

- `android/app/build.gradle.kts` -- AGP 9.1.0 (Kotlin built in; no kotlin-android plugin on `:app`), with one `fdroid` flavor. Add the manifest check here through the `androidComponents` variant API.
- `android/settings.gradle.kts` -- reads `flutter.sdk` from `local.properties`. `gradlew` is gitignored, so CI needs `flutter build apk --config-only` before it calls `./gradlew`.
- `../GymMane/.github/workflows/build-apk.yml` -- the model for the checkout / setup-java / `subosito/flutter-action@v2` steps. Copy only its `build` job shape, never its release job.
- `analysis_options.yaml` -- excludes `build/**` and `android/**`. Add `.pub-cache/**`, or `flutter analyze` would scan the in-workspace pub cache.
- `.gitignore` -- already ignores `.pub-cache/`, `.dart_tool/` and `/build/`; `android/.gitignore` ignores `local.properties` and `gradlew*`.
- `lib/` -- only `main.dart`, `l10n/` and `.gitkeep` seeds; no `*.g.dart` exists yet (drift arrives in 1.4).
- `.github/workflows/.gitkeep` -- the seed. Leave it alone, since deletions are blocked.
- `deferred-work.md` -- this story resolves its second entry (the release-manifest `INTERNET` check). Leave the file as it is.

## Tasks & Acceptance

**Execution:**
- [x] `test/architecture_test.dart` -- a pure helper `List<String> importViolations(String libPath, String source)` that extracts every URI from `import`/`export` directives, including conditional ones, resolves it against `package:budgetmane/<libPath>` with `Uri.resolve`, and applies the matrix rules. Unit-test each matrix row with inline source strings, then scan every `lib/**/*.dart` with `dart:io` and expect no violations.
- [x] `android/app/build.gradle.kts` -- declare `val smsFlavors = setOf<String>()` next to `productFlavors`, with a comment that Epic 3 adds a flavor here when it wires `src/sms/`. Register a per-release-variant task that transforms `SingleArtifact.MERGED_MANIFEST`: it reads the manifest, fails on `android.permission.INTERNET`, fails on `android.permission.READ_SMS` unless the variant's flavor is in `smsFlavors`, and otherwise copies the manifest through unchanged.
- [x] `.github/workflows/build.yml` -- `on: push` and `pull_request`. Job `verify`: pub get with the lockfile enforced; `dart run build_runner build --delete-conflicting-outputs`; `flutter gen-l10n`; fail when `git status --porcelain` is non-empty (also run `git diff --exit-code`); `flutter analyze`; `flutter test`. Job `release-build`: pub get, `flutter build apk --config-only`, then `cd android && ./gradlew :app:assembleRelease`, which builds every flavor's release variant and so runs the manifest check.
- [x] `analysis_options.yaml` -- exclude `.pub-cache/**`.

**Acceptance Criteria:**
- Given the workflow, when it runs, then it uses `FLUTTER_VERSION: 3.47.7`, `--enforce-lockfile` and a fixed `PUB_CACHE`, and any analyze, test, regeneration-diff or release-build failure fails the run.
- Given `smsFlavors` is empty, when `READ_SMS` or `INTERNET` is temporarily added to `src/main/AndroidManifest.xml`, then `flutter build apk --release` fails. Once the line is reverted it succeeds.
- Given the bootstrap code, when `flutter analyze` and `flutter test` run, then both pass with zero issues.

## Implementation Notes

- **Implemented inline.** No subagent was dispatched, because the human had not confirmed subagent use for this run.
- **Task name:** AGP 9.1.0 already registers `check<Variant>Manifest`, so the transform task is named `verify<Variant>Permissions` (for example `verifyFdroidReleasePermissions`).
- **Manifest check exercised by hand:** with `INTERNET`, then `READ_SMS`, temporarily added to `src/main/AndroidManifest.xml`, `flutter build apk --release --flavor fdroid` failed and named the variant, the permission and the merged manifest path. After the line was reverted the build succeeded. `flutter build apk --config-only` followed by `android/gradlew :app:assembleRelease` ran `verifyFdroidReleasePermissions` and succeeded.
- **Local Gradle:** `java` is not on the local PATH, so a direct `gradlew` call needs `JAVA_HOME` set to Android Studio's JBR. CI uses `setup-java` (temurin 17).
- **Deferred work:** this story resolves the second `deferred-work.md` entry (the release-manifest `INTERNET` check). The file itself was left untouched.
- **Matrix coverage:** the architecture rows are unit-tested in `test/architecture_test.dart`. The two permission rows were exercised by the manual Gradle runs above. The stale-generated-code row runs as a CI step; locally, regeneration produced no diff.

## Review Triage Log

| # | Layer | Finding | Verdict | Route | Evidence |
|---|---|---|---|---|---|
| 1 | verification-gap, blind | No automated proof that the manifest check fails | medium | patch | Only the clean manifest was built in CI. Added a CI step that injects INTERNET, then READ_SMS, and requires `assembleRelease` to fail with the check's message; it ran locally with Git Bash. |
| 2 | verification-gap | The scan's path derivation never ran on a violating file | medium | patch | Today's `lib/` has no layer files, so the scan passed vacuously. Extracted `scanLib(Directory)`; it is now tested against a temp tree. |
| 3 | blind | The `lib/` scan could pass with zero files | low | patch | Direct fix: the scan now expects `main.dart` among the scanned keys. |
| 4 | blind, edge, verification-gap | `riverpod_annotation` slips past `_isRiverpod` | low | patch | Fixed via #5: `domain/` now has a package allowlist (`meta`, `collection`, `crypto`) from the spine's import table, so any Riverpod package is rejected. |
| 5 | blind, edge | Domain may import unknown `lib/` folders, `main.dart` or non-Flutter-prefixed packages | medium | patch | `domain/` now imports only `domain/` and the allowlisted packages. Tests cover `main.dart`, `utils/`, `path_provider` and `phosphoricons_flutter`. |
| 6 | blind, edge | `ui/` may import `dart:io`, data-shell packages, `main.dart` or unknown folders | medium | patch | `ui/` now denies `dart:io`, drift/sqlite3 and the data-shell packages from the import table, and imports only `domain`/`state`/`l10n`/`ui` inside `lib/`. |
| 7 | blind, edge | `model`/`rules` were matched at any path segment | low | patch | Direct correction: they are now matched only at position `domain/<area>/<kind>/`. |
| 8 | blind, edge | Comment regex can misfire on `//` in strings, nested comments or `import` lines in strings | low | reject | Directives precede every declaration, so strings after them cannot hide one. A false positive fails loudly. A tokenizer would add complexity for a case nobody is likely to hit. |
| 9 | edge | A relative URI can climb above `lib/` | false | reject | Such an import does not resolve and fails `flutter analyze`, so it can never reach a green CI run. |
| 10 | blind | Only READ_SMS is gated, not the rest of the SMS family | low | patch | Direct fix: RECEIVE_SMS, SEND_SMS, RECEIVE_MMS and RECEIVE_WAP_PUSH are now gated by `smsFlavors` too. |
| 11 | blind | `flavorName` is a combined name when there is more than one dimension | low | patch | Direct fix: the opt-in now matches any `variant.productFlavors` name. |
| 12 | blind | A future non-debuggable build type would skip the check | low | reject | No such build type exists or is planned; the fix needs an unverified variant API. |
| 13 | blind | XML parser has DTD/XXE processing enabled | false | reject | Its input is AGP's own merged manifest, which no untrusted source writes. |
| 14 | blind | CI does not run the AD-13 release command (`--split-per-abi`, debug info) | low | reject | The intent leaves the release recipe to Story 1.15 (and the flags to 1.7). This story's AC is to assemble every flavor's release variant. |
| 15 | blind | `flutter-action` cache may override the fixed `PUB_CACHE` | maybe-false | patch | Unverified whether the action re-exports `PUB_CACHE`. A one-line `pub-cache-path: ${{ env.PUB_CACHE }}` makes the two agree either way. |
| 16 | blind | No concurrency group or job timeouts | low | patch | Direct addition: `concurrency` with cancel-in-progress, and `timeout-minutes: 30` per job. |
| 17 | blind | The stale-code gate ignores drift schema snapshots and migration tests | low | reject | There is no drift database or snapshot yet. Story 1.4 introduces `make-migrations` and its tests, which `flutter test` and the diff check will then cover. |
| 18 | verification-gap | The stale-code gate has no negative proof | low | reject | No `*.g.dart` files exist yet. `git diff --exit-code` plus `git status --porcelain` fail on any change by construction, and a fixture would add complexity for no current file. |
| 19 | blind | `deferred-work.md` entry left open | low | reject | The workflow forbids modifying existing entries; the resolution is recorded in Implementation Notes. |
| 20 | blind | Domain denylist misses `sqlite3` | low | patch | Covered by the #5 allowlist; `ui/` denies `sqlite3` via #6. |

## Design Notes

A transform rather than a separate task means a release build cannot skip the check, and `assembleRelease` covers every declared flavor without the workflow listing them. A flavor opts in only by appearing in `smsFlavors`, so the list fails safe: wiring `src/sms/` without listing the flavor breaks the build, and listing a flavor without wiring it changes nothing. Per-layer package allowlists from the import table are not enforced; the test denies the packages and layers named in AD-1.

## Verification

**Commands:**
- `flutter analyze` -- expected: "No issues found!"
- `flutter test` -- expected: all pass, including the architecture tests
- `flutter build apk --release --flavor fdroid` -- expected: succeeds; with `INTERNET` temporarily added to the main manifest it fails with the check's message
- `flutter build apk --config-only` and then `android/gradlew :app:assembleRelease` -- expected: succeeds
- `dart run build_runner build --delete-conflicting-outputs`, then `flutter gen-l10n` and `git status --porcelain` -- expected: no changes
