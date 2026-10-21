---
type: sprint-change-proposal
date: '2026-10-21'
project: BudgetMane
trigger: 'Architecture validate + update3 gate fixes to AD-8/AD-9/AD-10/AD-11 left Epic 3/6 stories, epics.md and game-catalog.md behind the spine'
scope: Moderate
mode: Batch
status: approved
approved: '2026-10-21'
applied: '2026-10-21'
follows: sprint-change-proposal-2026-10-21.md
---

# Sprint Change Proposal: Bring stories in line with the 2026-10-21 spine gate fixes

## 1. Issue Summary

**Problem.** After the notification-listener pivot (`sprint-change-proposal-2026-10-21.md`), the architecture spine went through a validate run and an update run with a reviewer gate (`reviews/*-validate.md`, `reviews/*-update3.md`). The gate changed AD-8, AD-9, AD-10 and AD-11 in ways the stories do not yet reflect. The spine is binding and wins on conflict, so Stories 3.5, 3.8, 3.9, 3.10 and 6.4, the `epics.md` summaries (AD-8, AD-9, AD-11, UX-DR19/20, coverage table, Epic 3 summary), `game-catalog.md:43` and Epic 4 line 59 now contradict it. Shipped code (`terms.dart`, `AppSettings`, `build.gradle.kts`) also lags.

**Category.** Technical limitation discovered during design validation (pre-implementation). No Epic 3 story has started.

**Evidence: what the spine now says that the stories don't**

| Area | Spine (current) | Story text (stale) |
| --- | --- | --- |
| Sender mirror | Kotlin persists it in `noBackupFilesDir`; one Dart provider pushes it only from loaded data; replacing it never deletes pending; drain is the authority on active senders | 3.9: push on every stream emission and app start (an empty push on cold start would wipe buffered SMS: **critical**) |
| Clearing pending | only `clearPending()`, only from the `readSms` on→off settings command | not specified |
| Re-post duplicates | fallback `receivedAtMs` = first-seen time per `(sbn.key, address, body)`, reused on re-post; seen-set of 500 persisted | 3.8: `postTime`, seen-set without time |
| Sender match | exact: Kotlin `normalizeSender` port, valid and in mirror | 3.8: "loosely matches" |
| Self messages | MessagingStyle message with null Person or `style.user` skipped | not specified |
| Store | one process-wide `PendingStore`, one lock, atomic writes, `epoch`, `fetchPending(afterId, limit)`, `ack(epoch, ids)`, `ackDropped(epoch, n)` | 3.8: `fetchPending(limit)`, `ack(ids)` |
| Rebind | `recoverListener()`: component disable+enable back-to-back in one method (enable in `finally`), guarded by 10 s / 1 min; `requestRebind` is a no-op | 3.8: `requestRebind` on start |
| Manifest | `<queries>` for `SMS_DELIVER`; `dataExtractionRules` + `fullBackupContent` with explicit excludes; Gradle check reads the XML | missing |
| Flavor flag | `BuildConfig.HAS_NOTIFY` via `budgetmane/platform` channel in `src/main/` | 3.8: inferred from flavor |
| Availability | `status()` adds `listenerConnected`, `lowRam`, `hasDefaultSmsApp`; `unavailable` has three reasons | 3.8: `{listenerEnabled, apiLevel}`, one reason |
| Hashes | captured `sha256("sms\n"+senderKey+"\n"+normalizeBody(body)+"\n"+receivedAtMs)`; `normalizeBody` collapses whitespace | 3.9: `sha256(address\nbody\nreceivedAtMs)`; 3.5: no whitespace collapse |
| Game time | new immutable `Transaction.capturedAt = min(receivedAtMs, createdAt)`; game time `capturedAt ?? createdAt`; grace judged on game time; period judged only once `now ≥ end + 3 days` | no column; `terms.dart` filters on `createdAt` |
| Drain | processed/failed by `DataError` only; zero-processed page ends drain; guard re-checked per page; rerun after restore; triggers add app start and restore end | 3.9: partial |
| Onboarding | mirror follows the onboarding draft `readSms` from "Turn on SMS capture" until commit/abandon; drain on commit | 3.10: push after commit only |
| Restore | AD-11 steps 1–9 with drain lock, tmp+fsync+rename copy, WAL cleanup, no channel call in step 6, rollback split, recovery integrity check | 6.4: old 9 steps |

**Code checked (2026-10-21):** `schemaVersion` = 1, `Transaction` has no `capturedAt`; `terms.dart` already gates on `isFinal` and `period_status.dart` already returns `PeriodStatus.inGrace` (pending), but `survivalHp` filters on `createdAt`; `build.gradle.kts` still uses `smsFlavors`; `AppSettings` still has `lastScanAt`, `rescanAfterRestore`, `smsPermissionAsked`, `smsRationaleSeen`; `src/notify/` rename is committed; `lib/domain/parsing/` and `test/fixtures/` don't exist yet (Stories 3.1–3.4 not built).

**Decisions taken with Shiva (2026-10-21)**

| Question | Decision |
| --- | --- |
| Who owns `capturedAt` + the `terms.dart` game-time change | New **Story 3.0** before Stories 3.5/3.9 (pure Dart + drift). Story 3.8 stays Android-focused. |
| Story 3.8 needs the shared sender vector, but 3.1 isn't built | **Story 3.8 seeds** `test/fixtures/sender_normalisation.yaml`; Story 3.1 later adds the Dart test over the same file. |
| Device spike | Part of Story 3.8: record real SMS-app notification title forms and test the component-toggle rebind on API 35/36. |
| Build order | Start building at Story 3.8 after this proposal is applied. |

## 2. Impact Analysis

**Checklist**

| Item | Status | Note |
| --- | --- | --- |
| 1.1 Trigger | [x] | Spine validate + update3 gate, 2026-10-21 |
| 1.2 Problem | [x] | Stories behind a binding spine |
| 1.3 Evidence | [x] | Table above; memlog last open question |
| 2.1 Current epic (3) | [!] | Completable; 3.5, 3.8, 3.9, 3.10 rewritten; new 3.0 |
| 2.2 Epic-level change | [!] | Add Story 3.0; story-order note |
| 2.3 Remaining epics | [!] | Epic 6 Story 6.4 rewritten; Epic 4 line 59 wording |
| 2.4 New/obsolete epics | [N/A] | none |
| 2.5 Epic order | [x] | unchanged; Story 3.8 may start before 3.1–3.7 |
| 3.1 PRD/SPEC | [N/A] | SPEC already says notification capture, no SMS permission |
| 3.2 Architecture | [x] | Spine is the source; no spine edits |
| 3.3 UX | [!] | `epics.md` UX-DR19/20 wording; DESIGN/EXPERIENCE already updated |
| 3.4 Other artifacts | [!] | `game-catalog.md:43`; `sprint-status.yaml` adds 3-0; `deferred-work.md` allowBackup item closed by 3.8 |
| 4.1 Direct adjustment | Viable | Effort Medium, risk Low |
| 4.2 Rollback | Not viable | nothing to roll back; shipped `terms.dart` gets a forward change |
| 4.3 MVP review | Not viable | scope unchanged |

**Epic impact.** Epic 3 gains Story 3.0 and four rewritten stories. Epic 6 Story 6.4 follows AD-11. Epic 4 wording only (its stories already use `isFinal`).

**Technical impact.**

- Schema v1 → v2 (`transactions.capturedAt INTEGER NULL`) through `drift_dev make-migrations` (AD-12).
- Shipped `terms.dart` `survivalHp` filters on `gameTime(t)` instead of `createdAt`. `isFinal`/`PeriodStatus.inGrace` already implement "judge only after grace"; their docs name it "pending" per AD-8.
- Android: `<queries>`, backup XMLs, Gradle XML-reading check, `notifyFlavors`, `BuildConfig.HAS_NOTIFY`, `budgetmane/platform` channel, `androidx.core` strictly 1.18.0.
- Local gate for stories touching `android/` adds Kotlin JVM tests and `flutter build apk --release --flavor fdroid`.

## 3. Recommended Approach

**Direct adjustment.** Rewrite the affected stories to match the spine, add Story 3.0, fix the summaries. No spine edits, no scope change.

- **Effort:** Medium (documentation now; Story 3.0 is small, Story 3.8 grows).
- **Risk:** Low for planning. Story 3.8 carries device risk (title forms, rebind on API 35/36), handled by a spike with a stop rule: a contract the spike disproves goes back to correct-course on AD-9, not patched in code.
- **Timeline:** Story 3.8 is roughly 1.5× its previous size; Story 3.0 adds about half a day.

## 4. Detailed Change Proposals

### 4.1 Stories: `epics/epic-3-import-from-bank-sms.md`

#### Frontmatter and header

```
OLD depends_on: 'Stories 3.1–3.4: Epic 1 🚦 Lanes-open (Story 1.6). Stories 3.5+: Epic 1 complete.'
NEW depends_on: 'Stories 3.0–3.4: Epic 1 🚦 Lanes-open (Story 1.6). Stories 3.5+: Epic 1 complete. Story 3.0 before 3.5 and 3.9.'
```

Story order paragraph: OLD "Stories 3.1–3.4 are pure Dart…" → NEW "Stories 3.0–3.4 are pure Dart and repository work that can start at Epic 1's 🚦 Lanes-open milestone; Story 3.0 must land before Stories 3.5 and 3.9, which write `capturedAt`. Stories 3.5–3.10 need Epic 1 merged. Story 3.8 may run before Stories 3.1–3.7: it seeds the shared sender vector and depends on no Dart parsing code. …" (rest unchanged).

Rationale: new Story 3.0; build starts at 3.8.

#### NEW Story 3.0: Captured time and game time

```
### Story 3.0: Captured time and game time

As a developer,
I want an immutable `Transaction.capturedAt` and one game-time rule in `terms.dart`,
So that an SMS drained late is judged on when it arrived, and no period is scored before its grace ends.

**Requirements:** FR31 (grace); AD-8 (Inputs, Immutable inputs, Game time, Grace), AD-12, AD-2
**Shared files:** `lib/domain/ledger/model/transaction.dart`, `lib/data/db/**` (transactions table, `app_database.dart`), `drift_schemas/**`, generated migration tests, `lib/data/repositories/transaction_repository.dart`, `lib/domain/game/rules/terms.dart`, `lib/domain/game/rules/period_status.dart`
**Must land before:** Stories 3.5 and 3.9.

**Acceptance Criteria:**

**Given** the `transactions` table
**When** this story lands
**Then** it gains a nullable `capturedAt INTEGER` column (UTC epoch ms), `schemaVersion` goes from 1 to 2 through `dart run drift_dev make-migrations`, and the schema snapshot and generated migration test are committed
**And** existing rows keep `capturedAt = null`, and no table is dropped or recreated

**Given** `Transaction`
**When** it is built
**Then** it has `capturedAt: int?`, included in equality and `hashCode`
**And** `TransactionRepository`'s update path never changes `capturedAt`, `createdAt` or `origin`; a test edits a row and asserts all three are unchanged

**Given** a manual entry or a paste
**When** it is created
**Then** `capturedAt` is null; only Story 3.9's captured import and Story 3.5's claim ever set it

**Given** `gameTime(t)` in `domain/game/rules/terms.dart`
**When** it is called
**Then** it returns `t.capturedAt ?? t.createdAt`, and it is the only definition of game time

**Given** `survivalHp`
**When** it builds the survival ledger
**Then** it keeps rows with `gameTime(t) < graceEnd(period)` (previously `createdAt`)
**And** a test shows a debit with `capturedAt` inside an overspending period and `createdAt` after `graceEnd` still counts, so the period is not survived
**And** a test shows a manual back-dated debit created after `graceEnd` still changes HP but not survival

**Given** a period whose grace window has not ended
**When** it is judged
**Then** `periodStatus` returns `inGrace` (pending), `isSurvived` is false, `periodStreak` skips it, and the doc comments call this "pending" per AD-8; a test asserts the status leaves `inGrace` exactly at `graceEnd`
**And** "day logged" still uses `createdAt` (the `terms.dart` header says so)

**Given** `GameSnapshot`
**When** its field test runs
**Then** transactions carry `capturedAt`
```

#### Story 3.5: Paste an SMS

```
Section: Requirements
OLD: **Requirements:** FR12, FR13, FR18; AD-9 (Importing: paste); UX-DR25 (Inbox shell), UX-DR26
NEW: **Requirements:** FR12, FR13, FR18; AD-9 (Importing: paste, Body normalisation, Content match), AD-8 (`capturedAt` on claim); UX-DR25 (Inbox shell), UX-DR26
     **Depends on:** Story 3.0

Section: Shared files — add `lib/domain/parsing/rules/normalize_body.dart`

Section: AC (paste hash)
OLD: **And** `sourceHash = sha256("paste\n" + trimmedUppercasedRawSender + "\n" + normalizedBody)`, where `normalizedBody` is the body trimmed with line endings converted to `\n`
NEW: **And** `sourceHash = sha256("paste\n" + trimmedUppercasedRawSender + "\n" + normalizeBody(body))`
     **And** `normalizeBody` is one pure function in `domain/parsing/rules/` that trims, converts line endings to `\n` and collapses every whitespace run to one space; both hashes and every content match use it, and `rawBody` keeps the raw text

Section: AC (claim)
OLD: **Then** no row is created, and the paste row is claimed: its `sourceHash` is replaced with the captured message's `sourceHash`, so one paste absorbs at most one captured message
NEW: **Then** no row is created, and the paste row is claimed: its `sourceHash` is replaced with the captured message's `sourceHash`, and its `capturedAt` is set to `min(receivedAtMs, now)` when null; `origin`, `status` and every other column are kept, so one paste absorbs at most one captured message
     **And** captured messages are paired in drain order (`id` order) against candidate paste rows in `(createdAt, id)` order

Section: AC (importSms tests) — append:
     … and a captured message whose notification text differs from the pasted text only in whitespace (still claims the paste row)
```

Rationale: AD-9 Importing (whitespace collapse, claim sets `capturedAt`, pairing order).

#### Story 3.8: SMS notification listener and flavor (full replacement)

```
### Story 3.8: SMS notification listener and flavor

As a developer,
I want a raw-only Kotlin notification listener in a flavor-gated source set that buffers bank SMS for Dart, with capture state exposed to Dart,
So that BudgetMane imports bank SMS without any SMS permission, stores nothing it doesn't need, and Dart owns all parsing.

**Requirements:** FR6; AD-9 (Shared vector, Listener, Kotlin channel, Flavors, Availability, Settings navigation), AD-10 (Platform backup, Enforcement), AD-13 (Local gate), AD-2 (native capture state)
**Shared files:** `android/app/src/notify/**`, `android/app/src/main/**` (`budgetmane/platform` channel, backup XML), `android/app/build.gradle.kts` (`notifyFlavors`, `BuildConfig.HAS_NOTIFY`, manifest check, `androidx.core` pin), `lib/data/sms/sms_channel_client.dart`, `lib/data/platform/platform_channel_client.dart`, `lib/state/sms/sms_capture_available_provider.dart`, `lib/state/sms/sms_import_notifier.dart` (created here: settings navigation and recovery only; Story 3.9 adds draining), `lib/domain/parsing/rules/classify_sms_capture.dart`, `lib/domain/settings/model/app_settings.dart`, `test/fixtures/sender_normalisation.yaml`, `.github/workflows/build.yml`
**Device story:** needs a real Android device with Google Messages, one OEM SMS app, and API 35 and 36 images.
**May start before Stories 3.1–3.7.**

**Acceptance Criteria:**

*Device spike (first task)*

**Given** a real device and emulator images
**When** the spike runs before the listener code is final
**Then** for Google Messages and at least one OEM SMS app it records, per app and API level: whether bank SMS use `MessagingStyle`; the sender name or title form shown for a DLT header (for example `VM-HDFCBK-T`, `HDFCBK`, a saved contact name); whether incoming messages ever have a null sender Person or one equal to `style.user`; and how `Notification.when` changes when the notification is re-posted
**And** each recorded title form is added to `test/fixtures/sender_normalisation.yaml` as a notification-title case
**And** the component-toggle rebind is tested on API 35 and 36: the back-to-back disable+enable keeps notification access and the listener reconnects, and a deliberate gap test (disable, trigger a package change, then enable) confirms the revocation AD-9 guards against; one image at API ≤ 29 and one at API 33 or 34 confirm the toggle rebinds there too
**And** the findings go in the story's spike notes; if any finding contradicts AD-9 (the MessagingStyle contract, or the toggle not rebinding), development stops and a correct-course on AD-9 is raised instead of a code workaround

*Shared vector*

**Given** `test/fixtures/sender_normalisation.yaml` does not exist yet
**When** this story lands
**Then** it creates it in Story 3.1's format (input, expected key or invalid, promotional flag) with the AD-9 cases (`HDFCBK`, `VM-HDFCBK-T`, `JM-SBIINB-S`, `VM-123456-P`, `vm-hdfcbk-p `, `+919876543210`), the near-miss negatives (`HDFCBKX`, `AXHDFCBK1`) and the spike's title forms; Story 3.1 adds the Dart test over the same file

*Listener*

**Given** `BankSmsListener` in `android/app/src/notify/kotlin/`, in the app's default process
**When** a notification is posted
**Then** it is considered only when its package equals `Telephony.Sms.getDefaultSmsPackage()` (cached, refreshed at most once a minute) and it isn't a group summary; when the default package is null, or anything else is posted, it is discarded unread and never logged
**And** the `src/notify/` manifest declares `<queries>` for the `android.provider.Telephony.SMS_DELIVER` intent

**Given** one pure Kotlin function that extracts messages from a plain data class filled from the `StatusBarNotification`
**When** the notification has a `NotificationCompat.MessagingStyle`
**Then** each message yields `{address, body, receivedAtMs}` from its sender Person's name, its text and its own timestamp, and a message whose sender Person is null or equals `style.user` is skipped as the device user's own
**And** without a messaging style, `address` is `EXTRA_TITLE`, `body` is `EXTRA_BIG_TEXT` (else `EXTRA_TEXT`), and `receivedAtMs` is the time the listener first saw that `(sbn.key, address, body)`, taken from `Notification.when` (or `postTime` when `when` is 0) on that first sighting and reused on every re-post

**Given** the seen-set (last 500 kept messages, keyed by `(address, body, receivedAtMs)` for messaging-style messages and by `(sbn.key, address, body)` with its first-seen `receivedAtMs` for the rest)
**When** a message is already in it
**Then** it is skipped, so a re-post is stored once and hashes the same

**Given** an extracted message
**When** it is matched
**Then** it is kept only when the Kotlin port of `normalizeSender(address)` is a valid `senderKey` exactly equal to one in the mirror, and its body is at most 4000 characters; there is no parsing and no `-P` filtering

*Store and mirror*

**Given** `PendingStore`
**When** it is used
**Then** it is one process-wide object holding the pending messages, the mirror and the seen-set in `noBackupFilesDir`, loaded before the listener handles any post; every operation (append, fetch, ack, clear, mirror replace, seen-set update) runs under one lock, and each change is written atomically (temp file + rename) before the lock is released
**And** kept messages get a monotonically increasing 64-bit `id` within an `epoch`, a random 64-bit value regenerated only when the store file is missing or unreadable; ids are never reused within an epoch
**And** an exact `(address, body, receivedAtMs)` already pending is skipped, and beyond 2000 messages the oldest are dropped and added to `dropped`

**Given** the mirror
**When** `setSenderKeys(keys)` replaces it
**Then** pending messages are never deleted, an empty mirror keeps nothing new, and a replacement that adds a key re-runs the Connect pass

**Given** `clearPending()`
**When** it is called
**Then** it empties the pending messages and resets `dropped` but keeps the seen-set and the `epoch`

*Connect and recovery*

**Given** the listener connects (access just granted, a rebind, or a toggle)
**When** `onListenerConnected` runs
**Then** `getActiveNotifications()` goes through the same path, and a process-wide `connected` flag is set (cleared in `onListenerDisconnected`)

**Given** `recoverListener()`
**When** it is called
**Then** it acts only when access is enabled, `connected` has been false for at least 10 s since process start, and no toggle ran in the last minute
**And** it disables then re-enables the listener component with `setComponentEnabledSetting(…, DONT_KILL_APP)` back to back in one synchronous method, with the enable in a `finally`; `requestRebind` is not used

*Channels*

**Given** `SmsChannel` (MethodChannel `budgetmane/sms`)
**When** Dart calls it
**Then** `fetchPending(afterId, limit)` returns `{epoch, messages, more, dropped}` with raw `{id, address, body, receivedAtMs}` where `id > afterId`, ordered by `id`, at most 500
**And** `ack(epoch, ids)` removes exactly those ids and `ackDropped(epoch, n)` subtracts `min(n, dropped)`; both are no-ops on a stale `epoch`
**And** `clearPending()`, `setSenderKeys(keys)` and `recoverListener()` behave as above
**And** `status()` returns `{listenerEnabled, listenerConnected, apiLevel, lowRam, hasDefaultSmsApp}`, with `listenerEnabled` from `NotificationManagerCompat.getEnabledListenerPackages`, `lowRam` from `ActivityManager.isLowRamDevice()` and `hasDefaultSmsApp` from `getDefaultSmsPackage() != null`
**And** `openAccessSettings()` tries `ACTION_NOTIFICATION_LISTENER_DETAIL_SETTINGS` (API 30+), then `ACTION_NOTIFICATION_LISTENER_SETTINGS`, then the app details page, each guarded against a missing activity; `openAppDetails()` opens app info
**And** `budgetmane/sms_events` emits a tick when a message is stored while an engine is attached, and every failure returns a channel error instead of crashing

**Given** the `budgetmane/platform` MethodChannel in `src/main/`
**When** Dart asks whether this build has SMS capture
**Then** it returns `BuildConfig.HAS_NOTIFY`, generated from the Gradle `notifyFlavors` list; there is no Dart list of flavors and no inference from a missing plugin

*Availability and settings navigation*

**Given** `classifySmsCapture(flavorHasNotify, status)` in `domain/parsing/rules/` and `smsCaptureAvailableProvider`
**When** they are read
**Then** the state is `unavailable` with a reason (`noNotifyFlavor`; `lowRamLegacy` when `lowRam` and `apiLevel ≤ 29`; `noDefaultSmsApp`), `available` when `listenerEnabled`, else `off`
**And** the provider is the only holder of the state and re-derives it on app resume, on return from Settings and after any channel error

**Given** `SmsImportNotifier` (created here)
**When** the app starts or resumes
**Then** it calls `recoverListener()`
**And** `openSmsCaptureSettings()` sets `notificationAccessAsked` and calls `openAccessSettings()`, and `openAppDetails()` opens app info; they are the only routes to Settings
**And** a temporary debug-only trigger (stripped from release builds) lets the developer call `openSmsCaptureSettings()` before Story 3.10 adds the UI

**Given** `AppSettings`
**When** this story lands
**Then** `lastScanAt`, `rescanAfterRestore`, `smsPermissionAsked` and `smsRationaleSeen` are removed, `notificationAccessAsked` (default false) is added, and a test shows stale keys in the `settings` table are ignored

*Build and manifest (AD-10)*

**Given** `build.gradle.kts`
**When** this story lands
**Then** `smsFlavors` is renamed `notifyFlavors`, `fdroid` is in it, flavors in it get the `src/notify/` source set and `HAS_NOTIFY = true`, and `androidx.core` is pinned to 1.18.0 with Gradle `strictly` (compileSdk 36)

**Given** every release manifest
**When** it is merged
**Then** it sets `android:allowBackup="false"`, `android:dataExtractionRules` and `android:fullBackupContent`, and those XML files carry explicit `<exclude>` rules for every domain in `<cloud-backup>`, `<device-transfer>` and `<cross-platform-transfer>`
**And** the `fdroid` release manifest declares the listener service guarded by `BIND_NOTIFICATION_LISTENER_SERVICE`, the `SMS_DELIVER` `<queries>` entry, and no SMS permission

**Given** `verify<Variant>Permissions`
**When** a release build runs
**Then** it fails when a merged release manifest contains `INTERNET` or any SMS permission (`READ_SMS`, `RECEIVE_SMS`, `SEND_SMS`, `RECEIVE_MMS`, `RECEIVE_WAP_PUSH`); lacks the platform-backup settings (it reads the referenced XML, not just the attribute); declares a `BIND_NOTIFICATION_LISTENER_SERVICE` service in a flavor outside `notifyFlavors`; or is in `notifyFlavors` and lacks the `SMS_DELIVER` `<queries>` entry
**And** `build.yml`'s mutation test proves each of those checks still fails the build
**And** the `deferred-work.md` Auto Backup item from Story 1.1 is closed

*Tests and gate*

**Given** the Kotlin JVM tests (no Robolectric)
**When** they run
**Then** they read `test/fixtures/sender_normalisation.yaml` and the Kotlin `normalizeSender` port agrees with every case, including near-miss negatives and title forms
**And** they cover extraction for a `MessagingStyle` notification, a null or self sender (skipped), a plain notification, a group summary (skipped), and a re-post with a changed `when` (same `receivedAtMs`, stored once)
**And** they cover `PendingStore`: id monotonicity, epoch regeneration on an unreadable file, stale-epoch `ack`/`ackDropped` no-ops, the 2000 cap and `dropped`, `clearPending` keeping the seen-set and epoch, and a mirror replacement that never deletes pending

**Given** this story touches `android/`
**When** it is marked done
**Then** `flutter analyze` (zero issues), `flutter test`, the Kotlin JVM tests and `flutter build apk --release --flavor fdroid` have passed locally

**And** a device test matrix covers an F-Droid-style install, a sideloaded install on Android 13+ (restricted-settings path), Google Messages and one OEM SMS app, the conversation open when the SMS arrives (missed, documented), and a reboot (listener reconnects, or `recoverListener()` rebinds it)
```

Rationale: every AD-9 Listener/Store/Channel/Availability/Flavor item, AD-10 platform backup and checks, AD-13 local gate, plus the device spike Shiva asked for.

#### Story 3.9: Import captured SMS (full replacement)

```
### Story 3.9: Import captured SMS

As a user,
I want bank SMS that arrive to land in BudgetMane on their own,
So that new spending shows up without typing.

**Requirements:** FR6, FR9, FR10, FR11; AD-9 (Mirror, Draining, Importing), AD-8 (`capturedAt`, Late SMS), AD-11 (`restoringProvider` guard); UX-DR25 (progress, result), UX-DR33 (importing), UX-DR41 (import announcement)
**Shared files:** `lib/state/sms/sms_import_notifier.dart` (adds draining), `lib/state/sms/sms_sender_mirror_provider.dart`, Home and Inbox pull-to-refresh, app lifecycle hook
**Depends on:** Stories 3.0, 3.3, 3.4, 3.5, 3.8
**Device story:** needs an Android 13+ test device or emulator.

**Acceptance Criteria:**

*Sender mirror*

**Given** `smsSenderMirrorProvider`, the only caller of `setSenderKeys`
**When** onboarding is done
**Then** it pushes the active `SenderRule` keys when `readSms` is on, else an empty set (Story 3.10 adds the during-onboarding rule)
**And** it pushes only from loaded data, never from a loading or error state, and pushes again on every later emission, including the first after the database provider is invalidated
**And** a test cold-starts with messages pending and asserts no empty push precedes the loaded push and the pending messages survive

*Draining*

**Given** `SmsImportNotifier.drain()`
**When** a drain is already running, or a call is guarded out while `restoringProvider` is true
**Then** no second drain starts, a rerun flag is set, and one more drain runs when the current drain or the restore ends
**And** the single-flight lock can be awaited and held by `BackupService` (Story 6.4)

**Given** a drain is triggered
**When** `readSms` is off, capture is not `available`, onboarding isn't done, or `restoringProvider` is true
**Then** it returns without calling the channel, and the guard is re-checked before each page

**Given** pending messages
**When** they are drained
**Then** each drain starts at `afterId = 0`, advances `afterId` to the last id of each page, and loops while `more`
**And** a message is dropped when its header ends in `-P`, its `senderKey` is invalid, or its `senderKey` is not an active `SenderRule` at drain time (the drain, not the mirror, is the authority)
**And** a parse that returns null or fails domain validation (`DomainError`) is unparsed
**And** the rest are stored by `importSms` with `origin = sms`, `occurredAt = receivedAtMs`, `capturedAt = min(receivedAtMs, now)`, `sourceHash = sha256(utf8("sms\n" + senderKey + "\n" + normalizeBody(body) + "\n" + receivedAtMs))` with `receivedAtMs` in base-10 ASCII, and `status = auto` when `autoAdd && confidence ≥ 0.9`, else `review`

**Given** a page
**When** it has been processed
**Then** `ack(epoch, ids)` acks only processed messages (inserted, claimed, already present by `sourceHash`, dropped or unparsed)
**And** a message whose repository write throws a `DataError` is failed: logged in debug builds, left un-acked and retried on the next drain
**And** a page with zero processed messages ends the drain without setting the rerun flag

**Given** a captured message
**When** it is imported
**Then** `importSms` applies Story 3.5's checks (`sourceHash`, then the unclaimed-paste claim in `id` order) and nothing more

**Given** the same message is captured again (a re-post, or still on screen at a rebind)
**When** it is drained
**Then** no duplicate row is created and no ignored row changes status

**Given** a debit received inside a period and drained after that period's grace window has ended
**When** the period is judged
**Then** it counts on its `capturedAt` (Story 3.0), so a late drain can't turn an overspent period into a survived one

*Triggers and UI*

**Given** app start (after the first mirror push; after `recoverOnLaunch` once Story 6.4 lands), app resume, an `sms_events` tick, or pull-to-refresh on Home or Inbox
**When** capture is `available`
**Then** a drain runs; a linear progress bar shows under the app bar while it runs longer than 300ms; when it imported something, a snackbar shows "4 added · 2 to review"; a pull-to-refresh with nothing new shows "Nothing new"
**And** TalkBack announces a non-empty result once as a sentence

**Given** `dropped` is greater than zero
**When** a drain returns it
**Then** a one-time snackbar says some messages were missed while the app was closed for a long time and can be pasted, and after it is shown `ackDropped(epoch, n)` is called with the count shown

**Given** notification access is revoked
**When** the channel returns an error
**Then** the drain stops, the progress bar clears, already-imported rows stay, and `smsCaptureAvailableProvider` re-derives `off`; the drainer never sets the state itself
```

Rationale: AD-9 Mirror (cold-start wipe fix), Draining, Importing hash/`capturedAt`; AD-8 Late SMS.

#### Story 3.10: SMS onboarding and settings

```
Section: Requirements
OLD: **Requirements:** FR36 (SMS step, auto-add), FR37 (auto-add, SMS capture); AD-3 (onboarding command), AD-9 (Flavors, `applyRegistry` in onboarding); UX-DR18, UX-DR33 (SMS capture off/restricted)
NEW: **Requirements:** FR36 (SMS step, auto-add), FR37 (auto-add, SMS capture); AD-3 (onboarding command), AD-9 (Mirror during onboarding, Clearing, Availability, Restricted settings, Draining triggers, `applyRegistry` in onboarding); UX-DR18, UX-DR33 (SMS capture off/restricted/unavailable)
     **Depends on:** Story 3.9

AC (SMS step) — append:
     **And** tapping "Turn on SMS capture" sets `readSms` in the onboarding draft; from then until the onboarding command commits or onboarding is abandoned, whatever step is showing, `smsSenderMirrorProvider` pushes the registry-derived keys, and otherwise an empty set, so SMS arriving during onboarding are buffered

AC (flavor without src/notify) — replace:
OLD: **Given** a flavor without `src/notify/` / **When** onboarding runs / **Then** the SMS step is not registered, and Inbox explains that this build imports by paste only
NEW: **Given** capture is `unavailable`
     **When** onboarding, Inbox or Settings renders
     **Then** for `noNotifyFlavor` (from `budgetmane/platform`) the SMS step is not registered and Inbox explains that this build imports by paste only; for `lowRamLegacy` or `noDefaultSmsApp` the SMS step and Inbox card explain that reason in one sentence and offer paste

AC (onboarding commit) — replace:
OLD: **Then** the settings writes (`readSms`, `autoAdd`) and `SenderRepository.applyRegistry()` run in the same `db.transaction`, then the sender keys are pushed
     **And** if capture is available, a drain runs; …
NEW: **Then** the settings writes (`readSms`, `autoAdd`, `onboardingDone`) and `SenderRepository.applyRegistry()` run in the same `db.transaction`; the command never calls the channel, and `smsSenderMirrorProvider` switches from the draft keys to the active rules on the next emission
     **And** if capture is `available`, the commit triggers a drain; when it imported anything (messages buffered during onboarding or still on screen), its result ("3 added · 1 to review") is shown before Home, and otherwise Home opens with "New bank SMS will land here as they arrive."

AC (Settings toggle) — replace the "turning SMS capture off" line:
OLD: **And** turning SMS capture off stops imports (the listener keeps buffering only while access stays on; the row explains how to revoke access in Settings)
NEW: **And** turning SMS capture off is a settings command that writes `readSms = false` and calls `SmsChannel.clearPending()` (its only caller); the mirror then pushes an empty set, so nothing new is buffered, and the row explains how to revoke notification access in Settings
     **And** turning it back on never re-imports cleared messages
```

Rationale: AD-9 onboarding draft mirror, clearing rule, unavailable reasons, commit trigger.

### 4.2 Stories: `epics/epic-6-backup-restore-distribution.md`, Story 6.4

```
Section: Requirements
OLD: **Requirements:** FR35; AD-11 (Import), AD-8 (unlock exception), AD-9 (`applyRegistry` after import); …
NEW: **Requirements:** FR35; AD-11 (Validation, Ownership, Import, Rollback, Startup recovery), AD-8 (unlock exception), AD-9 (`applyRegistry` after import, drain lock, mirror re-push); …
**Depends on:** Story 4.4 (evaluator pause/resume), Story 3.9 (drain lock, `smsSenderMirrorProvider`)

AC (malformed zip) — append to the "And this includes" line: … a `PRAGMA user_version` different from the manifest `schemaVersion`, …

AC (restore steps) — replace the numbered list:
1. `BackupService` sets `restoringProvider` (which drains and the celebration queue check), waits for `SmsImportNotifier`'s single-flight lock and holds it until the restore ends, and pauses `AwardEvaluator`.
2. `VACUUM INTO <appdir>/restore-backup.sqlite.tmp`, fsync, rename it to `restore-backup.sqlite`, and only then write the `restore-in-progress` marker.
3. Close the database.
4. Delete the `-wal`, `-shm` and `-journal` files beside the database, and swap the validated file in by atomic rename.
5. Open and migrate.
6. Using only the capture state read in step 1 and no channel call: set `readSms` to false unless capture was `available`, reset `notificationAccessAsked`, and run `SenderRepository.applyRegistry()`. `PendingStore` is left alone.
7. Invalidate the database provider and its dependents (`smsSenderMirrorProvider` then re-pushes the restored keys); `BackupService`, `restoringProvider`, the drain lock and `AwardEvaluator` are never disposed.
8. Resume the evaluator (it runs once).
9. Delete the marker, then `restore-backup.sqlite`; release the drain lock, clear `restoringProvider`, and call `drain()` once.

AC (failure) — replace:
**Given** a failure during restore
**When** it is caught
**Then** in steps 1–3 the database is untouched: any copy and marker are deleted, the database is reopened if closed, the evaluator resumes, the lock is released and the flag cleared
**And** in steps 4–6 the database is closed, the `-wal`/`-shm`/`-journal` files deleted, `restore-backup.sqlite` put back, reopened and invalidated as in step 7, the evaluator resumed, the marker then the copy deleted, the lock released and the flag cleared; if putting it back fails, the copy and marker are kept and the error tells the user to restart so startup recovery can retry
**And** a failure in steps 7–9 never undoes the restore
**And** a localized error is shown in every case

AC (startup recovery) — replace:
**Given** the app was killed or lost power during a restore
**When** `BackupService.recoverOnLaunch()` runs before the database opens and finds the marker
**Then** when `restore-backup.sqlite` passes `integrity_check`, it deletes the `-wal`/`-shm`/`-journal` files, puts the copy back, deletes the marker then the copy, and shows a localized notice that the restore didn't finish
**And** when the copy is missing or corrupt, it keeps the current database and deletes the marker and any copy
**And** a test kills the restore between the swap and the migration and asserts the original data is intact on the next launch
```

Rationale: AD-11 as finalized in update3 (no channel call in step 6, drain lock, WAL cleanup, rollback split, recovery check).

### 4.3 `epics.md` (summaries)

| Line | OLD | NEW |
| --- | --- | --- |
| 132 (AD-8) | "…`Transaction.createdAt` and `origin` (`manual \| sms \| paste`) immutable. …" | "…`Transaction.createdAt`, `origin` (`manual \| sms \| paste`) and `capturedAt` (receivedAtMs for `sms`, else null; Story 3.0) immutable. Game time = `capturedAt ?? createdAt`; a period is judged only once `now ≥ end + 3 days` (pending until then) and only on transactions whose game time is before then. …" |
| 143 (listener) | "loose sender match against a mirrored `senderKey` set, raw … into `PendingStore` (max 2000, `noBackupFilesDir`); `SmsChannel` … `fetchPending` / `ack` / `setSenderKeys` / `status` / `openAccessSettings` …" | "exact match of the Kotlin `normalizeSender` port against a persisted `senderKey` mirror (pushed by `smsSenderMirrorProvider` from loaded data only; replacing it never deletes pending); first-seen `receivedAtMs` reused on re-posts, 500-entry seen-set; `<queries>` `SMS_DELIVER`; one locked process-wide `PendingStore` (max 2000, `noBackupFilesDir`, `epoch` + monotonic ids); `SmsChannel` `fetchPending(afterId, limit)` / `ack(epoch, ids)` / `ackDropped` / `clearPending` / `setSenderKeys` / `recoverListener` (component toggle) / `status` / `openAccessSettings` / `openAppDetails`, EventChannel `budgetmane/sms_events`; no parsing." |
| 147 (drain) | "…triggers are resume, live tick, pull-to-refresh and onboarding." | "…drops `-P`, invalid and inactive senders (drain is the authority); failed only on `DataError`; zero-processed page ends the drain; guard re-checked per page; triggers are app start, resume, live tick, pull-to-refresh, onboarding commit and restore end." |
| 148 (hashes) | "captured: `sha256(address\nbody\nreceivedAtMs)`; paste: `sha256("paste\n" + trimmedUppercasedRawSender + "\n" + body)`" | "captured: `sha256("sms\n" + senderKey + "\n" + normalizeBody(body) + "\n" + receivedAtMs)` with `capturedAt = min(receivedAtMs, createdAt)`; paste: `sha256("paste\n" + trimmedUppercasedRawSender + "\n" + normalizeBody(body))`; `normalizeBody` trims, normalises line endings and collapses whitespace" ; claim also sets `capturedAt` when null |
| 149 (flavors) | "`smsCaptureAvailableProvider` (`unavailable \| available \| off`) from `appFlavor` and listener state" | "`smsCaptureAvailableProvider` (`unavailable` with reason `noNotifyFlavor \| lowRamLegacy \| noDefaultSmsApp`, `available`, `off`) from `classifySmsCapture(flavorHasNotify, status)`; `flavorHasNotify` = `BuildConfig.HAS_NOTIFY` via `budgetmane/platform`" |
| 153 (export) | `budgetmane-backup-<yyyyMMdd-HHmm>.zip` | `budgetmane-backup-<yyyyMMdd-HHmmss>.zip` (local time; `exportedAt` UTC) |
| 154 (import) | old 7-step list | "Import (AD-11 steps 1–9): set `restoringProvider` and hold the drain lock, pause evaluator → `VACUUM INTO` tmp + fsync + rename copy, then marker → close → delete WAL/SHM/journal, atomic swap → open and migrate → reconcile `readSms` from the step-1 capture state, reset `notificationAccessAsked`, `applyRegistry()` (no channel call) → invalidate DB provider and dependents (mirror re-pushes) → resume evaluator → delete marker then copy, release lock, clear flag, `drain()`. Rollback split by step range; `recoverOnLaunch` restores only a copy passing `integrity_check`. Port GymMane's backup code to newer file_picker / share_plus APIs rather than copying." |
| 158 (CI jobs) | "manifest checks (fail on `INTERNET` or any SMS permission … or a notification-listener service in a flavor not opted into `src/notify/`)" | add "…, missing `allowBackup=false`/`dataExtractionRules`/`fullBackupContent` excludes, or a notify flavor without the `SMS_DELIVER` `<queries>`); on demand only, with the local gate (analyze, test, Kotlin JVM tests and an `fdroid` release build for `android/` stories)" |
| 205 (UX-DR19) | "pull to refresh scans." | "pull to refresh imports captured SMS." |
| 206 (UX-DR20) | "\"Ignored. It won't come back on the next scan.\"" | "\"Ignored. It won't come back.\"" |
| 293 (coverage) | "33 (review empty, scanning, SMS unavailable/restricted) … 40–41 (review rows, badge, scan announcement)" | "33 (review empty, importing, SMS capture off/restricted/unavailable) … 40–41 (review rows, badge, import announcement)" |
| Epic 3 summary | "imports transactions from the SMS inbox (fdroid flavor)" | "imports transactions captured from bank SMS notifications (fdroid flavor, no SMS permission)"; Notes add: "Story 3.0 adds `Transaction.capturedAt` (schema v2) and game time before Stories 3.5 and 3.9." |

### 4.4 Other artifacts

```
specs/spec-budgetmane/game-catalog.md:43
OLD: | `first-sms` | ≥ 1 counted transaction with `isImported` (from the SMS inbox or a paste) |
NEW: | `first-sms` | ≥ 1 counted transaction with `isImported` (captured from a bank SMS notification or pasted) |
(award id and threshold unchanged; wording only)

epics/epic-4-level-up.md:59
OLD: …including ones auto-added by a scan
NEW: …including ones auto-added by an SMS import

implementation-artifacts/sprint-status.yaml
ADD before 3-1: 3-0-captured-time-and-game-time: backlog
```

### 4.5 Code (no planning edit; built by stories)

- `lib/domain/game/rules/terms.dart`, `period_status.dart`: Story 3.0 (game time, "pending" wording).
- `AppSettings`, `build.gradle.kts`, Android manifests and XML: Story 3.8.

## 5. Implementation Handoff

**Scope: Moderate.** Backlog changes (new Story 3.0, four rewritten stories, Story 6.4) plus summary edits; no spine or PRD change.

| Recipient | Responsibility |
| --- | --- |
| Correct-course (this run) | Apply 4.1–4.4 to the planning files and `sprint-status.yaml` once approved |
| Developer (`bmad-build`) | Build Story 3.8 first (spike → shared vector → listener/store/channels → availability → Gradle/manifest → tests); then 3.0 and 3.1–3.7, 3.9, 3.10 |
| Shiva | Provide the device(s) for the spike; decide on any AD-9 correct-course the spike raises |

**Success criteria**

- No statement in Stories 3.0, 3.5, 3.8, 3.9, 3.10, 6.4 or the edited summaries contradicts the spine.
- The memlog's last open question ("Stories behind the spine after update3") is fully covered by an edit or a story AC.
- Story 3.8 done: spike notes recorded, shared vector seeded, Kotlin JVM tests and `fdroid` release build pass, AD-10 mutation test proves every check.
- Story 3.0 done: schema v2 migration test passes; `terms.dart` uses `gameTime`; late-SMS and back-dated tests pass.

## Addendum (2026-10-21): Story 3.8 spike finding

**Trigger.** Story 3.8's emulator spike (API 36, Google Messages; `docs/spikes/notification-listener.md`, Finding 1) showed that the `<queries>` entry for the `SMS_DELIVER` intent does not make the default SMS app visible: `Telephony.Sms.getDefaultSmsPackage()` returned null and `AppsFilter` logged the interaction as `BLOCKED`, so every notification was discarded. A query for `SENDTO` with the `smsto` data scheme (an activity every default SMS app must declare) made it visible, and capture worked.

**Decision (Shiva, 2026-10-21).** Amend AD-9 (Listener filter) and AD-10 (Enforcement) to require the `SENDTO smsto` `<queries>` entry instead of `SMS_DELIVER`.

**Applied to:** `ARCHITECTURE-SPINE.md` (AD-9 Filter, AD-10 Enforcement), `.memlog.md`, Story 3.8 ACs in `epics/epic-3-import-from-bank-sms.md`, `epics.md` (AD-9 and CI summaries), `epic-3-context.md`, and the Story 3.8 spec. The `<queries>` wording earlier in this proposal is superseded by this addendum.
