---
type: review
lens: drift / brownfield ratification
target: ARCHITECTURE-SPINE.md (updated 2026-10-21) + .memlog.md (updated 2026-10-16T17:17)
inputs: sprint-change-proposal-2026-10-21.md, SPEC.md, game-catalog.md, epics.md, epics/*.md, DESIGN.md, EXPERIENCE.md, AGENTS.md, repo code at cd4bed5 + working tree
date: 2026-10-21
verdict: pass-with-fixes
counts: {critical: 0, high: 3, medium: 7, low: 9}
---

# Drift / Brownfield Ratification Review

## Verdict

**Pass with fixes.** Every architecture edit in section 4.2 of the 2026-10-21 change proposal landed in the spine word for word. SPEC, EXPERIENCE/DESIGN and the Epic 3/5/6 files agree with the new AD-9 in substance. Three problems remain:

1. **The memlog was not updated.** It has no 2026-10-21 entries, and about a dozen of its entries still describe the READ_SMS design as the current decision.
2. **CI does not run.** The CI guardrails that AD-10, AD-12 and AD-13 rely on were switched to manual dispatch on 2026-10-20.
3. **The rewritten AD-9 conflicts with AD-2.** AD-9 adds two persisted stores on the Kotlin side, which breaks AD-2's "single exception" rule, and it never says where the listener's sender mirror lives.

On the code side, the code built for Epics 1–2 matches the spine's schema, repository ownership, AD-3 command, flavor, versionCode and manifest rules. The spine has not caught up with several facts already in the code: UI package imports, `phosphoricons_flutter`, the vendored SQLite build hook, `allowBackup=false` and the registry extension pattern. The SMS settings and gradle guard in the code are behind the spine, as expected: Story 3.8 owns those changes.

## Part 1: Change-proposal coverage (section 4.2 → spine)

| 4.2 item | Landed? | Spine evidence |
| --- | --- | --- |
| Frontmatter `updated: '2026-10-21'` | yes | spine:10 |
| Platform row `src/notify/kotlin/` | yes | spine:32 |
| Layer diagram `SmsChannel + BankSmsListener` | yes | spine:42 |
| AD-9 title, Binds, Prevents | yes | spine:135-138 |
| Listener and its 6 sub-bullets | yes | spine:142-148 |
| Kotlin channel (fetchPending/ack/setSenderKeys/status/openAccessSettings/openAppDetails, sms_events) | yes | spine:149 |
| Scanning replaced by Draining (7 sub-bullets) | yes | spine:153-160 |
| Importing: captured wording, two-case content match, case 3 removed | yes | spine:162-169 |
| Flavors + `classifySmsCapture` + 3 states + restricted guidance | yes | spine:172-177 |
| AD-10 CI (SMS family + listener service) | yes | spine:186 |
| AD-11 step 1 "drains", step 6 rewrite, step 7/9 "drain lock" | yes | spine:197, 202, 203, 205 |
| AD-13 Jobs Kotlin JVM test scope | yes | spine:224 |
| Settings convention + "Keys no longer in AppSettings are ignored" | yes | spine:237 |
| Stack Kotlin row | yes | spine:263 |
| Seed flowchart, tree (`src/notify/`, fdroid includes notify), Environments | yes | spine:278-279, 301-302, 316 |
| Deferred: Android 17 row removed; RCS reworded; 3 rows added; Play row reworded | yes | spine:329-336 |

The spine contains no leftover `READ_SMS` (only as forbidden, AD-9/AD-10), `lastScanAt` (only as "There is no `lastScanAt`", spine:158), `rescanAfterRestore`, `smsPermissionAsked`, `permanentlyDenied` or `src/sms`. Verified with a grep over the whole spine.

## Findings

### Critical

None.

### High

**H1. The memlog has no 2026-10-21 entries and still records the superseded READ_SMS design as decided.**
- **Location:** `.memlog.md` (whole file); frontmatter `updated: 2026-10-16T17:17` (.memlog.md:5) against spine `updated: '2026-10-21'` (spine:10).
- **Evidence:** the last entry is .memlog.md:83 (2026-10-16). These entries contradict the current spine and are not marked as superseded:
  - :16, "will apply for READ_SMS permission"
  - :27, "SMS: own Kotlin platform channel … play flavor adds after Google approval"
  - :48, "`src/sms/` isolation + smsInboxAvailableProvider"
  - :58, the lastScanAt / truncated loop
  - :62, the restricted availability states
  - :70, the channel args {senderKeys, sinceMs, afterId?}
  - :71, `permanentlyDenied`
  - :72, the Scanning rules
  - :76, the `rescanAfterRestore` field
  - :79, the channel cap of 1500/20000, `smsPermissionAsked` / `smsRationaleSeen` and the restricted floor of API 35
  - :80, "step 6 resets SMS permission facts"
  - :81, "Deferred: Android 17 OTP filtering"

  The memlog does have a precedent for recording out-of-band edits: .memlog.md:68 ("(event) 2026-10-16 sprint-change-proposal applied to spine out-of-band"). That precedent was not followed this time. The SPEC memlog (`specs/spec-budgetmane/.memlog.md`) and the UX memlog also have no 2026-10-21 entry.
- **Risk:** the memlog is the decision authority. The next `bmad-architecture` update or validate run that rebuilds from it would bring back READ_SMS, lastScanAt and the rescan. Nothing records why the 10-16 [ADOPTED] AD-9 decisions were dropped.
- **Fix (memlog, append-only):**
  - Add `(event) 2026-10-21 sprint-change-proposal-2026-10-21 applied to spine out-of-band (AD-9 rewrite; AD-10, AD-11 step 6, AD-13, Settings, Stack, Seed, Deferred)`.
  - Add one `(decision)` per substantive change, each saying what it supersedes:
    - READ_SMS dropped; capture via NotificationListenerService from the default SMS app, filtered by the senderKey mirror (supersedes :16, :27)
    - forward-only, no history import (supersedes :58, :72)
    - PendingStore with fetchPending/ack replaces lastScanAt (supersedes :70, :72, :79)
    - `src/notify/` + `notifyFlavors`, with SMS permissions forbidden in every flavor (supersedes :48)
    - availability `unavailable | available | off` + `notificationAccessAsked` (supersedes :62, :71, :79)
    - AD-11 step 6 rewrite and no post-restore rescan (supersedes :68, :76, :80)
    - Deferred rows changed (supersedes :81)
  - Add a `(version)` entry that verifies the notification-access restricted-setting behaviour at API ≥ 33 (see L7).
  - Bump `updated`. Add matching entries to the SPEC and UX memlogs.

**H2. The CI guardrails the spine relies on never run: `build.yml` runs only on manual dispatch.**
- **Location:** AD-10 CI (spine:186), AD-12 (spine:216), AD-13 Pipeline/Jobs (spine:223-224).
- **Evidence:** `.github/workflows/build.yml:4-5` has only `workflow_dispatch:`. Commit `d6315b2` ("removing git checks", 2026-10-20) deleted `push:` and `pull_request:`. As a result:
  - The `repro-build` `if:` (build.yml:146-152) can only pass on dispatch.
  - The AD-10 manifest guard, the generated-code diff check (AD-12) and `architecture_test` (AD-1) no longer gate merges.
  - AGENTS.md admits it ("no CI runs them yet"); the spine does not.
  - `release.yml` still runs analyze and test on tags (release.yml:66-93), but not the generated-code diff or the manifest mutation test.
- **Which side is stale:** neither, really. The code changed and the spine wasn't told. Nothing in the memlog records the decision.
- **Fix:** either restore `push`/`pull_request` triggers in `build.yml` (code), or amend AD-13 (spine + memlog) to say CI runs on manual dispatch and tags, with `flutter analyze`/`flutter test` as a local gate before a story is marked done (matching AGENTS.md). Until one of these happens, AD-10's "CI fails the build" is not true.

**H3. The amended AD-9 adds persisted state that AD-2 forbids, and leaves the listener's sender mirror without a home.**
- **Location:** AD-2 Rule (spine:58) against AD-9 Listener Mirror/Store (spine:146-147).
- **Evidence:**
  - AD-2 lists the only persisted facts and says "**The single exception** is the home-screen widget snapshot."
  - AD-9 adds two Kotlin-side stores:
    - `PendingStore`, a file in `noBackupFilesDir`
    - a copy of the active `senderKey` set (the "Mirror")
  - The Mirror text says it is "not game state (AD-2)" but doesn't say whether it is persisted.
  - `BankSmsListener` "runs in the background without a Flutter engine" (spine:142). After a reboot or process death, a mirror held only in memory is empty until the app next opens and calls `setSenderKeys`. Every bank SMS that arrives in that window fails the Match step and is lost for good, because it is never stored. That breaks CAP-2's "Messages captured while the app is closed are imported on the next resume" (SPEC.md:24).
- **Fix (spine AD-2 + AD-9; memlog):**
  - In AD-2, name a second exception: the capture buffer and sender mirror. They are platform-side, never read as ledger or game state, and are disposable or reconstructible.
  - In AD-9 Mirror, say the Kotlin side persists it (for example a small file in `noBackupFilesDir`, rewritten atomically on every `setSenderKeys`) and loads it in `onCreate`/`onListenerConnected`.
  - Define what an empty mirror means: either "drop all" or "store all from the default SMS app until the first push". The second choice has privacy cost; pick one deliberately.
  - Story 3.8 then needs a matching AC: a reboot with the app closed still captures.

### Medium

**M1. The `AppSettings` code still carries the four READ_SMS-era fields and lacks `notificationAccessAsked`.**
- **Location:** spine Settings convention (spine:237).
- **Evidence:**
  - `lib/domain/settings/model/app_settings.dart` has `lastScanAt`, `rescanAfterRestore`, `smsPermissionAsked` and `smsRationaleSeen` at lines 25-28, 65-74, 93-96, 115-128, 148-151 and 181-184.
  - The `readSms` doc comment still says "Read the SMS inbox." (:115).
  - `test/domain/settings/app_settings_test.dart:13,31,93,129,146-147` pins `lastScanAt`.
  - `SettingsRepository.load` already ignores unknown keys (`settings_repository.dart:23-33` together with `AppSettings.fromJson`), so the new "ignored when read" clause is already true in code.
- **Which side is stale:** the code. This is expected and owned by Story 3.8 (epic-3:368-370).
- **Fix:** no spine change. Keep the Story 3.8 AC. Optionally record in the memlog that the code lags until 3.8 so a validate pass doesn't flag it again.

**M2. The gradle manifest guard and the CI mutation test still implement the old AD-10.**
- **Location:** AD-10 CI (spine:186), AD-9 Flavors (spine:172).
- **Evidence:**
  - `android/app/build.gradle.kts:13-15`: `val smsFlavors`.
  - :56-57, :100-102: comments about `src/sms/` and READ_SMS.
  - :149-153: SMS permissions are *allowed* in opted-in flavors. AD-10 now forbids them in every release manifest.
  - Nothing checks for a `BIND_NOTIFICATION_LISTENER_SERVICE` service.
  - `build.yml:114-116`: comments still say "READ_SMS … smsFlavors".
  - `build.yml:126`: the mutation loop tests only `INTERNET READ_SMS`.
  - The `src/sms → src/notify` rename is staged but not committed (git status `R android/app/src/sms/.gitkeep -> android/app/src/notify/.gitkeep`).
- **Which side is stale:** the code. It is owned by Story 3.8 (epic-3:354-356).
- **Fix:** extend Story 3.8 (epic file) so that the `build.yml` mutation loop also injects one non-READ_SMS SMS permission and a listener `<service>` into a non-opted flavor's manifest, and expects both to fail. Otherwise the new AD-10 clauses have no "check still bites" proof. Commit the staged rename.

**M3. The AD-1 import table doesn't match what `ui/` actually imports or what `architecture_test` enforces.**
- **Location:** spine:27, 31 (Core types and UI shell rows); AD-1 Rule (spine:52); AGENTS.md "Conventions".
- **Evidence:**
  - `lib/ui/**` imports `flutter_riverpod` (18 files), `intl` (8) and `phosphoricons_flutter` (25).
  - `test/architecture_test.dart:91-96` bans only persistence and data-shell packages from `ui/` and allows any other package.
  - `architecture_test.dart:10` allows `crypto` anywhere in `domain/`, including `domain/**/model/`. The spine row allows it only in rules.
  - The spine's own Conventions (spine:241) require `intl` `NumberFormat` and `DateFormat` for display, which happens in `ui/`.
  - The `uuid` package is imported by `lib/state/**` (3) and `lib/data/**` (3), but the table lists it for neither.
- **Which side is stale:** the spine table.
- **Fix (spine table + AGENTS.md):**
  - UI row "May import": `domain/**/model/`, `state/`, `l10n/`, Flutter, `flutter_riverpod`, `intl`, bundled icon/font packages; never `domain/**/rules/`, `data/`, drift/sqlite or data-shell packages.
  - Add `uuid` to the Data and State rows.
  - Either tighten the test so `crypto` is rules-only, or widen the Core types row.

**M4. The Stack and AD-13 omit dependencies and build mechanisms that already ship.**
- **Location:** Stack (spine:251-263), AD-13 Build (spine:225), Licensing (spine:246).
- **Evidence:**
  - `pubspec.yaml` has the direct dependency `phosphoricons_flutter: ^1.1.1`, plus dev dependencies `integration_test` and `flutter_lints: ^6.0.0`. None are in the Stack.
  - `pubspec.yaml` `hooks.user_defines.sqlite3` compiles the vendored `third_party/sqlite/sqlite3.c` with `--build-id=none`. Supporting pieces:
    - `build.yml:42-51` verifies SHA3 hashes of the amalgamation.
    - `tool/ci/check_native_libs.sh` rejects downloaded `libsqlite3.so`.
    - `build.yml:186-191` and `release.yml:137-142` patch the jni `--build-id`.

    All of this is load-bearing for F-Droid reproducibility, and the spine mentions none of it beyond "`--build-id=none` treatment where needed".
  - Stack says "`sqlite3_flutter_libs` is EOL and not used". `pubspec.lock:772-773` has it as a transitive dependency, and AGENTS.md accepts the `0.6.0+eol` stub.
  - `CREDITS.md` has no Phosphor (MIT) attribution.
- **Which side is stale:** the spine.
- **Fix:**
  - Spine Stack: add `phosphoricons_flutter`, `flutter_lints`, `integration_test` and the vendored SQLite amalgamation version.
  - Reword the sqlite3_flutter_libs row: "transitive EOL stub only; never a direct dependency".
  - AD-13 Build: add "SQLite compiled from the vendored amalgamation via the sqlite3 build hook; CI verifies its hashes and that no prebuilt libsqlite3 is downloaded."
  - Credit Phosphor in `CREDITS.md`.

**M5. AD-9 never says how Dart learns `flavorHasNotify`, so a second flavor list can appear.**
- **Location:** AD-9 Flavors (spine:172-173).
- **Evidence:**
  - The spine defines `classifySmsCapture(flavorHasNotify, listenerEnabled)` but not where `flavorHasNotify` comes from.
  - `status()` returns only `{listenerEnabled, apiLevel}` (spine:149).
  - `epics.md:149` says "from `appFlavor`". That means a Dart-side list of notify flavors that must mirror gradle's `notifyFlavors`, with no check that the two agree.
  - On a flavor without `src/notify/`, `SmsChannel` doesn't exist, so a call raises `MissingPluginException`. The spine doesn't say whether that maps to `unavailable` or to "channel error".
- **Fix (spine AD-9):** pick one source. Either:
  - (a) Channel presence: `status()` missing means `unavailable`. Then `classifySmsCapture` takes that boolean.
  - (b) A Dart constant set keyed by `appFlavor`, plus a test that parses `build.gradle.kts` `notifyFlavors` and asserts equality.

  Update `epics.md:149` to match.

**M6. `epics.md` still has scan-era and pre-update2 text that disagrees with the amended spine.**
- **Location and evidence:**
  - `epics.md:205` UX-DR19: "pull to refresh scans".
  - `epics.md:206` UX-DR20: snackbar "Ignored. It won't come back on the next scan." EXPERIENCE.md:60 and epic-3:259 say "Ignored. It won't come back."
  - `epics.md:293` coverage: "scanning, SMS unavailable/restricted", "scan announcement".
  - `epics.md:148` paste hash: `"\n" + body`. Spine:163 uses `normalizeBody(body)`.
  - `epics.md:153` export name: `<yyyyMMdd-HHmm>`. Spine:193 and epic-6:72 use `HHmmss`.
  - `epics.md:154` import order: omits `restoringProvider`, the lock, and the copy and marker steps.

  The proposal's success criterion "No story or rule mentions … 'Read new SMS'" is met. The scan wording and the update2 summaries (memlog :82 question) are not.
- **Which side is stale:** `epics.md`.
- **Fix:** update the UX-DR19/20 and coverage rows and the AD-9/AD-11 summary lines in `epics.md` (BMAD correct-course or epics workflow). Close memlog :82's open question.

**M7. Story 6.4's restore steps still contradict AD-11 on what step 7 disposes and on the copy/marker/lock order.**
- **Location:** `epics/epic-6-backup-restore-distribution.md:143-151` against spine:197-205.
- **Evidence:**
  - Story step 7: "Invalidate all providers." Spine step 7: invalidate the DB provider and dependents only, and never dispose `BackupService`, `restoringProvider`, the drain lock or `AwardEvaluator`.
  - Story step 1 doesn't wait for or hold the drain lock.
  - Story step 2 doesn't use VACUUM INTO tmp + fsync + rename before writing the marker.
  - Story step 4 doesn't delete the `-wal`/`-shm`/`-journal` files.
  - Story step 9 doesn't specify the marker-then-copy order or releasing the lock.

  The 10-21 edit touched step 6 here but left the rest. "Invalidate all providers" would dispose the drain lock that the new Draining rules depend on.
- **Fix:** bring Story 6.4's numbered steps in line with AD-11 (epic file). This is the unresolved memlog :82 item, and is now more urgent because step 1 and step 7 involve the drain lock.

### Low

**L1. `game-catalog.md:43`, which the AGENTS.md says is the authority for award definitions, defines `first-sms` as "from the SMS inbox or a paste".**
Fix: change it to "captured SMS or a paste" (spec workflow). The semantics (`isImported`) are unchanged.

**L2. Scan wording remains in done epic files.**
- epic-1:48, :87 and :300 (`src/sms/`, READ_SMS guard, `lastScanAt`)
- epic-2:466-467 ("background scan")
- epic-4:59 ("auto-added by a scan")

The proposal deliberately keeps Epic 1 as a record. Epic 2 and Epic 4 wording could say "drain" or "import". No spine change.

**L3. The Bootstrap paragraph is stale.**
spine:318 says "the current repository is a `dart create` console template…". The repo was bootstrapped in Story 1.1. Fix: replace the paragraph with "Bootstrapped by Story 1.1 (`flutter create --platforms=android --org com.budgetmane`)", or delete it.

**L4. The Structural Seed tree and conventions miss structure that exists in the code.**
- Missing directories: `lib/ui/shell/`, `lib/ui/animation/`, `lib/state/registries/` (`ordered_registry.dart`, `onboarding_step_registry.dart`), `lib/data/errors/`, `lib/domain/errors/model/`, and `.github/workflows/release.yml` (spine:303 lists only `build.yml`).
- The ordered-registry extension-point pattern (`ui/shell/registrations.dart` slot numbers, onboarding step registry) is a cross-story binding convention that the spine doesn't name.

Fix: add these to the tree, and add one Conventions row: "Extension points: features register into ordered registries; slot ids in `ui/shell/registrations.dart`."

**L5. `main.dart` imports `data/` directly, and the spine doesn't sanction it.**
`lib/main.dart:6-7` imports `data/db/app_database.dart` and `data/errors/data_error.dart`. `architecture_test` applies no rules to `main.dart`. Fix: add a layer row "Composition root `lib/main.dart`: may import any layer."

**L6. `allowBackup="false"` is enforced but not ratified.**
`android/app/src/main/AndroidManifest.xml:4` sets it, and `build.gradle.kts:140-145` fails release builds without it. The spine doesn't mention it. This matters for AD-11, which says backup is a manual file only. Fix: add it to AD-10's CI clause or to the Data at rest convention.

**L7. The new API ≥ 33 restricted-settings claim was never verified.**
- spine:177 ties the notification-access restricted-setting guidance to API ≥ 33 ("for some sideloaded installs").
- The previous gate's verification (memlog :78) covered READ_SMS (API 35), not notification access.
- The proposal's wording "non-session installer" isn't in the spine.

Fix: add a `(version)` memlog entry that verifies it (Android 13 restricted settings cover notification listener and accessibility for apps installed outside session-based installers; F-Droid client behaviour), and keep "≥ 33" or adjust it.

**L8. Ownership of `openAppDetails()` is unspecified.**
spine:177 says only `SmsImportNotifier` exposes `openSmsCaptureSettings()`. The UI also needs `openAppDetails()` for the restricted guidance, and no owner is named, so a UI could call the channel client in `data/` directly. Fix: "`SmsImportNotifier` also exposes `openAppDetails()`."

**L9. Sprint status says Epic 2 is in progress, not done.**
The review brief assumes "Epics 1-2 done". `sprint-status.yaml:56` says `epic-2: in-progress` because `2-12-…-conditional: backlog` is kept, with the comment "NOT TRACKED: superseded by 3-11". An untracked `bmad-build-auto-result-2-12…md` reports the loop as blocked on it. No spine impact. Fix (sprint planning): mark 2-12 `superseded` or drop it, so Epic 2 can close and the build loop stops picking it.

## Part 2: Code agrees with the spine (ratified, no action)

- **Schema:** the 8 tables, columns and constraints match AD-6/AD-8/AD-9:
  - `sender_rules` PK `senderKey`, `origin` CHECK, `disabledAt`
  - `award_unlocks` PK `awardId`, `seenAt?`
  - `transactions.sourceHash` UNIQUE nullable, `sender`/`senderKey`/`rawBody`
  - `settings(key PK, valueJson)`
  - `schemaVersion` 1 with make-migrations snapshot and tests (`lib/data/db/**`, `test/drift/default/**`)
- **Repositories:** Transaction, Category, Budget (3 tables) and Settings exist. Repositories don't import each other. No writes outside `lib/data/repositories`. Sender and Award repositories are not built yet (Epics 3/4), which is consistent.
- **AD-3 command:** `OnboardingCommand` (`lib/state/commands/onboarding_command.dart`) runs one `db.transaction` over the registered step writes plus settings.
- **AD-13 build:**
  - flavor `fdroid` only, `default-flavor: fdroid`
  - `versionCode × 10 + abi` (`build.gradle.kts:36,183-193`, `gradle.properties` `force-version-code-ignoring-abi`)
  - one `applicationId` `com.budgetmane.app`
  - minSdk 24 / targetSdk 36
  - signing from Secrets (`release.yml:106-173`)
  - build command matches spine:225 (`release.yml:169`, `build.yml:198`)
- **Manifests:** `INTERNET` appears only in `src/debug` and `src/profile` (AD-10).
- **Stack pins in `pubspec.yaml`:** they match the spine exactly for drift, drift_flutter, flutter_riverpod, intl, archive, path_provider, file_picker, share_plus, uuid, crypto, build_runner, drift_dev and `sdk: ^3.13.0`. `FLUTTER_VERSION: '3.47.7'` matches in both workflows.
- **Clock:** `DateTime.now()` appears only in `lib/state/clock_provider.dart` (the Clock implementation), never in `domain/`.

## Part 3: Sources agree with the amended spine

- **SPEC:** CAP-2, CAP-11, Constraints bullet 2, the iOS assumption, the new capture assumption and the Success signal all landed (SPEC.md:22-24, 49-50, 56, 86, 88, 79).
- **EXPERIENCE/DESIGN:** no READ_SMS, scan or "Read new SMS" left, except the deliberate mockup note at EXPERIENCE.md:48. The restricted-settings rule matches AD-9 (EXPERIENCE.md:108).
- **Epic 3:** Stories 3.8-3.10 match AD-9's channel, limits, ack rule, dedupe key, `classifySmsCapture` and `notificationAccessAsked` (epic-3:312-470).
- **Epics 5 and 6:** 5.1 shows the capture-off-only action (epic-5:58), and 6.4 step 6 matches AD-11 step 6 (epic-6:148). The rest of 6.4 is out of line (M7).
- **AGENTS.md:** no SMS-specific text. Its AD-1 line inherits M3's stale UI import rule, and its "no CI runs them yet" contradicts the spine's AD-13 (H2).
- **Residual stale text** (outside the spine): epics.md (M6), game-catalog.md (L1), done epic files (L2), and `implementation-readiness.md`, which has 5 historical READ_SMS/inbox mentions (a historical record; leave as is).
