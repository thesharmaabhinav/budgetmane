# Rubric walker review: spine update 2026-10-21 (update3)

**Target:** `ARCHITECTURE-SPINE.md` (updated 2026-10-21), `.memlog.md` entries 85–100.
**Checked against:** `reviews/validation-report-2026-10-21.md`, `SPEC.md`, the shipped code (`lib/`, `android/app/`, `.github/workflows/`, `pubspec.yaml`, `test/architecture_test.dart`), and `epics/epic-3-import-from-bank-sms.md`.
**Reviewer:** rubric walker (read-only except this file).

## Verdict

**Not ready for Epic 3 yet: pass-with-fixes once the new findings are closed.** The update closes 9 of the 12 critical/high validate findings and partly closes the other 3; none is still open. The AD-9 rewrite is much tighter. But it adds one new critical issue: a transient empty mirror push wipes `PendingStore`. It also adds five new high issues: the onboarding mirror source, a dead onboarding drain trigger, the `MessagingStyle` null-sender semantics, AD-8 game time against the shipped `terms.dart`, and Epic 3 stories that now contradict AD-9. Each one is fixed by a one-paragraph spine edit plus a correct-course pass on Stories 3.8–3.10.

## 1. Closure of validate critical/high findings

| # | Finding | Status | Reason |
| --- | --- | --- | --- |
| C1 | Mirror lifetime; Dart never re-checks sender; AD-2 silent on native stores | **closed** | Mirror is persisted in `PendingStore` (`noBackupFilesDir`), loaded before any post, pushed on start/onboarding/rule change; drain drops inactive `senderKey`s as processed; AD-2 names the native capture state as a disposable exception. (See new N-C1: the push rule now creates a different loss path.) |
| C2 | Re-posts create duplicates / resurrect tombstones | **closed** | Per-message `MessagingStyle` timestamp, fallback `Notification.when` (not `postTime`), persisted seen-set and `sourceHash` over a stable `receivedAtMs` make re-posts hash identically; tombstones hold. |
| H1 | `requestRebind` does not recover an OEM-killed listener | **closed** (spike-dependent) | Recovery now toggles the component with `setComponentEnabledSetting`; Deferred row corrected; Story 3.8 spike confirms. Owner/trigger still loose (M1). |
| H2 | `getDefaultSmsPackage()` null on API 30+ | **partial** | `<queries>` declared, AD-10 check asserts it, null discards. The suggested "reported in `status()`" was not adopted, so a device with no default SMS app shows `available` and silently captures nothing (M5). |
| H3 | Play row contradicts Play SMS policy | **closed** | Deferred row rewritten (paste-only `play` flavor or exception); memlog 88 records the risk and restated rationale. |
| H4 | Capture off doesn't stop the listener; no onboarding push | **partial** | Empty push when `readSms` off clears `PendingStore` (closed). The onboarding half is ambiguous: the rule reads persisted `readSms`, which is only written at onboarding commit, and "SMS step is showing" has no state source (N-H1). |
| H5 | Rejected message never acked | **closed** | `DomainError` = processed (unparsed); failed only on `DataError`. |
| H6 | Late drains bypass grace | **partial** | Spine fixes it with `capturedAt` and game time, but the shipped `domain/game/rules/terms.dart` (`survivalHp`, `isFinal`) still uses `createdAt`, the finality claim changed meaning, and no story owns the change (N-H4, M4). |
| H7 | `PendingStore` two writers | **closed** | Default process, one process-wide object, one lock, atomic write before release. |
| H8 | Paste/capture matching too strict | **closed** | `normalizeBody` collapses whitespace runs; both hashes and content match use it. (Fixture of notification-vs-paste pairs is not named; low, L4.) |
| H9 | Memlog not updated for pivot | **closed** (spine) | Entries 85–100 append the decisions and entry 86 lists every superseded line. SPEC/UX memlogs still lag (recorded as question 100, out of spine scope). |
| H10 | CI no longer gates merges | **closed** (by amendment) | AD-13 now states CI is on demand with a local gate, and memlog 87 records the user decision. The gate is weaker than claimed (M3). |

**Totals:** closed 9, partial 3, open 0.

Of the validate medium and low findings, most are closed: restore rollback, the cold-start trigger, low-RAM, the `androidx.core` pin, `PendingStore` ids/epoch/`dropped`, the mirror writer, platform backup, the Kotlin test harness, Android 15 redaction, the AD-1/Stack ratification, the Bootstrap/tree/`main.dart` notes, `openAppDetails` owner, "reconcile `readSms`", and the API 24–26 access check. Four remain open:
- the restricted-settings hint still shows to users who simply declined (L8);
- the epics and stories are still out of line (worse now, N-H5);
- `game-catalog.md:43` still says "SMS inbox";
- the "loosely matches" wording survives in Story 3.8.

## 2. Good-spine checklist

| Check | Result | Notes |
| --- | --- | --- |
| Real divergence points fixed for the epics | **mostly** | Epics 1–2 (shipped) and 4–6 are pinned. Epic 3 divergence points are named, but N-C1, N-H1, N-H2 and N-H3 leave four places where two correct-looking implementations differ. |
| Each AD Rule enforceable and prevents its stated divergence | **mostly** | AD-1, AD-10 and AD-12 are machine-enforced. AD-13's "stories marked done without checks" is now honor-system, and the local gate skips the Kotlin JVM test, so AD-9's shared vector agreement is only proved on manual dispatch (M3). AD-8's grace no longer delivers "never survival … for that period" after grace for late drains (N-H4). |
| Nothing in Deferred lets two units diverge | **pass** | Each row either names its interim rule (RCS, redaction, title forms → dropped, paste covers) or is purely additive. The Play row now forbids `src/notify/` in `play`. |
| Ratifies the existing code | **partial** | Ratified: AD-1 `ui/` imports, Stack (phosphoricons, flutter_lints, Kotlin/AGP/Gradle, SQLite 3.54.0), registries, `allowBackup`. Not ratified, and with no owner named in memlog 100: `terms.dart` grace on `createdAt` (N-H4), and `dataExtractionRules`/`fullBackupContent`, which are absent from the manifest and the Gradle check (M2). |
| Covers SPEC CAPs | **mostly** | CAP-1, CAP-3 to CAP-11 are covered. CAP-2 "notifications still on screen at grant are imported" is at risk from N-H1 and N-H2. CAP-2 "captured while the app is closed are imported on the next resume" is at risk from N-C1. |
| Every dimension decided or deferred | **pass** | Environments, distribution, signing, versioning, CI cadence, logging, data at rest, backup, migrations and offline operation are all decided. There is no server or ops surface. |

## 3. New findings introduced or exposed by the update

### Critical

**N-C1. A transient empty mirror push wipes every message captured while the app was closed.**
- *Location:* AD-9 › Listener › Mirror › Writer, and › Effects of a push.
- *Issue:* "It pushes on every emission, including the first after app start and after the database provider is invalidated" combines with "an empty push clears `PendingStore` and resets `dropped`".
  - A Riverpod provider deriving from `settingsProvider` and the sender rules emits while those are loading, erroring, or being rebuilt after AD-11 step 7 / rollback invalidation.
  - An implementer who maps "not loaded" to "empty set" pushes `[]` on every cold start, and so deletes the whole backlog. That breaks CAP-2 ("captured while the app is closed are imported on the next resume").
  - The app-start drain trigger runs "after the first mirror push", so it would drain an already-cleared store.
- *Suggested fix (replace the Writer bullet's last sentence and the Effects bullet):*
  > It pushes only values derived from loaded data: while settings or sender rules are loading or in error, it pushes nothing. It pushes on every change of the derived set, including the first loaded value after app start and after the database provider is invalidated.
  > **Effects of a push:** an empty set pushed because `readSms` is off (or the flavor/onboarding condition is false) clears `PendingStore` and resets `dropped`. A push that adds a key re-runs the Connect pass when the listener is connected.

  Add a state test: cold start with a non-empty `PendingStore` and slow settings load issues no `setSenderKeys([])`.

### High

**N-H1. During onboarding the mirror reads a `readSms` that does not exist yet.**
- *Location:* AD-9 › Mirror › Writer; AD-3 onboarding command.
- *Issue:*
  - The rule derives the set "from the active `SenderRule`s when `readSms` is on and either onboarding is done or the onboarding SMS step is showing".
  - In the shipped code (`lib/state/commands/onboarding_command.dart`), `readSms` lives in `onboardingDraftProvider` until the onboarding command commits. Persisted `readSms` is `false` throughout onboarding.
  - So the mirror is empty when the user grants access. The Connect pass keeps nothing, and CAP-2's "still on screen at grant" import never happens.
  - "The onboarding SMS step is showing" is also UI state, and `state/` cannot observe it unless a state-layer fact exists.
- *Suggested fix:*
  > It derives the set from the active `SenderRule`s when capture is wanted, else empty. Capture is wanted when `onboardingDone` and persisted `readSms` are true, or when onboarding is not done and `onboardingDraftProvider.readSms` is true while `onboardingSmsStepActiveProvider` (set by the SMS step's registration on enter, cleared on leave) is true. `applyRegistry()` runs at app start, so rules exist before onboarding.

  Story 3.10's SMS step defaults the draft `readSms` to true before calling `openSmsCaptureSettings()`.

**N-H2. The onboarding drain trigger is always guarded out.**
- *Location:* AD-9 › Draining › Triggers vs › Guard / Single-flight.
- *Issue:*
  - The trigger "onboarding once capture becomes available" fires while `onboardingDone` is false. The guard returns early, and the rerun flag is set only for restore guard-outs, so the call is lost.
  - Grant-time messages sit in `PendingStore` until the next resume or tick. That breaks CAP-2 "while the app is open they land within seconds" for the first-run moment.
  - Story 3.10 already expects a drain after the onboarding command commits, which the spine does not list.
- *Suggested fix:* replace that trigger text with:
  > …the commit of the onboarding command (AD-3), the return from Settings when capture becomes `available` with onboarding done, and the end of a restore (AD-11 step 9).

**N-H3. The `MessagingStyle` null-sender fallback contradicts the platform's meaning of null.**
- *Location:* AD-9 › Listener › Fields.
- *Issue:*
  - In `NotificationCompat.MessagingStyle.Message`, a null `person` (sender) means the message is from the device user, and the style's `user` Person is used instead.
  - The rule "A message with a null sender person takes `conversationTitle` as `address`" therefore captures the user's own outgoing texts in a bank thread, attributed to the bank.
  - The next sentence says "Messages from the device user are skipped" but gives no detection test, so Kotlin implementers will disagree.
  - Note: Android 15 redaction empties the Person's *name*; it does not null the Person.
- *Suggested fix:*
  > A message whose sender person is null, or whose person equals the style's `user` (same key, else same name), is from the device user and is skipped. Otherwise `address` is the person's name. A blank name (for example after Android 15 redaction) gives an empty `address`, which fails Match.

  Drop the `conversationTitle` fallback, or keep it only for a non-null person with a blank name in a non-group style, as a fixture-backed exception recorded by the Story 3.8 spike.

**N-H4. AD-8 game time changes shipped code and the meaning of "final", with no owner.**
- *Location:* AD-8 › Game time / Grace; `lib/domain/game/rules/terms.dart` (`survivalHp` filters `createdAt < graceEnd`, and `isFinal` documents "rows created at or after graceEnd no longer count"); memlog 100.
- *Issue:*
  - The spine now judges on `capturedAt ?? createdAt`, but the shipped Epic 2 code uses `createdAt`, and memlog 100 assigns only "capturedAt migration" to Story 3.8, not the `terms.dart` change.
  - A captured SMS drained any time later with `capturedAt` inside a closed period now changes that period's survival, streak and XP after the grace window. So "never survival, streaks or unlocks for that period" (Grace) is no longer true, and `isFinal` no longer means the survival ledger is closed.
  - Two units, the existing period status and a new Epic 4 evaluator, will disagree on whether a final period can flip.
- *Suggested fix:* in AD-8 › Grace, append:
  > Grace makes a closed period final against edits and manual entries only; a captured message drained later still applies on its game time, which may lower survival, streaks and XP for that period (unlocks stay, per Unlocks).

  In memlog 100, add "Story 3.9 (or a 3.8 task) updates `terms.dart` `survivalHp` and `isFinal` to game time, with a test that a late-drained overspend flips a closed period to not survived".

**N-H5. The Epic 3 stories now contradict the updated AD-9 in at least eight places.**
- *Location:* `epics/epic-3-import-from-bank-sms.md`.
  - Story 3.8:
    - L327: `postTime` fallback, `(sbn.key, address, body)` seen-set.
    - L328: "loosely matches".
    - L340: `ack(ids)` without `epoch`, `status()` returns `{listenerEnabled, apiLevel}`, no `epoch` in `fetchPending`.
    - L344–346: `requestRebind` on start.
    - L349: "loose matching".
  - Story 3.9 L398: hash `sha256(address + "\n" + body + "\n" + receivedAtMs)`, which uses the raw address, has no `"sms\n"` prefix and skips `normalizeBody`; no `capturedAt`.
  - Story 3.10 L471: "the listener keeps buffering … while access stays on" after capture is turned off, which contradicts the empty-push-clears rule.
- *Issue:* "spine wins on conflict" holds, but build agents implement from the story ACs. Memlog 100 lists only part of this lag.
- *Suggested fix:* run `bmad-correct-course` (or edit the story specs) to align Stories 3.8, 3.9 and 3.10 with AD-9 as updated. In memlog 100, add:
  > Stories 3.8/3.9/3.10 ACs contradict AD-9 (match, seen-set key, fallback time, channel shapes incl. epoch/status, rebind, hash formula, capturedAt, capture-off buffering); align before 3.8 starts.

### Medium

**M1. Recovery has no owner, and `listenerConnected` is undefined.**
- *Location:* AD-9 › Recovery; `status()`.
- *Issue:*
  - No `SmsChannel` method toggles the component, so it is unclear whether Dart or `MainActivity` does it.
  - `listenerConnected` has no stated source.
  - On a cold start the system may still be binding, so a naive "enabled && !connected" check toggles on every launch and can cause a disconnect/reconnect churn.
- *Suggested fix:*
  > `listenerConnected` is an in-process flag set in `onListenerConnected` and cleared in `onListenerDisconnected`. `SmsChannel.rebindListener()` performs the toggle. Only `SmsImportNotifier` calls it, on app start and resume, when `status()` reports `listenerEnabled && !listenerConnected` both at the call and again 2 s later.

  Add `rebindListener()` to the Kotlin channel list.

**M2. Platform-backup rules are in the spine but not in the code or the check.**
- *Location:* AD-10 › Platform backup / Enforcement; `android/app/src/main/AndroidManifest.xml`; `CheckReleaseManifestTask` in `android/app/build.gradle.kts`.
- *Issue:*
  - The manifest sets only `allowBackup="false"`, and the Gradle check asserts only that.
  - On apps targeting API 31+, `allowBackup="false"` does not stop device-to-device transfer. So until `dataExtractionRules` exists, the ledger can leave the device outside AD-11.
  - No story owns the fix; memlog 100 omits it.
- *Suggested fix:* add to memlog 100:
  > Story 3.8 (or a chore before release) adds `res/xml/data_extraction_rules.xml` and `full_backup_content.xml` excluding all domains, references them from `<application>`, and extends `CheckReleaseManifestTask` to require both attributes.

**M3. The local gate and the release path skip AD-9/AD-10 checks.**
- *Location:* AD-13 › When CI runs.
- *Issue:*
  - The local gate is `flutter analyze` plus `flutter test`. That does not run the Kotlin JVM tests (shared vector, field extraction) or the AD-10 mutation test.
  - `release.yml` runs only analyze and test. "build.yml is dispatched and must pass" before a tag is not enforced.
  - AD-9's claim "the shared vector proves the port agrees" therefore rests on a manual step.
- *Suggested fix:* in AD-13 › Local gate, append:
  > Stories that touch `android/` also run `./gradlew -p android :app:testFdroidDebugUnitTest`.

  In AD-13 › Before a release tag, replace with:
  > `release.yml` calls `build.yml` (`workflow_call`) as a required job before the signed build.

**M4. `capturedAt` has loose ends.**
- *Location:* AD-8 › Inputs / Immutable inputs; AD-9 › Importing › Times; Consistency › Entity names.
- *Issue:*
  - AD-8 Inputs lists readable attributes "(`origin`, `status`, `createdAt`)" but omits `capturedAt`.
  - `Notification.when` and the per-message timestamps are set by the SMS app and can be skewed or in the future. A future `capturedAt` pushes a debit past `period.end + 3 days` and out of the closed period it belongs to.
  - The schema change (new nullable `transactions.captured_at`, `schemaVersion` 1→2 via `make-migrations`) is stated only in memlog 100, under Story 3.8, while Story 3.9 is the writer.
- *Suggested fix:*
  - Change Inputs to "(`origin`, `status`, `createdAt`, `capturedAt`)".
  - In Importing › Times: "`capturedAt = min(receivedAtMs, drain time)`; `occurredAt = receivedAtMs` (editable)".
  - Add to AD-12 or memlog 100: "`capturedAt` lands as schema v2 in the story that first writes it (3.9), with a migration test; restored v1 backups migrate with `capturedAt` null".

**M5. A null default SMS package is invisible to the user.** (Residual of H2.)
- *Location:* AD-9 › Filter; `status()`; Availability.
- *Issue:* on a device with no default SMS app (tablets, some work profiles), capture shows `available` but nothing is ever captured.
- *Suggested fix:* add `defaultSmsPackagePresent` to `status()` and an `unavailable` reason in `classifySmsCapture` ("no default SMS app"), with the UI offering paste.

### Low

- **L1 "dropped" means two things.** *Location:* AD-9 › Outcomes vs › Store / `fetchPending`. The *dropped* drain outcome is a discarded message, while the `dropped` counter counts store overflow. *Fix:* rename the outcome to *discarded* ("*Discarded* means a `-P` header…").
- **L2 The guard strands pending messages.** *Location:* AD-9 › Guard. When access is revoked with `readSms` on, the state is `off`, so messages already in `PendingStore` never drain until access returns. *Fix:* guard on "capture is `unavailable`" rather than "not `available`", since the channel works without a bound listener.
- **L3 Garbled sentence.** *Location:* AD-11 › Import step 1. "set `restoringProvider`, which drains (AD-9) and the celebration queue check" is missing a verb. *Fix:* "set `restoringProvider`, which drains (AD-9) and the celebration-queue check read".
- **L4 `normalizeBody` gaps.** *Location:* AD-9 › Body normalisation.
  - "converts line endings to `\n` and collapses every run of whitespace to one space" is redundant (`\n` is collapsed too).
  - There is no rule for changing `normalizeBody` after release, although it feeds every `sourceHash`.
  - The notification-vs-paste fixture from H8 is not named.
  - *Fix:* "trims it and collapses every run of whitespace (including line breaks) to one space. Any change ships with a migration that recomputes `sourceHash` for rows with `rawBody`. `test/fixtures/sms/notification_vs_paste.yaml` pins the paste/capture pairs."
- **L5 Connect re-run while unbound.** *Location:* AD-9 › Effects of a push. "A push that adds a key re-runs the Connect pass" is impossible while the listener is unbound. *Fix:* "…when the listener is connected" (included in the N-C1 text).
- **L6 Channel registration unspecified.** *Location:* AD-9 › Availability / Flavors. `flavorHasNotify` depends on `SmsChannel` being unregistered in non-notify flavors, but `MainActivity` sits in `src/main`. *Fix:* "`src/notify/` contributes a `NotifyPlugin` (Flutter plugin class registered from the notify source set); `src/main` never references notify classes."
- **L7 "Inbox" is ambiguous.** *Location:* AD-9 › Triggers ("pull-to-refresh on Home and Inbox"). Post-pivot, "Inbox" reads like the SMS inbox. *Fix:* "Home and the review Inbox screen".
- **L8 Restricted hint for decliners** (carried from validate). *Location:* AD-9 › Restricted settings. The hint still shows to users who simply declined. *Fix:* accept and say so: "users who declined also see it; the copy is phrased conditionally".
- **L9 Other channel errors undefined.** *Location:* AD-9 › Availability. A `PlatformException` other than `MissingPluginException` from `status()` has no defined state. *Fix:* "any other `status()` error keeps the last state (initially `off`) and is retried on resume".

## Counts

| Severity | Count |
| --- | --- |
| Critical | 1 |
| High | 5 |
| Medium | 5 |
| Low | 9 |

Closure of validate critical/high findings: 9 closed, 3 partial, 0 open.
