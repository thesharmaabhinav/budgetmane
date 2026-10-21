---
title: 'Story 3.1: Sender normalization'
type: 'feature'
created: '2026-10-21'
status: 'done'
baseline_commit: '425cd128dfca0715d0cfae26bce41098ab2b615a'
baseline_revision: '425cd128dfca0715d0cfae26bce41098ab2b615a'
review_loop_iteration: 0
followup_review_recommended: false
context:
  - '{project-root}/_bmad-output/implementation-artifacts/epic-3-context.md'
warnings: []
deferred:
  - summary: >-
      Dart and Kotlin normalizeSender disagree on some non-ASCII input, and the shared vector has no case for it.
    evidence: |-
      Verified in Dart: trim() strips U+FEFF, U+0085 and U+00A0 but keeps U+001C-U+001F, and toUpperCase() keeps U+00DF (ß).
      Kotlin trim() (Char.isWhitespace) keeps U+FEFF and U+0085 but strips U+001C-U+001F and U+00A0, and uppercase(Locale.ROOT) turns ß into SS.
      So "﻿HDFCBK" gives HDFCBK in Dart but null in Kotlin. SMS originating addresses are GSM ASCII in practice, so this is unlikely today.
      Fixing it means changing both sides to one explicit ASCII-only trim and rejection rule, plus vector cases.
      Per AD-9, a change to normalizeSender ships with a sender_rules re-normalisation migration, so do it before Story 3.4 ships rules.
    location: >-
      lib/domain/parsing/rules/sender.dart; android/app/src/notify/kotlin/com/budgetmane/app/notify/SenderKeys.kt
    severity: low
---

<intent-contract>

## Intent

**Problem:** Dart has no `normalizeSender`, so nothing on the Dart side can turn a raw SMS header into the `senderKey` that sender rules, hashes and the Kotlin mirror use. Story 3.8 built the Kotlin port and the shared vector `test/fixtures/sender_normalisation.yaml`, but no Dart test runs that vector, so nothing proves the two agree.

**Approach:** Add the pure Dart original in `lib/domain/parsing/rules/sender.dart` (`normalizeSender`, `isPromotional`) exactly as AD-9 defines it, and a Dart test that reads the shared vector and checks every case. Build Story 3.1 as written in `epic-3-import-from-bank-sms.md`; its ACs are the contract and the spine wins on conflict.

## Boundaries & Constraints

**Always:**
- `normalizeSender(String raw)` returns `String?`: trim, uppercase, strip `^[A-Z]{2}-` then `-[PSTG]$` (each at most once, prefix first, as the Kotlin port does), and return the result only when it matches `^[A-Z0-9-]{3,25}$`; otherwise null (invalid). Null is how "invalid" is reported, matching the Kotlin port and AD-9's "a paste with a null `senderKey`".
- `isPromotional(String raw)` is true exactly when `raw.trim().toUpperCase()` ends in `-P`. It is independent of validity (`VM-123456-P` is promotional).
- `sender.dart` imports nothing but the Dart SDK (AD-1); it never throws.
- The test reads the repo file `test/fixtures/sender_normalisation.yaml` (path relative to the package root, as `flutter test` runs) with `package:yaml`, added under `dev_dependencies` only.

**Never:** change the vector's existing cases or format (the Kotlin test reads it); change Kotlin behaviour; add `-P` filtering, mirror matching, parsing or sender-rule logic (Stories 3.3, 3.4, 3.9); add `yaml` as a runtime dependency.

## I/O & Edge-Case Matrix

| Scenario | Input | `normalizeSender` | `isPromotional` |
|---|---|---|---|
| Bare header | `HDFCBK` | `HDFCBK` | false |
| Prefix + suffix | `VM-HDFCBK-T`, `JM-SBIINB-S` | `HDFCBK`, `SBIINB` | false |
| Promotional, padded lowercase | `vm-hdfcbk-p ` | `HDFCBK` | true |
| Promotional numeric | `VM-123456-P` | `123456` | true |
| Phone number | `+919876543210` | null | false |
| Unknown suffix kept | `VM-HDFCBK-X` | `HDFCBK-X` | false |
| Too short / too long / space / underscore / empty | `AB`, 26 letters, `HDFC BANK`, `HDFC_BK`, `` | null | false |

</intent-contract>

## Code Map

- `test/fixtures/sender_normalisation.yaml` -- shared vector from Story 3.8: top-level `mirror` list and `cases` of `{input, key|null, promotional, inMirror, kind: header|title}`. Header comment (l.1-3) says "Story 3.1 adds the Dart test"; reword to name the Dart test file. Cases stay untouched.
- `android/app/src/notify/kotlin/com/budgetmane/app/notify/SenderKeys.kt` -- reference behaviour (`replaceFirst` prefix, then suffix; `Locale.ROOT` uppercase; valid regex). KDoc l.4-5 and l.13-14 say "Story 3.1 adds"; reword to present tense pointing at `sender.dart` and `test/domain/parsing/sender_test.dart`. Comment-only change.
- `android/app/src/test/kotlin/com/budgetmane/app/notify/SenderVectorTest.kt` -- the Kotlin test over the same file; mirror its checks (required AD-9 inputs, `kind` in header/title, key per case) in Dart.
- `lib/domain/parsing/rules/classify_sms_capture.dart` -- style to follow: top-level function, `///` doc naming the AD, top-level `const` for named values.
- `test/domain/parsing/classify_sms_capture_test.dart` -- test style (plain `flutter_test`, package imports).
- `test/architecture_test.dart` -- domain may import only the SDK, `meta`, `collection`, `crypto`; it scans `lib/` automatically, so the new file is covered.
- `pubspec.yaml` `dev_dependencies` -- add `yaml: ^3.1.3`; `pubspec.lock` already has `yaml` 3.1.4 transitive, so `flutter pub get` only flips it to `direct dev`.

## Tasks & Acceptance

**Execution:**
- [x] `pubspec.yaml`, `pubspec.lock` -- add `yaml` to `dev_dependencies`, run `flutter pub get` -- the test needs a YAML reader and `depend_on_referenced_packages` forbids using the transitive copy.
- [x] `lib/domain/parsing/rules/sender.dart` -- `normalizeSender`, `isPromotional`, and a public `senderKeyPattern` `RegExp` for `^[A-Z0-9-]{3,25}$`, with `///` docs citing AD-9 and the shared vector -- the single Dart definition.
- [x] `test/domain/parsing/sender_test.dart` -- load the vector; assert it contains the AD-9 inputs (`HDFCBK`, `VM-HDFCBK-T`, `JM-SBIINB-S`, `VM-123456-P`, `vm-hdfcbk-p `, `+919876543210`) and the near misses `HDFCBKX`, `AXHDFCBK1`; every case has `kind` header or title; for every case `normalizeSender(input) == key`, `isPromotional(input) == promotional`, and `(key != null && mirror.contains(key)) == inMirror`. Add direct unit tests for the matrix rows plus: `-P` alone counts as promotional, a 25-character key is valid, and `normalizeSender` never throws on odd input (emoji, tabs, `--`).
- [x] `test/fixtures/sender_normalisation.yaml`, `SenderKeys.kt` -- comment-only rewording from future to present tense.

**Acceptance Criteria:**
- Given `normalizeSender('VM-HDFCBK-T')`, when it runs, then it returns `HDFCBK`.
- Given `+919876543210`, when normalized, then the result is null (invalid).
- Given `isPromotional('vm-hdfcbk-p ')`, when it runs, then it returns true.
- Given the shared vector, when `flutter test test/domain/parsing/sender_test.dart` runs, then every case passes, and the file is unchanged apart from its header comment so the Kotlin JVM test still reads it and passes.
- Given `lib/domain/parsing/rules/sender.dart`, when `test/architecture_test.dart` runs, then it reports no violation.

## Spec Change Log

## Review Triage Log

### 2026-10-21 — Review pass
- verdicts: 22 findings — high 0, medium 0, low 15, false 7, maybe-false 0
- findings:
  - `low` `defer` (blind) Dart and Kotlin trim differ on U+0085 and U+FEFF, and the vector doesn't catch it. Verified with a Dart run. Grouped with edge #1–#4 and the verification-gap finding, and deferred to frontmatter `deferred`: changing it needs both sides changed, which this spec forbids for Kotlin, and an AD-9 re-normalisation migration.
  - `low` `reject` (blind) The odd-input cases live only in the Dart unit test, and non-ASCII case mapping is untested. The parity part of this is the deferred group above. The rest (emoji, `--`, NUL) only asserts no throw, which is Dart's contract, and both sides already reject non-`[A-Z0-9-]` output.
  - `low` `patch` (blind) The mirror-membership test used the fixture key, not `normalizeSender`. Fixed: it now computes the key from the input.
  - `low` `reject` (blind) Dart has no `anEmptyMirrorKeepsNothing` equivalent. No Dart mirror-matching code exists until Story 3.9, so there is nothing to test.
  - `low` `patch` (blind) A missing `key` field passes silently. Fixed: the structure test asserts every case has all five fields.
  - `low` `patch` (blind) Nothing tested "each at most once, prefix first". Fixed: added the vector cases `VM-AD-HDFCBK`, `HDFCBK-T-S` and `AB-CD`, which the Dart and Kotlin tests now both run.
  - `low` `reject` (blind) The vector loads at declaration time, relative to the working directory. `flutter test` always runs from the package root, and a missing file still fails loudly with the path in the exception. Moving it into `setUpAll` adds structure for no user-visible gain.
  - `false` `reject` (blind) Hyphen-only keys such as `---` are valid. That is AD-9's pattern `^[A-Z0-9-]{3,25}$` as written, and such a key can only match a mirror or sender rule that contains it, so no message is wrongly kept.
  - `low` `patch` (blind) The `isPromotional` doc doesn't warn against passing a `senderKey`. Fixed: added one doc sentence.
  - `false` `reject` (blind) The spec is missing from the diff. It is the claims file and was left out on purpose; it is committed with the change.
  - `low` `defer` (edge #1) A U+FEFF or U+0085 at an edge is trimmed by Dart but not by Kotlin. Part of the deferred divergence group.
  - `low` `defer` (edge #2) U+001C–U+001F are trimmed by Kotlin but not by Dart. Verified with a Dart run. Part of the deferred group.
  - `low` `defer` (edge #3) `ß` uppercases to `SS` in Kotlin but stays as is in Dart. Verified with a Dart run. Part of the deferred group.
  - `low` `defer` (edge #4) The vector has no Unicode whitespace or case-expansion inputs. Part of the deferred group, and the deferred item lists the cases to add.
  - `false` `reject` (edge #5) A title wrapped in bidi marks is dropped. Neither side strips U+2068, U+2069 or U+200E, so they agree, and the spine's Deferred table already accepts that rewritten titles are dropped and pasted instead. The Story 3.8 spike recorded titles as the raw header.
  - `low` `patch` (edge #6) The docs claim the vector proves Dart and Kotlin agree. Fixed: the wording in `sender.dart`, `SenderKeys.kt` and the vector header now limits the claim to the vector's cases and says non-ASCII parity is unproven.
  - `low` `defer` (verification-gap) The vector checks agreement only on ASCII whitespace. Pre-verified, with filed disposition `defer`. Part of the deferred group.
  - `low` `patch` (verification-gap other) The mirror-membership test calls no production code. Same fix as the blind finding above.
  - `false` `reject` (intent R2) Ignoring and dropping messages is not implemented. The spine puts the drop in the drain (AD-9 "Dropped", Story 3.9) and the paste exception in Story 3.5, and the AC itself says "per Story 3.5". This story's surface is the pure function, which the epic's "Shared files" names.
  - `false` `reject` (intent R3) The Kotlin half of the agreement isn't shown. `./gradlew :app:testFdroidDebugUnitTest` was run in step-03 verification and passed on the unchanged vector.
  - `false` `reject` (intent) Choosing null for "reported invalid" is not named by the ACs. It matches the Kotlin port and AD-9's "a paste with a null `senderKey`".
  - `false` `reject` (intent R4) The vector format is owned by Story 3.8's file. The epic context says Story 3.8 creates it and Story 3.1 adds the Dart test, and the file already has the input, key-or-null and promotional fields the AC requires.

## Verification

**Commands:**
- `flutter --version` -- expected: 3.47.7
- `flutter analyze` -- expected: No issues found
- `flutter test` -- expected: all tests pass
- `cd android && ./gradlew :app:testFdroidDebugUnitTest` -- expected: pass (vector header and KDoc edits only)
- `flutter build apk --release --flavor fdroid` -- expected: succeeds (the story touches `android/`)

## Auto Run Result

Status: done

**Summary:** Added the pure Dart `normalizeSender` and `isPromotional` (AD-9) and a Dart test that runs the shared vector `test/fixtures/sender_normalisation.yaml`, which the Kotlin JVM test also reads.

**Files changed:**
- `lib/domain/parsing/rules/sender.dart` -- new: `normalizeSender` (`String?`, null means invalid), `isPromotional`, `senderKeyPattern`.
- `test/domain/parsing/sender_test.dart` -- new: vector structure, key, promotional and mirror checks per case, plus direct unit tests for the matrix and odd input.
- `test/fixtures/sender_normalisation.yaml` -- header reworded; added three "at most once, prefix first" cases. No existing case changed.
- `android/app/src/notify/kotlin/com/budgetmane/app/notify/SenderKeys.kt` -- KDoc only.
- `pubspec.yaml`, `pubspec.lock` -- `yaml` ^3.1.3 as a dev dependency (3.1.4 flips from transitive to direct dev).

**Review findings:** 22 findings, 1 pass.
- Patched: 6 low, as one fix each, with the mirror test counted once. The mirror test now calls `normalizeSender`; every case must have all five fields; three new strip-order vector cases; the parity claim is narrowed in three docs; the `isPromotional` raw-header doc.
- Deferred: 1 low group (Dart and Kotlin non-ASCII trim and uppercase divergence; see frontmatter `deferred`).
- Rejected, as logged in the Review Triage Log:
  - odd-input parity beyond the deferred group;
  - a Dart empty-mirror test, which has no production code to test;
  - loading the vector at declaration time;
  - hyphen-only keys (AD-9 as written);
  - the spec missing from the diff (it is the claims file);
  - bidi marks (both sides agree);
  - four intent-alignment readings: the drop belongs to Story 3.9 and the paste to Story 3.5, the Kotlin test was run, null means invalid, and Story 3.8 owns the vector.

**Follow-up review recommended:** false. No high or medium entry was patched (patched by verdict: high 0, medium 0, low 6).

**Verification:**
- `flutter --version` reported 3.47.7.
- `flutter analyze` found no issues.
- `flutter test` passed all 1011 tests.
- `./gradlew :app:testFdroidDebugUnitTest --rerun` passed.
- `flutter build apk --release --flavor fdroid` built.
- On this machine, the Gradle runs needed `-Pkotlin.compiler.execution.strategy=in-process -Pkotlin.incremental=false` and Flutter's Dart first on PATH. The build rewrote `lib/l10n/` with line endings only, and that was restored.

**Residual risks:** Non-ASCII sender input can normalise differently in Dart and Kotlin (deferred). Real SMS originating addresses are ASCII.
