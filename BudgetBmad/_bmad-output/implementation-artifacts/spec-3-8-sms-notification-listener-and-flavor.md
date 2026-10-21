---
title: 'Story 3.8: SMS notification listener and flavor'
type: 'feature'
created: '2026-10-21'
status: 'done'
route: 'dispatch'
baseline_commit: 'aa77704c97d265ebe03caeaa85480c55118a4701'
review_loop_iteration: 0
context:
  - '{project-root}/_bmad-output/implementation-artifacts/epic-3-context.md'
  - '{project-root}/_bmad-output/planning-artifacts/architecture/architecture-BudgetMane-2026-10-15/ARCHITECTURE-SPINE.md'
  - '{project-root}/_bmad-output/planning-artifacts/epics/epic-3-import-from-bank-sms.md'
warnings: ['oversized']
---

<frozen-after-approval reason="human-owned intent — do not modify unless human renegotiates">

## Intent

**Problem:** The `fdroid` build can't capture bank SMS: `src/notify/` is empty, Gradle still has `smsFlavors` and checks only `allowBackup`, and `AppSettings` carries four dead inbox-scan fields. AD-9 and AD-10 (2026-10-21) define a notification listener, a native buffer, two channels and stricter manifest checks that don't exist yet.

**Approach:** Build Story 3.8 exactly as written in `epic-3-import-from-bank-sms.md` (the story's ACs are the acceptance contract, and the spine wins on conflict). In order: a debug-only spike mode and spike notes; the shared sender vector; pure Kotlin extraction, matching and store logic with JVM tests; the listener, recovery and channels; the Dart channel clients, `classifySmsCapture`, `smsCaptureAvailableProvider` and a minimal `SmsImportNotifier`; the `AppSettings` cleanup; Gradle, manifests and backup XML with extended checks and CI.

## Boundaries & Constraints

**Always:**
- Kotlin stores raw `{address, body, receivedAtMs}` only. No parsing, no `-P` filtering, no logging of non-SMS notifications. Spike logging exists only in debug builds and only for the default SMS package.
- Pure logic (extraction, `normalizeSender` port, matching, seen-set, `PendingStore` state, recovery guard) lives in plain Kotlin classes with an injected clock, file and random, tested on the JVM without Robolectric.
- `PendingStore`: one process-wide instance, one lock, atomic temp+rename writes, a hand-written binary/line format (no `org.json`, which is stubbed on the JVM).
- No class in `src/main/` references `src/notify/` code. A `FlavorChannels` object exists in `src/notify/` (registers `budgetmane/sms` and `budgetmane/sms_events`) and as a no-op in `src/noNotify/`, a source set wired for flavors outside `notifyFlavors`.
- Dart: `domain/parsing/` is pure (AD-1 test); channel clients live in `data/` and turn `PlatformException`/`MissingPluginException` into a typed `SmsChannelError`; providers live in `state/sms/`, resume via `AppLifecycleListener` (as in `clock_tick_provider.dart`).
- Test-only Gradle dependencies (JUnit 4, a YAML reader) are allowed; no runtime dependency except the `androidx.core` 1.18.0 `strictly` pin.

**Decisions (Shiva, 2026-10-21):**
- **Spike split:** the agent runs the emulator part (API 24, 36 and 37 AVDs, plus an API 35 image fetched with `sdkmanager`); Shiva runs the OEM SMS app and real-phone part with the debug spike mode and pastes the log back.
- **Spike gate:** build everything to the spine now; spike results only add title forms to the shared vector. The story stays in review until results arrive, and a finding that contradicts AD-9 triggers a correct-course.
- **Size:** keep the full spec (about 2,900 tokens).

**Never:** `requestRebind`; `READ_SMS` or any SMS permission; `android:process` on the service; a Dart list of flavors; drain, import or mirror-provider logic (Story 3.9); onboarding or Settings UI (Story 3.10); touching `lib/domain/game/`.

## I/O & Edge-Case Matrix

| Scenario | Input / State | Expected | Error Handling |
|---|---|---|---|
| Bank SMS, MessagingStyle | default-SMS notif, Person `VM-HDFCBK-T`, mirror {HDFCBK} | one pending `{id, address, body, receivedAtMs = message time}` | N/A |
| Self / null sender | style message with Person == `style.user` or null | skipped | N/A |
| Re-post, plain style | same `(sbn.key, address, body)`, new `when` | not stored again; first-seen time kept | N/A |
| Near-miss sender | title `HDFCBKX`, mirror {HDFCBK} | discarded | N/A |
| Other app / summary / null default pkg | any | discarded unread, not logged | N/A |
| Store file corrupt | unreadable file at load | new empty store, new random `epoch` | old acks become no-ops |
| Over cap | 2001st message | oldest dropped, `dropped += 1` | N/A |
| Stale ack | `ack(oldEpoch, ids)` | no-op | N/A |
| Recovery | enabled, disconnected ≥ 10 s, no toggle in 60 s | disable+enable in one method, enable in `finally` | exception → channel error |
| Low-RAM API 29 | status `{lowRam: true, apiLevel: 29}` | `unavailable(lowRamLegacy)` | N/A |
| Channel failure | any method throws | `SmsChannelError`; provider re-derives | never crashes |

</frozen-after-approval>

## Code Map

- `android/app/build.gradle.kts` -- `smsFlavors` (l.15) → `notifyFlavors = setOf("fdroid")`; flavor source sets; `buildFeatures.buildConfig`, `HAS_NOTIFY` field; `CheckReleaseManifestTask` (l.98) extends with backup-XML, listener-service and `<queries>` checks (it already parses the merged manifest; resolve `@xml/…` from the variant's merged res); unit-test deps and a system property pointing at `../../test/fixtures/sender_normalisation.yaml`.
- `android/app/src/main/AndroidManifest.xml` -- add `dataExtractionRules`, `fullBackupContent`; keep the existing `PROCESS_TEXT` `<queries>`.
- `android/app/src/main/kotlin/com/budgetmane/app/MainActivity.kt` -- registers `budgetmane/time_changes` in `configureFlutterEngine`; add `budgetmane/platform` and call `FlavorChannels.register(...)`; mirror the existing `cleanUpFlutterEngine` teardown.
- `android/app/src/notify/` (empty, `.gitkeep`) -- new manifest (service + `<queries>` `SENDTO smsto`) and `kotlin/com/budgetmane/app/notify/**`.
- `.github/workflows/build.yml` -- `release-build` job: mutation loop (l.~110) uses `READ_SMS`/`INTERNET` only; add a Kotlin JVM test step and new mutations.
- `lib/state/time_change_provider.dart` -- pattern for a channel provider swallowing `MissingPluginException` on host; tests override with `overrideWithValue`.
- `lib/state/clock_tick_provider.dart:48` -- `AppLifecycleListener(onResume: …)` pattern; `test/support/lifecycle.dart` `pauseAndResume`.
- `lib/state/settings/settings_provider.dart` -- `SettingsNotifier._commit`, `markSwipeHintSeen()` (l.62); add `markNotificationAccessAsked()`.
- `lib/domain/settings/model/app_settings.dart` -- remove `lastScanAt`, `rescanAfterRestore`, `smsPermissionAsked`, `smsRationaleSeen` (fields, keys, codec, `copyWith`, equality); add `notificationAccessAsked`. Tests: `test/domain/settings/app_settings_test.dart` (l.12–16, 30–34, 92–96, 129, 133 unknown keys, 146–149).
- `test/architecture_test.dart` -- domain may import only domain + `meta`/`collection`/`crypto`; data must not import state.
- `lib/main.dart` `bootstrap` (l.39) -- composition root; read `smsImportNotifierProvider` once so recovery runs at start.
- `docs/spikes/fdroid-repro.md` -- format to follow for `docs/spikes/notification-listener.md`.
- `BudgetBmad/_bmad-output/implementation-artifacts/deferred-work.md` -- Story 1.1 Auto Backup entry, closed by this story.

## Tasks & Acceptance

**Execution:**
- [x] `android/app/src/notify/kotlin/.../notify/SpikeLog.kt`, `docs/spikes/notification-listener.md` -- debug-only spike logging (style type, Person/title forms, `when`/`postTime` per post, recovery outcome) plus a notes template with the device matrix -- AC spike.
- [x] `test/fixtures/sender_normalisation.yaml` -- top-level `mirror` list; cases `{input, key|null, promotional, inMirror, kind: header|title}` with the AD-9 cases and near-miss negatives -- shared vector, Story 3.1 reuses it.
- [x] `.../notify/SenderKeys.kt`, `NotificationFields.kt`, `SeenSet.kt`, `PendingStore.kt`, `ListenerRecovery.kt` -- pure logic per the matrix -- AD-9.
- [x] `.../notify/BankSmsListener.kt`, `SmsChannel.kt`, `FlavorChannels.kt`; `src/noNotify/kotlin/.../FlavorChannels.kt`; `src/main/.../PlatformChannel.kt` -- listener, Connect pass, `connected` flag, channels, `sms_events` -- AD-9 Kotlin channel.
- [x] `android/app/src/test/kotlin/...` -- JVM tests listed in the story -- AD-13.
- [x] `android/app/build.gradle.kts`, manifests, `src/main/res/xml/data_extraction_rules.xml`, `backup_rules.xml` -- flavor wiring, pin, extended check -- AD-10.
- [x] `lib/domain/parsing/model/sms_capture_state.dart`, `capture_status.dart`; `lib/domain/parsing/rules/classify_sms_capture.dart` + tests -- states and reasons.
- [x] `lib/data/sms/sms_channel_client.dart`, `lib/data/platform/platform_channel_client.dart`, `lib/data/errors/sms_channel_error.dart` + tests with mock method handlers.
- [x] `lib/state/sms/sms_capture_available_provider.dart`, `sms_import_notifier.dart`, `settings_provider.dart`, `lib/main.dart` + tests -- re-derive on resume and after errors; recovery on start/resume; settings navigation.
- [x] `lib/domain/settings/model/app_settings.dart` + tests -- field cleanup.
- [x] Debug trigger: a `kDebugMode`-only You section (l10n key `smsDebugOpenCaptureSettings`) calling `openSmsCaptureSettings()`; Story 3.10 removes it.
- [x] `.github/workflows/build.yml` -- Kotlin JVM test step; mutations for missing backup XML excludes, missing `<queries>`, listener in a non-notify flavor.

**Acceptance Criteria:** Story 3.8's ACs in `epic-3-import-from-bank-sms.md`, verbatim, plus: given a fresh clone, when `./gradlew :app:testFdroidDebugUnitTest` runs, then it reads the repo-root shared vector and passes.

## Implementation Notes

- Built to the spine after the `SENDTO smsto` correct-course (Spec Change Log). Emulator spike on API 24, 35, 36 and 37: capture works; a back-to-back toggle keeps access; a gap revokes or unbinds on 35+. Not proven: that the toggle rebinds a listener the system dropped while access stayed granted.
- **Spike gate:** the story stays in `review` in sprint status until Shiva's real-phone and OEM SMS app run (`docs/spikes/notification-listener.md`) is recorded.
- Final local gate (2026-10-21): `flutter analyze` 0 issues; `flutter test` 988 pass; Kotlin JVM tests 40 pass; `fdroid` release build passes `verifyFdroidReleasePermissions`; all 12 manifest mutations fail the release build, and the `play` no-op builds.

## Spec Change Log

- **2026-10-21, spike Finding 1 (correct-course, Shiva approved):** the `SMS_DELIVER` `<queries>` entry left `getDefaultSmsPackage()` null on API 36, so every notification was discarded. AD-9 and AD-10 now require a `SENDTO` + `smsto` `<queries>` entry; the Code Map, notify manifest, Gradle check and mutation test follow. KEEP: everything else in the implementation (it matched AD-9 in the spike).

## Review Triage Log

Pass 1 (2026-10-21; blind, edge-case, verification-gap layers).

| # | Layer | Finding | Verdict | Evidence | Route |
|---|---|---|---|---|---|
| 1 | edge | `onDestroy` never clears the recovery `connected` flag | medium | `BankSmsListener.onDestroy` only clears `listener`; an unbind without `onListenerDisconnected` leaves `connected` true, so `recoverListener()` never acts: the exact recovery case | patch |
| 2 | edge | io task catches only `IOException` | medium | `NotifyRuntime.io` is `newSingleThreadExecutor`; a `RuntimeException` from `offer` reaches the default handler and kills the process | patch |
| 3 | blind+edge | rename fallback deletes the good store on Android | medium | `PendingStore.write` l.205–207 deletes `file` on any failed rename, so a second failure leaves no store; the fallback is meant only for the Windows JVM | patch |
| 4 | blind | `read()` treats a transient read error as corruption and overwrites | medium | `catch (_: Exception)` wraps `readBytes`; a one-off `IOException` resets the epoch and writes an empty store | patch |
| 5 | blind+gap | no test for a failed store write | medium | no test forces `write` to fail; `mutate` ordering is unguarded | patch |
| 6 | gap | nothing pins `HAS_NOTIFY` true for `fdroid` | medium | only the producer references it; the Dart tests mock the reply | patch |
| 7 | gap | Kotlin↔Dart channel payload keys untested | medium | Dart decodes hand-written maps; no JVM test sees the Kotlin maps | patch (pure map builders + key test) |
| 8 | gap | bootstrap's read of `smsImportNotifierProvider` untested | low | deleting `main.dart` l.58 keeps every test green; start-time recovery is a story AC | patch |
| 9 | gap | Kotlin JVM tests run only in on-demand `build.yml` | medium | `release.yml` runs analyze and test only | patch (release.yml); AGENTS.md line deferred (agent-context file) |
| 10 | edge | old engine cleanup can clear a newer engine's sink | low | `FlavorChannels` cleanup sets `eventSink = null` unconditionally | patch |
| 11 | blind | debug `FORCE_RECOVER` receiver exported with no permission | low | any app on a debug device can toggle the listener; `android.permission.DUMP` keeps adb working | patch |
| 12 | blind | spike log prints contact names and numbers | low | `SpikeLog.posted` logs every title and Person name from the SMS app | patch (log only names that normalise to a valid sender key) |
| 13 | gap+edge | `SenderKeys` KDoc claims a Dart test runs the vector | low | no Dart `normalizeSender` or vector test yet (Story 3.1) | patch |
| 14 | blind | identical plain-style messages in one conversation collapse | low | follows AD-9's plain seen-set key `(sbn.key, address, body)`; spike found MessagingStyle on every image | defer (spine-level) |
| 15 | gap | `toFields` and Activity routes have no JVM test | low | need Android or Robolectric, which AD-13 avoids | defer |
| 16 | blind+edge | seen-set 500 < pending 2000 lets an evicted message be re-stored | low | needs a message to stay in an unread notification across 500 newer kept messages; Story 3.9 dedupes by `sourceHash` | reject |
| 17 | blind+edge | backup check ignores qualified `res/xml-v31/` | low | needs someone to add a qualified override; fix is non-trivial | reject |
| 18 | blind+edge | `ack` hides stale-epoch result | false | AD-9 defines stale acks as no-ops; `fetchPending` returns `epoch`, so the drain detects a reset | reject |
| 19 | blind | two re-derives on resume | low | both read `status()`; classification uses `listenerEnabled`, which the toggle does not change | reject |
| 20 | blind | `classifySmsCapture(true, null)` gives `noNotifyFlavor` | low | unreachable: the provider passes a non-null status when the flag is true (`sms_capture_available_provider.dart:73`) | reject |
| 21 | blind | `ticks()` streams overwrite each other's handler | low | one subscriber today; Story 3.9's drain is the only planned one | reject |
| 22 | blind | retired settings rows never cleaned; `readSms` meaning changed | false | the spine says keys no longer in `AppSettings` are ignored; no shipped build ever set `readSms` | reject |
| 23 | blind | CI runs only debug unit tests and no flutter analyze/test | false | `build.yml` `verify` runs analyze and test; the mutation script builds the release variant and the `play` no-op | reject |
| 24 | edge | first-seen time recorded only for kept messages | low | needs the mirror to gain a key while a plain notification stays posted | reject |
| 25 | edge | a malformed tick envelope throws a non-`PlatformException` | low | envelopes come from the engine codec | reject |
| 26 | edge | a null end-of-stream closes the broadcast controller | low | the engine sends it only on teardown | reject |
| 27 | edge | mutation script lacks `SEND_SMS`, `RECEIVE_MMS`, `fullBackupContent`, `cloud-backup` cases | low | same loop and the same check branches as the tested cases | reject |
| 28 | edge | spike toggle and rebind unproven; no API 33/34 image | real | already tracked: the story stays in review until Shiva's real-phone run (spike gate) | reject (tracked) |

## Design Notes

`FlavorChannels` split: Kotlin can't reference a class absent from a flavor, so `src/main/` calls one entry point that each flavor family defines. Today only `fdroid` exists, so `src/noNotify/` is compiled by no variant yet; a Gradle check (or a future `play` flavor) proves it builds.

## Verification

**Commands:**
- `flutter analyze` -- 0 issues
- `flutter test` -- all pass
- `cd android && ./gradlew :app:testFdroidDebugUnitTest` -- all pass
- `flutter build apk --release --flavor fdroid` -- succeeds; `verifyFdroidReleasePermissions` passes
- Mutations (as in `build.yml`) each fail `assembleRelease`

**Manual checks:**
- Device matrix and spike notes in `docs/spikes/notification-listener.md`.
