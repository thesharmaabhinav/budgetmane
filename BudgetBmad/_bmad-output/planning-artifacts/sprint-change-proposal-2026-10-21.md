---
type: sprint-change-proposal
date: '2026-10-21'
project: BudgetMane
trigger: 'Strategic pivot: drop READ_SMS, capture bank SMS through the Notification Listener API'
scope: Moderate
mode: Batch
status: approved
approved: '2026-10-21'
applied: '2026-10-21'
---

# Sprint Change Proposal: Notification listener replaces READ_SMS

## 1. Issue Summary

**Problem.** Epic 3 reads the SMS inbox with `READ_SMS`. `READ_SMS` is a restricted permission under Google Play policy, which blocks the post-v1 `play` flavor or forces a declaration that is likely to be rejected. It also gives the app every message in the inbox (personal chats, OTPs), which conflicts with BudgetMane's privacy promise. Shiva has decided to drop `READ_SMS` and capture bank SMS from the notifications that the default SMS app posts, through `NotificationListenerService`.

**Discovery.** This is a product decision made on 2026-10-21, before any Epic 3 story started (all 12 are `backlog`). Epic 2 is done apart from the conditional Story 2.12, which is not tracked.

**Decisions taken (2026-10-21)**

| Question | Decision |
| --- | --- |
| Reason | Store / policy risk, and privacy / user trust |
| History | Forward-only. On grant, bank SMS notifications still on screen are imported; older messages are pasted. No 90-day import. |
| Capture scope | Only notifications from the default SMS app whose sender matches an active sender rule. Bank and UPI app pushes are out of scope. |

**What the notification listener changes technically**

- **No history.** The listener sees only notifications posted while it is bound, plus `getActiveNotifications()` (notifications still on screen). CAP-2's "first scan covers 90 days" can't be met.
- **Push, not pull.** Android calls the listener in the background, often without a Flutter engine. Kotlin must buffer raw messages until Dart drains them, so Dart can still own all parsing (AD-9).
- **No runtime permission.** Notification access is a special access the user turns on in system Settings. The `denied`, `permanentlyDenied` and rationale states go away.
- **Restricted settings still apply.** Android 13+ treats notification access as a restricted setting for apps sideloaded through a non-session installer. The "Allow restricted settings" guidance stays.
- **New failure modes.**
  - A message is missed when the SMS app posts no notification (for example, the user has that conversation open).
  - A message is missed when the listener is unbound (some OEM battery managers do this).
  - Android 15+ can redact OTP-bearing notifications for untrusted listeners.
  - Paste covers all three cases.
- **Bonus.** RCS messages shown by Google Messages also post notifications, so RCS bank alerts are captured when their sender normalises to a valid `senderKey`.

## 2. Impact Analysis

### Checklist summary

| Item | Status | Finding |
| --- | --- | --- |
| 1.1 Trigger | [x] | No triggering story. Strategic pivot before Epic 3 started. |
| 1.2 Problem type | [x] | Strategic pivot (policy and privacy) |
| 1.3 Evidence | [x] | `READ_SMS` is in Play's restricted SMS/Call Log group; the spine's Deferred table already marks a `play` flavor as needing approval for `READ_SMS`. |
| 2.1 Current epic | [x] | Epic 3 is still completable. 3.8–3.10 are rewritten; 3.1, 3.5, 3.6, 3.7 and 3.11 get small edits. |
| 2.2 Epic-level changes | [x] | Epic 3's intro and FR coverage change. No epics are added or removed. |
| 2.3 Remaining epics | [x] | Epic 5 (5.1 empty state) and Epic 6 (6.4, 6.5, 6.6) change. Epic 4 (`first-sms`, `isImported`) is unaffected. |
| 2.4 Obsolete or new epics | [N/A] | None |
| 2.5 Order | [x] | Unchanged. The device stories are still 3.8–3.10, and the flex rule still applies. |
| 3.1 PRD (SPEC) | [!] | CAP-2, CAP-11, Constraints, Assumptions, Success signal |
| 3.2 Architecture | [!] | AD-9 is mostly rewritten; AD-10, AD-11, AD-13, Settings convention, Stack, Structural Seed and Deferred get small edits. |
| 3.3 UX | [!] | Onboarding SMS step, Inbox app bar, status cards, Home empty state, Flow 1, UX-DR18/25/33/41 |
| 3.4 Other | [!] | Already-merged code (`AppSettings`, `build.gradle.kts`, `android/app/src/sms/`), `epics.md`, `sprint-status.yaml` |
| 4.1 Direct adjustment | Viable | Effort Medium, risk Medium |
| 4.2 Rollback | Not viable | Nothing to roll back |
| 4.3 MVP review | Viable (partial) | Redefines CAP-2 success; the history import is dropped by decision |
| 4.4 Selected | [x] | Hybrid: direct adjustment plus the CAP-2 redefinition already approved |

### Epic and story impact

| Story | Change |
| --- | --- |
| 3.1 Sender normalization | Wording only: "an inbox scan ignores the message" → "a captured message is ignored". |
| 3.2, 3.3, 3.4, 3.12 | None |
| 3.5 Paste an SMS | "inbox message" → "captured message"; the post-restore exception is removed. |
| 3.6 Review queue | Snackbar text loses "on the next scan". Empty state loses "Read new SMS". |
| 3.7 Senders screen | The post-add backfill hook is replaced by a "captures start now; paste older ones" note. |
| **3.8** | **Rewritten:** "SMS notification listener and flavor" (Kotlin listener, pending store, channel, availability) |
| **3.9** | **Rewritten:** "Import captured SMS" (drain and ack, live capture while open, triggers) |
| **3.10** | **Rewritten:** notification-access onboarding and settings, with no 90-day scan |
| 3.11 Integration | "a scan on app resume" → "a drain (resume or live capture)" |
| 5.1 | The empty-state SMS action shows only when capture is off. |
| 6.4 Restore | Step 6 no longer clears `lastScanAt` or sets `rescanAfterRestore`; there is no post-restore rescan. |
| 6.5 Restore from onboarding | The "Allow SMS" card becomes "Turn on SMS capture". |
| 6.6 v1.0.0 release | The success-signal scenario uses live capture and a paste, not 90 days of history. |
| Epic 1 (done) | Unchanged as a record of what was built. Story 3.8 takes over the guard and settings changes. |

### Artifacts

| Artifact | Impact |
| --- | --- |
| `specs/spec-budgetmane/SPEC.md` | CAP-2 intent and success; CAP-11 wording; Constraints bullet 2; Assumptions (iOS bullet wording); Success signal |
| `ARCHITECTURE-SPINE.md` | AD-9 (Kotlin channel, Scanning, Importing content match case 3, Flavors and availability); AD-10 CI; AD-11 step 6; AD-13 Jobs; Settings convention; Stack; Platform row; diagrams; Deferred rows |
| `EXPERIENCE.md` / `DESIGN.md` | Onboarding row, Inbox row, Read new SMS component, state rows, pull to refresh, Flow 1 and Flow 2, review-card app bar note |
| Mockups (`key-inbox.html`, `key-home.html`) | They show "Read new SMS". They aren't edited; a note in `EXPERIENCE.md` says the text wins. |
| `epics.md` | FR6, FR9, FR11, FR36, FR37, NFR4; AD-9, AD-10/13 and AD-11 summaries; UX-DR18, UX-DR25, UX-DR33, UX-DR41; FR coverage map |
| `sprint-status.yaml` | Slugs for 3-8 and 3-9 renamed. Story count unchanged (55). |

### Technical impact on code that already exists

| File | Change | Owner |
| --- | --- | --- |
| `lib/domain/settings/model/app_settings.dart` | Remove `lastScanAt`, `rescanAfterRestore`, `smsPermissionAsked` and `smsRationaleSeen`; add `notificationAccessAsked` (default false). Stale keys left in the `settings` table are ignored (test). There is no drift migration because no table changes. | Story 3.8 |
| `android/app/build.gradle.kts` | Rename `smsFlavors` → `notifyFlavors`. The SMS permission family fails **every** release manifest. A `<service>` guarded by `BIND_NOTIFICATION_LISTENER_SERVICE` fails a flavor not in `notifyFlavors`. | Story 3.8 |
| `android/app/src/sms/.gitkeep` | Move to `android/app/src/notify/.gitkeep`. **The agent policy blocks deletions, so Shiva runs `git mv android/app/src/sms android/app/src/notify`.** | Shiva, before Story 3.8 |
| `lib/state/registries/onboarding_step_registry.dart`, `lib/ui/shell/registrations.dart` | Comments only ("SMS" step stays; slot unchanged) | None needed |
| `transactions.origin` (`sms`), `sender_rules` | Unchanged. A captured message is still an SMS. | None |

## 3. Recommended Approach

**Direct adjustment, plus the approved redefinition of CAP-2's history.**

The new pipeline:

```mermaid
flowchart LR
  smsapp[Default SMS app posts notification] --> nls[BankSmsListener Kotlin: filter by package + senderKeys, raw only]
  nls --> store[(Pending store, noBackupFilesDir)]
  nls -. tick while engine attached .-> ev[EventChannel budgetmane/sms_events]
  store --> ch[SmsChannel: fetchPending / ack]
  ev --> drain[SmsImportNotifier.drain]
  ch --> drain
  parse[domain parseSms] --> drain
  drain --> repo[TransactionRepository.importSms]
  paste[Paste SMS] --> repo
```

**Why this design**

- Dart still owns normalisation, parsing and dedupe, so AD-9's core purpose holds.
- Two-phase `fetchPending` then `ack` replaces `lastScanAt`. A message is removed from the pending store only after `importSms` processed it, so a crash or failed write retries the message without a time window.
- Kotlin keeps only messages from the default SMS app whose address loosely matches an active `senderKey`. No other notification content is stored or logged, which serves the privacy goal.
- `sourceHash` keeps its formula. For a `MessagingStyle` message, `receivedAtMs` is the message's own timestamp, which is stable across re-posts, so the same message seen again dedupes. The plain-notification fallback dedupes in Kotlin by `(sbn.key, address, body)`.
- The post-restore rescan disappears. After a restore there is no inbox to rescan; pending messages dedupe by `sourceHash`.

| | |
| --- | --- |
| Effort | Medium. Document edits now; Stories 3.8–3.10 are no larger than before (the paging, window and restricted inference are removed; the pending store and listener are added). |
| Risk | Medium. Device behaviour varies (OEM listener killing, how the SMS app titles its notifications). Paste is the fallback, and the 3.8 device matrix covers it. |
| Timeline | No change to epic order. Epic 3 can start as soon as Epic 2 closes. |
| Rejected | Keep `READ_SMS` for a one-time backfill (undoes the decision). Capture UPI and bank app pushes (new parser family, larger scope; revisit post-v1). Infer a `restricted` state (Android gives no reliable signal for notification access; guidance is shown instead after the user has visited Settings once). |

## 4. Detailed Change Proposals

### 4.1 SPEC (`specs/spec-budgetmane/SPEC.md`)

**CAP-2**

OLD:

```
- **CAP-2**
  - **intent:** On builds with SMS access, the user can import transactions from the SMS of any Indian bank, read from chosen senders. High-confidence parses are added automatically, and the rest wait for review.
  - **success:** Default sender rules are seeded for every covered bank. For a fixture set of real debit and credit SMS per covered bank, each message parses to the correct amount and direction. The first scan covers 90 days. Parses at confidence ≥ 0.9 land as counted only when auto-add is on, and all others land in review. Rescanning the same inbox creates no duplicates, and a deleted import never reappears. Scans run at onboarding, on app resume and on "Read new SMS".
```

NEW:

```
- **CAP-2**
  - **intent:** On builds with SMS capture, the user can import transactions from the bank SMS of any Indian bank as they arrive, captured from the default SMS app's notifications for chosen senders. The app never reads the SMS inbox. High-confidence parses are added automatically, and the rest wait for review.
  - **success:** Default sender rules are seeded for every covered bank. For a fixture set of real debit and credit SMS per covered bank, each message parses to the correct amount and direction. Capture starts when the user turns on notification access, and matching notifications still on screen at that moment are imported. Messages captured while the app is closed are imported on the next resume; while the app is open they land within seconds. Parses at confidence ≥ 0.9 land as counted only when auto-add is on, and all others land in review. Capturing the same message again creates no duplicate, and a deleted import never reappears. Older messages are imported by paste (CAP-3).
```

**CAP-11 intent:** "auto-add, SMS reading and theme" → "auto-add, SMS capture and theme".

**Constraints, bullet 2**

OLD: `v1 is distributed only through F-Droid (reproducible builds) and GitHub Releases APKs, both with SMS inbox reading. Paste SMS works in every build.`

NEW: `v1 is distributed only through F-Droid (reproducible builds) and GitHub Releases APKs, both with SMS capture through notification access. No build declares READ_SMS or any other SMS permission. Paste SMS works in every build.`

**Assumptions,** iOS bullet: "SMS import is Android-specific" → "SMS capture is Android-specific".

**Assumptions, new bullet:** `- Bank SMS are captured from the notification the default SMS app posts. A message that posts no notification (conversation open, notifications blocked, listener unbound by the OEM) is missed and can be pasted.`

**Success signal**

OLD: `On a fresh fdroid release install with no network permission, a user imports 90 days of bank SMS, reviews the uncertain ones, and sets a budget. ...`

NEW: `On a fresh fdroid release install with no network or SMS permission, a user turns on SMS capture, sees new bank SMS land automatically or in review, pastes an older one, and sets a budget. ...` (rest unchanged)

### 4.2 Architecture spine (`ARCHITECTURE-SPINE.md`)

**Frontmatter:** `updated: '2026-10-21'`.

**Layer table, Platform row**

OLD: `| Platform | android/app/src/sms/kotlin/ | SmsChannel (raw inbox read) | Android SDK |`

NEW: `| Platform | android/app/src/notify/kotlin/ | BankSmsListener (NotificationListenerService), PendingStore, SmsChannel (raw only) | Android SDK, androidx.core |`

**Layer diagram:** `data --> sms[[Kotlin SmsChannel]]` → `data --> sms[[Kotlin SmsChannel + BankSmsListener]]`.

**AD-9 header**

- Title: `### AD-9: SMS capture and paste ingestion pipeline`
- Binds: `SMS listener, paste SMS, parser, sender rules, import, review queue, flavors`
- Prevents: `parsing or normalisation split between Kotlin and Dart; duplicate or resurrected imports; import logic in three places; SMS permissions or notification access leaking into builds that must not have them; the app storing notifications it has no use for.`

**AD-9 Normalisation:** "A message whose `senderKey` is invalid (for example a phone number) is ignored" stays as is (it applies to captured messages).

**AD-9, replace the `Kotlin channel` bullet and its four sub-bullets with:**

```
  - **Listener:** `BankSmsListener` (a `NotificationListenerService` declared with `android:permission="android.permission.BIND_NOTIFICATION_LISTENER_SERVICE"`) runs in the background without a Flutter engine.
    - **Filter:** it accepts a notification only when its package is `Telephony.Sms.getDefaultSmsPackage()` (read on every post) and it isn't a group summary. Everything else is discarded unread and never logged.
    - **Fields:** from `NotificationCompat.MessagingStyle`, each message gives `address` (the sender person's name), `body` (its text) and `receivedAtMs` (its own timestamp, stable across re-posts). Without a messaging style, `address` is `EXTRA_TITLE`, `body` is `EXTRA_BIG_TEXT` or else `EXTRA_TEXT`, and `receivedAtMs` is `postTime`; the listener then skips a `(sbn.key, address, body)` it has seen in its last 500 entries.
    - **Match:** it keeps a message only when `address` loosely matches (prefix and suffix stripped per the shared vector) a `senderKey` in its mirror. It skips bodies over 4000 characters. It does no parsing and no `-P` filtering.
    - **Mirror:** the active `senderKey` set is a copy that `SmsImportNotifier` pushes with `setSenderKeys` whenever `sender_rules` changes. It is not game state (AD-2), and `SenderRepository` remains the only writer of `sender_rules`.
    - **Store:** kept messages are appended to `PendingStore` (a file in `noBackupFilesDir`, written atomically) with a monotonically increasing 64-bit `id`, skipping an exact `(address, body, receivedAtMs)` already pending. It holds at most 2000 messages and drops the oldest beyond that, counting them in `dropped`.
    - **Connect:** `onListenerConnected` runs the same path over `getActiveNotifications()`, which imports what is still on screen at grant time and after a rebind. On app start, when access is enabled, the app calls `requestRebind` so an OEM-killed listener comes back.
  - **Kotlin channel:** `SmsChannel` (MethodChannel `budgetmane/sms`) exposes `fetchPending(limit)` → `{messages, more, dropped}` (raw `{id, address, body, receivedAtMs}` ordered by `id`, at most 500), `ack(ids)`, `setSenderKeys(keys)`, `status()` → `{listenerEnabled, apiLevel}`, `openAccessSettings()` (`ACTION_NOTIFICATION_LISTENER_DETAIL_SETTINGS` on API 30+, else `ACTION_NOTIFICATION_LISTENER_SETTINGS`) and `openAppDetails()`. An EventChannel `budgetmane/sms_events` emits a tick whenever the listener stores a message while an engine is attached. Channel failures return as errors, never crashes.
```

**AD-9, replace the `Scanning` bullet and its eleven sub-bullets with:**

```
  - **Draining:** only `SmsImportNotifier.drain()` imports captured messages. It owns the single-flight lock and the ack.
    - **Guard:** it returns without calling the channel when `readSms` is off, capture is not `available`, onboarding isn't done, or `restoringProvider` is true (AD-11). A drain already running when a restore starts is waited for, not interrupted (AD-11 step 1).
    - **Single-flight:** a call made while a drain runs sets a rerun flag, and the drain runs once more when it ends, so a tick is never lost.
    - **Paging:** it loops while `more`.
    - **Outcomes:** a message is *processed* when it is inserted, claimed, already present by `sourceHash`, dropped (`-P` header or invalid `senderKey`) or unparsed. It is *failed* only when the repository write throws.
    - **Ack:** after each page it acks the ids of processed messages only. A failed message stays pending and is retried on the next drain. There is no `lastScanAt` and no time window.
    - **Triggers:** app resume, an `sms_events` tick, pull-to-refresh on Home and Inbox, and onboarding once capture becomes available.
    - **Revocation:** a channel error stops the drain and keeps rows already imported. The drainer never sets the availability state; `smsCaptureAvailableProvider` re-derives it.
```

**AD-9 Importing**

- `Inbox messages (origin = sms) hash ...` → `Captured messages (origin = sms) hash ...` (formula unchanged).
- Body normalisation: "the inbox hash uses the raw body" → "the captured-message hash uses the raw body".
- Content match: "applies only in three cases" → "applies only in two cases"; case 2 "An inbox message against an unclaimed paste row" → "A captured message against an unclaimed paste row"; **delete case 3**; "A match in case 2 or 3 claims the row by replacing only its `sourceHash` with the inbox message's" → "A match in case 2 claims the row by replacing only its `sourceHash` with the captured message's"; "Messages are paired in `(receivedAtMs, id)` order" stays; "Between inbox messages" → "Between captured messages".

**AD-9, replace the `Flavors` bullet, its five state sub-bullets and the following `requestSmsPermission` paragraph with:**

```
  - **Flavors:** the listener service, its manifest entry and `SmsChannel` live in a shared `src/notify/` source set that a flavor opts into. v1 declares only `fdroid`, which opts in. No flavor ever declares `READ_SMS`, `RECEIVE_SMS` or another SMS permission. Dart reads availability only from `smsCaptureAvailableProvider`, the only holder of the state, computed by one pure `classifySmsCapture(flavorHasNotify, listenerEnabled)` in `domain/parsing/rules/`. It is re-derived on app resume, on return from Settings and after any channel error.
    - `unavailable`: the flavor has no `src/notify/`.
    - `available`: notification access is enabled for BudgetMane.
    - `off`: not enabled. The UI offers "Turn on SMS capture", which opens the access settings.

    Only `openSmsCaptureSettings()` sends the user to Settings, and only `SmsImportNotifier` exposes it. It sets `AppSettings.notificationAccessAsked`. Android 13+ treats notification access as a restricted setting for some sideloaded installs and gives no API to detect it, so when the API level is ≥ 33 and `notificationAccessAsked` is true while the state is still `off`, the UI also shows the localized "Allow restricted settings" steps with "Open app settings" (`openAppDetails()`). Paste SMS is always available in every flavor.
```

**AD-10 CI**

OLD: `CI fails the build when a merged release manifest contains INTERNET, or when READ_SMS appears in a flavor that has not opted into src/sms/ (AD-13).`

NEW: `CI fails the build when a merged release manifest contains INTERNET or any SMS permission (READ_SMS, RECEIVE_SMS, SEND_SMS, RECEIVE_MMS, RECEIVE_WAP_PUSH), or declares a service guarded by BIND_NOTIFICATION_LISTENER_SERVICE in a flavor that has not opted into src/notify/ (AD-13).`

**AD-11 import**

- Step 1: "set `restoringProvider`, which scans (AD-9) and the celebration queue check; wait for `SmsImportNotifier`'s single-flight lock" → "set `restoringProvider`, which drains (AD-9) and the celebration queue check; wait for `SmsImportNotifier`'s single-flight lock".
- Step 6 OLD: `reconcile readSms with the actual permission and flavor, reset smsPermissionAsked and smsRationaleSeen, clear lastScanAt, set rescanAfterRestore, and run SenderRepository.applyRegistry() (AD-9)`
- Step 6 NEW: `reconcile readSms with the actual notification access and flavor, reset notificationAccessAsked, run SenderRepository.applyRegistry(), and push the restored sender keys with setSenderKeys (AD-9). PendingStore is left alone; its messages dedupe by sourceHash on the next drain.`
- Step 7: "the scan lock" → "the drain lock"; step 9: "release the scan lock" → "release the drain lock". Rollback bullets: "release the lock" stays.

**AD-13 Jobs:** "the Kotlin JVM test" → "the Kotlin JVM test (loose matching and notification field extraction)".

**Settings convention**

OLD: `... readSms (default false), lastScanAt (nullable), rescanAfterRestore (default false), smsPermissionAsked (default false), smsRationaleSeen (default false), onboardingDone ...`

NEW: `... readSms (default false: import captured bank SMS), notificationAccessAsked (default false), onboardingDone ...` and append: `Keys no longer in AppSettings are ignored when read.`

**Stack:** `| Kotlin (SmsChannel) | ... |` → `| Kotlin (BankSmsListener, SmsChannel) | as bundled by the Flutter 3.47.7 template; androidx.core for NotificationCompat |`.

**Structural Seed flowchart:** replace the first two lines with

```
  smsapp[(Default SMS app notifications)] --> nls[BankSmsListener Kotlin: raw only] --> pend[(PendingStore)]
  pend --> ch[SmsChannel] --> scan[SmsImportNotifier.drain]
```

**Tree**

- `data/ # ... repositories/, sms/, backup/` (unchanged)
- `android/app/src/sms/ # SmsChannel + READ_SMS manifest; opted into by flavors` → `android/app/src/notify/ # BankSmsListener, PendingStore, SmsChannel + listener service manifest; opted into by flavors`
- `android/app/src/fdroid/ # the only v1 flavor overlay (includes sms)` → `(includes notify)`

**Environments:** "which includes SMS" → "which includes SMS capture".

**Deferred table**

- Delete the row `Android 17 OTP filtering` (it was about the SMS provider).
- `RCS bank messages` → `| RCS bank messages | Google Messages posts notifications for them too, so they are captured when the sender name normalises to a valid senderKey. Branded sender names with spaces are dropped; paste covers them. Revisit if banks move alerts to RCS. |`
- Add `| Android 15+ sensitive-notification redaction | Untrusted listeners get OTP-bearing notifications redacted. Transaction alerts rarely carry OTPs; a redacted one fails to parse and can be pasted. Revisit if fixtures show real misses. |`
- Add `| OEM battery managers unbinding the listener | requestRebind on app start recovers most cases. A "keep BudgetMane running" help page per OEM can follow if users report gaps. |`
- Add `| UPI and bank app push notifications | Out of v1 scope (SMS app only). A later capture source would add a package allow-list and its own format rows. |`
- `Google Play distribution (play flavor, READ_SMS declaration)` → `| Google Play distribution (play flavor) | Post-v1. Additive under AD-9 and AD-13: a new flavor that opts into src/notify/ and reuses the applicationId and key. No SMS permission declaration is needed; Play's notification-access policy still applies. |`

### 4.3 Epic 3 (`epics/epic-3-import-from-bank-sms.md`)

**Intro bullets (lines 14 and 17–18)**

OLD:

```
- reading the SMS inbox (`fdroid` flavor) and pasting an SMS (every build)
...
- an SMS onboarding step with restricted-settings guidance and a paste fallback
- auto-add and SMS settings
```

NEW:

```
- capturing bank SMS from the default SMS app's notifications (`fdroid` flavor, no SMS permission) and pasting an SMS (every build)
...
- an SMS capture onboarding step with notification-access and restricted-settings guidance and a paste fallback
- auto-add and SMS capture settings
```

**Story order (line 22):** "Android 13+ test device that can install a sideloaded APK" stays. Append: "Notification access is granted from system Settings, so device tests need no SMS permission; an emulator can drive them with `adb emu sms send`."

**FRs covered (line 24):** `FR37 (auto-add, SMS reading)` → `FR37 (auto-add, SMS capture)`. **UX-DRs covered:** `33 (review empty, scanning, SMS unavailable/restricted)` → `33 (review empty, importing, SMS capture off/restricted)`.

**Story 3.1, line 48:** `Then it is reported invalid, and an inbox scan ignores the message (a paste still accepts it, per Story 3.5)` → `Then it is reported invalid, and a captured message is ignored (a paste still accepts it, per Story 3.5)`.

**Story 3.5, lines 205–213**

OLD:

```
**Given** an inbox message reaches `importSms` (`origin = sms`) with a new `sourceHash`
**When** an unclaimed paste row has the same `senderKey` and normalized body
**Then** no row is created, and the paste row is claimed: its `sourceHash` is replaced with the inbox message's `sourceHash`, so one paste absorbs at most one inbox message
**And** a paste row is unclaimed while its `sourceHash` still equals the paste hash recomputed from its `sender` and `rawBody`

**Given** two inbox messages with the same `senderKey` and body but different `receivedAtMs`
**When** they are imported outside a post-restore rescan
**Then** two rows are created; `sourceHash` is the only duplicate check between inbox messages (the post-restore exception is in Story 3.9)
**And** `importSms` tests, which call it directly without the SMS channel, cover: paste twice; paste after an inbox import; an inbox import after a paste; two identical inbox messages after one paste (one is absorbed, one becomes a new row); two identical inbox messages with no paste (two rows); and an ignored row that stays ignored
```

NEW:

```
**Given** a captured message reaches `importSms` (`origin = sms`) with a new `sourceHash`
**When** an unclaimed paste row has the same `senderKey` and normalized body
**Then** no row is created, and the paste row is claimed: its `sourceHash` is replaced with the captured message's `sourceHash`, so one paste absorbs at most one captured message
**And** a paste row is unclaimed while its `sourceHash` still equals the paste hash recomputed from its `sender` and `rawBody`

**Given** two captured messages with the same `senderKey` and body but different `receivedAtMs`
**When** they are imported
**Then** two rows are created; `sourceHash` is the only duplicate check between captured messages
**And** `importSms` tests, which call it directly without the SMS channel, cover: paste twice; paste after a captured import; a captured import after a paste; two identical captured messages after one paste (one is absorbed, one becomes a new row); two identical captured messages with no paste (two rows); and an ignored row that stays ignored
```

Rationale: the post-restore content match (case 3) no longer exists.

**Story 3.6**

- Line 259: `"Ignored. It won't come back on the next scan."` → `"Ignored. It won't come back."`
- Line 268: `**Then** it shows "All clear." with Paste SMS still available` (unchanged)

**Story 3.7, lines 304–306**

OLD:

```
**Given** a sender has just been added or re-enabled
**When** the add action completes
**Then** the screen exposes a single post-add hook, which Story 3.9 uses to import that sender's history; this story ships with the hook doing nothing
```

NEW:

```
**Given** a sender has just been added or re-enabled
**When** the add action completes
**Then** a snackbar says new messages from that sender will be captured from now on, and older ones can be pasted
**And** the capture filter picks up the change through Story 3.9's sender-key sync, with no call from this screen
```

Rationale: there is no inbox history to backfill.

**Story 3.8, replace the whole story with**

```
### Story 3.8: SMS notification listener and flavor

As a developer,
I want a raw-only Kotlin notification listener in a flavor-gated source set that buffers bank SMS for Dart, with capture state exposed to Dart,
So that BudgetMane imports bank SMS without any SMS permission, stores nothing it doesn't need, and Dart owns all parsing.

**Requirements:** FR6; AD-9 (Listener, Kotlin channel, Flavors, Shared vector), AD-10 (manifest checks)
**Shared files:** `android/app/src/notify/**`, `android/app/build.gradle.kts` (flavor source set, `notifyFlavors`, manifest guard), `lib/data/sms/sms_channel_client.dart`, `lib/state/sms/sms_capture_available_provider.dart`, `lib/domain/parsing/rules/classify_sms_capture.dart`, `lib/domain/settings/model/app_settings.dart`, `.github/workflows/build.yml` (Kotlin test job)
**Device story:** needs an Android 13+ test device or emulator.
**Prerequisite:** Shiva has run `git mv android/app/src/sms android/app/src/notify`.

**Acceptance Criteria:**

**Given** `BankSmsListener` in `android/app/src/notify/kotlin/`
**When** a notification is posted
**Then** it is considered only when its package is the default SMS app and it is not a group summary; anything else is discarded unread and never logged
**And** each `MessagingStyle` message yields raw `{address, body, receivedAtMs}` from its sender name, text and own timestamp; without a messaging style, `EXTRA_TITLE`, `EXTRA_BIG_TEXT` (else `EXTRA_TEXT`) and `postTime` are used, and a `(sbn.key, address, body)` seen in the last 500 entries is skipped
**And** a message is stored only when `address` loosely matches a mirrored `senderKey` and its body is at most 4000 characters; there is no parsing and no `-P` filtering

**Given** `PendingStore`
**When** messages are stored
**Then** each gets a monotonically increasing 64-bit `id`, an exact `(address, body, receivedAtMs)` already pending is not stored twice, the file lives in `noBackupFilesDir` and is written atomically, and beyond 2000 messages the oldest are dropped and counted in `dropped`

**Given** the listener connects (access just granted, or a rebind)
**When** `onListenerConnected` runs
**Then** `getActiveNotifications()` goes through the same path, so bank SMS still on screen are stored

**Given** `SmsChannel` (MethodChannel `budgetmane/sms`)
**When** Dart calls it
**Then** `fetchPending(limit)` returns at most 500 messages ordered by `id` plus `more` and `dropped`; `ack(ids)` removes exactly those ids; `setSenderKeys(keys)` replaces the mirror; `status()` returns `{listenerEnabled, apiLevel}`; `openAccessSettings()` opens the per-app notification-access screen on API 30+ and the list screen below it; `openAppDetails()` opens app info
**And** `budgetmane/sms_events` emits a tick when a message is stored while an engine is attached
**And** every failure returns a channel error instead of crashing

**Given** the app starts with notification access enabled
**When** startup runs
**Then** it calls `requestRebind` for the listener component

**Given** the Kotlin JVM test
**When** CI runs it
**Then** it reads `test/fixtures/sender_normalisation.yaml` and its loose matching agrees with every case
**And** it covers field extraction for a `MessagingStyle` notification, a plain notification, a group summary (skipped) and a re-post of the same message (stored once)

**Given** the `fdroid` flavor
**When** its release manifest is merged
**Then** it declares the listener service guarded by `BIND_NOTIFICATION_LISTENER_SERVICE` from `src/notify/` and no SMS permission
**And** the `build.gradle.kts` guard fails any release manifest that declares an SMS permission, and any flavor not in `notifyFlavors` that declares a service guarded by `BIND_NOTIFICATION_LISTENER_SERVICE`; `smsFlavors` is renamed `notifyFlavors`

**Given** `classifySmsCapture(flavorHasNotify, listenerEnabled)` and `smsCaptureAvailableProvider`
**When** they are read
**Then** the state is `unavailable` for a flavor without `src/notify/`, `available` when access is enabled, else `off`
**And** the provider re-derives it on app resume, on return from Settings and after any channel error

**Given** `openSmsCaptureSettings()` in the state layer
**When** it is called on the `fdroid` flavor
**Then** it sets `notificationAccessAsked` and opens the access settings, and the provider updates when the user returns
**And** a temporary debug-only trigger (stripped from release builds) lets the developer call it before Story 3.10 adds the onboarding and Settings UI

**Given** `AppSettings`
**When** this story lands
**Then** `lastScanAt`, `rescanAfterRestore`, `smsPermissionAsked` and `smsRationaleSeen` are removed, `notificationAccessAsked` (default false) is added, and a test shows stale keys in the `settings` table are ignored

**And** a device test matrix covers an F-Droid install, a sideloaded install on Android 13+ (restricted-settings path), Google Messages and one OEM SMS app, the conversation open when the SMS arrives (missed, documented), and a reboot (listener rebinds)
```

**Story 3.9, replace the whole story with**

```
### Story 3.9: Import captured SMS

As a user,
I want bank SMS that arrive to land in BudgetMane on their own,
So that new spending shows up without typing.

**Requirements:** FR6, FR9, FR10, FR11; AD-9 (Draining, Importing); UX-DR25 (progress, result), UX-DR33 (importing), UX-DR41 (import announcement)
**Shared files:** `lib/state/sms/sms_import_notifier.dart`, sender-key sync, Home and Inbox pull-to-refresh, app lifecycle hook
**Device story:** needs an Android 13+ test device or emulator.

**Acceptance Criteria:**

**Given** `SmsImportNotifier.drain()`
**When** a drain is already running
**Then** a second call doesn't start another, and one more drain runs when the current one ends

**Given** a drain is triggered
**When** `readSms` is off, capture is not `available`, onboarding isn't done, or a restore is in progress
**Then** it returns without calling the channel

**Given** pending messages
**When** they are drained
**Then** `-P` headers and invalid `senderKey`s are dropped, the rest are parsed, and each parse is stored by `importSms` with `origin = sms`, `occurredAt = receivedAtMs`, `sourceHash = sha256(address + "\n" + body + "\n" + receivedAtMs)`, and `status = auto` when `autoAdd && confidence ≥ 0.9`, else `review`
**And** it loops while `more`, and after each page acks only the processed messages (inserted, claimed, already present, dropped or unparsed)

**Given** one message fails to import
**When** the drain continues
**Then** that message is skipped, logged in debug builds and left un-acked, the rest are imported, and it is retried on the next drain

**Given** a captured message
**When** it is imported
**Then** `importSms` applies Story 3.5's checks (`sourceHash`, then the paste-row claim) and nothing more

**Given** the same message is captured again (a re-post, or still on screen at a rebind)
**When** it is drained
**Then** no duplicate row is created and no ignored row changes status

**Given** `sender_rules` changes (registry applied, sender added, removed or re-enabled)
**When** the watch stream emits
**Then** the active `senderKey` set is pushed with `setSenderKeys`, and it is also pushed on every app start

**Given** the app resumes, an `sms_events` tick arrives while the app is open, or the user pulls to refresh on Home or Inbox
**When** capture is `available`
**Then** a drain runs; a linear progress bar shows under the app bar while it runs longer than 300ms; when it imported something, a snackbar shows "4 added · 2 to review"; a pull-to-refresh with nothing new shows "Nothing new"
**And** TalkBack announces a non-empty result once as a sentence

**Given** `dropped` is greater than zero
**When** a drain returns it
**Then** a one-time snackbar says some messages were missed while the app was closed for a long time and can be pasted

**Given** notification access is revoked
**When** the channel returns an error or the provider re-derives `off`
**Then** the drain stops, the progress bar clears, already-imported rows stay, and the state becomes `off`
```

**Story 3.10, replace the whole story with**

```
### Story 3.10: SMS onboarding and settings

As a new user,
I want onboarding to turn on SMS capture and auto-add, with clear help when Android restricts it,
So that my bank SMS start landing from day one, or I fall back to paste.

**Requirements:** FR36 (SMS step, auto-add), FR37 (auto-add, SMS capture); AD-3 (onboarding command), AD-9 (Flavors, `applyRegistry` in onboarding); UX-DR18, UX-DR33 (SMS capture off/restricted)
**Shared files:** onboarding-step registration, Settings additions, `lib/ui/widgets/sms_capture_card.dart`, Home empty-state action
**Device story:** needs an Android 13+ test device with a sideloaded APK.

**Acceptance Criteria:**

**Given** onboarding on a flavor with `src/notify/`
**When** it reaches the registered SMS step (after default currency, before theme)
**Then** it explains in one short paragraph that BudgetMane reads only bank SMS notifications from known senders and nothing leaves the phone, offers "Turn on SMS capture" (Story 3.8's `openSmsCaptureSettings()`), and offers an auto-add toggle (default on), with paste explained as the alternative
**And** the debug-only trigger from Story 3.8 is removed

**Given** the user returns from Settings
**When** capture is `available`
**Then** the step shows "SMS capture is on" and continues

**Given** the API level is ≥ 33, `notificationAccessAsked` is true, and capture is still `off`
**When** the step, the Inbox card or Settings renders
**Then** it shows step-by-step "Allow restricted settings" guidance with an "Open app settings" button, and the user can continue with paste and is never blocked

**Given** a flavor without `src/notify/`
**When** onboarding runs
**Then** the SMS step is not registered, and Inbox explains that this build imports by paste only

**Given** the user finishes onboarding
**When** the onboarding command commits
**Then** the settings writes (`readSms`, `autoAdd`) and `SenderRepository.applyRegistry()` run in the same `db.transaction`, then the sender keys are pushed
**And** if capture is available, a drain runs; when it imported anything (notifications still on screen), its result ("3 added · 1 to review") is shown before Home, and otherwise Home opens with "New bank SMS will land here as they arrive."

**Given** Settings
**When** the user toggles auto-add or SMS capture
**Then** the setting persists; turning SMS capture on when access is `off` opens the access settings, and on return with access enabled a drain runs
**And** turning SMS capture off stops imports (the listener keeps buffering only while access stays on; the row explains how to revoke access in Settings)

**Given** capture is `off` or `unavailable`
**When** Inbox or Settings renders
**Then** a card offers Paste SMS and, when `off`, also "Turn on SMS capture"

**Given** Home with no transactions
**When** capture is `off`
**Then** the empty state adds a "Turn on SMS capture" action next to Add
```

**Story 3.11, lines 487–489**

OLD: `**Given** a scan on app resume that auto-adds counted debits to a budgeted category`

NEW: `**Given** a drain (on app resume, or live while the app is open) that auto-adds counted debits to a budgeted category`

Header shared files: `lib/state/sms/sms_import_notifier.dart` (unchanged).

### 4.4 Epics 5 and 6

**Story 5.1, line 58:** `(the SMS action only when SMS is available)` → `(the "Turn on SMS capture" action only when capture is off)`. The visible text "Add one or read your SMS." → "Add one, or let your bank SMS land here." (l10n key change in Epic 5's story only).

**Story 6.4**

- Line 143: `set the restore-in-progress flag that scans and celebrations check` → `set the restore-in-progress flag that drains and celebrations check`.
- Line 148 OLD: `6. Reconcile readSms with the actual permission and flavor, clear lastScanAt, set rescanAfterRestore, and run SenderRepository.applyRegistry().`
- Line 148 NEW: `6. Reconcile readSms with the actual notification access and flavor, reset notificationAccessAsked, run SenderRepository.applyRegistry(), and push the sender keys to the listener.`
- Line 154 OLD: `**And** because lastScanAt is cleared and rescanAfterRestore is set, the next scan is a full 90-day post-restore rescan, and Story 3.9's post-restore match keeps it from re-adding restored or ignored messages, while a message newer than the backup is still imported`
- Line 154 NEW: `**And** messages still pending on this device are drained after the restore; one already in the backup is skipped by sourceHash, so restored and ignored rows never come back`

**Story 6.5, lines 192–194**

OLD:

```
**Given** the restored backup had SMS reading on
**When** the new install has no SMS permission
**Then** `readSms` is reconciled to off, and the Inbox shows the SMS-unavailable card offering "Allow SMS" and Paste SMS
```

NEW:

```
**Given** the restored backup had SMS capture on
**When** the new install has no notification access
**Then** `readSms` is reconciled to off, and the Inbox shows the SMS capture card offering "Turn on SMS capture" and Paste SMS
```

**Story 6.6, lines 218–227**

OLD:

```
**Given** every epic is merged, a fresh `fdroid` release install on an Android 13+ phone holding at least 90 days of bank SMS, and a second device
...
- the user imports 90 days of bank SMS and reviews the uncertain ones
...
**And** when no such phone is available, the same scenario runs on an emulator whose SMS provider is seeded from a scripted fixture of 90 days of redacted bank messages, and `docs/release.md` records which was used
```

NEW:

```
**Given** every epic is merged, a fresh `fdroid` release install on an Android 13+ phone that receives bank SMS, and a second device
...
- the user turns on SMS capture; at least five debit and two credit bank SMS that arrive afterwards land as `auto` or `review` with the right amounts, and the user reviews the uncertain ones
- the user pastes one older bank SMS and approves it
...
**And** when no such phone is available, the same scenario runs on an emulator, with the bank messages sent by a script over `adb emu sms send` from redacted fixtures, and `docs/release.md` records which was used
**And** the merged release manifest declares no SMS permission
```

### 4.5 UX (`EXPERIENCE.md`, `DESIGN.md`)

| Location | OLD | NEW |
| --- | --- | --- |
| EXPERIENCE l.27 Onboarding row | `SMS reading (permission or paste fallback), auto-add and theme, then run the first 90-day scan.` | `SMS capture (notification access, restricted-settings help, or paste fallback), auto-add and theme. Bank SMS still on screen are imported straight away; there is no history import.` |
| l.34 Inbox row | `"Paste SMS" and "Read new SMS" are secondary buttons in the app bar, and pull-to-refresh also scans.` | `"Paste SMS" is the secondary button in the app bar, and pull-to-refresh imports captured SMS.` |
| l.40 Senders row | `Seeded and user-added SMS senders, with add and remove` | `... with add and remove; a new sender is captured from then on` |
| l.41 Settings row | `auto-add, SMS reading, theme` | `auto-add, SMS capture, theme` |
| l.60 voice table | `"Ignored. It won't come back on the next scan."` | `"Ignored. It won't come back."` |
| l.70 Health bar | `including changes that arrive from an SMS scan` | `including changes that arrive from captured SMS` |
| l.75 Read new SMS component | Whole row | **Delete.** Capture is automatic; pull-to-refresh remains. |
| l.94 Combo | `a resume scan imports four Food debits` | `a resume imports four captured Food debits` |
| l.105 No transactions | `"Nothing logged yet. Add one or read your SMS." with both actions.` | `"Nothing logged yet. Add one, or let your bank SMS land here." with Add, plus "Turn on SMS capture" when capture is off.` |
| l.106 Review empty | `"All clear." with Read new SMS and Paste SMS still available.` | `"All clear." with Paste SMS still available.` |
| l.107 Scan in progress | `Scan in progress` | `Import in progress` (same visual, shown only past 300ms) |
| l.108 | `SMS unavailable or denied … If the permission was denied, it adds "Allow SMS" to re-request it.` | `SMS capture off or unavailable … When off, it adds "Turn on SMS capture", which opens notification access.` |
| l.109 | `SMS restricted (sideloaded, Android 13+)` | `SMS capture restricted (Android 13+, after one visit to Settings left it off)`; same guidance and fallback |
| l.120 | `Pull to refresh on Home and Inbox runs the same scan as Read new SMS.` | `Pull to refresh on Home and Inbox imports any captured SMS; "Nothing new" when there are none.` |
| l.135 | `Read new SMS and Save are disabled while their work runs.` | `Save is disabled while its work runs.` |
| l.145–146 | `changes from a background scan stay silent` / `The scan result is announced once` | `changes from captured SMS stay silent` / `A non-empty import result is announced once` |
| Flow 1 steps 3–4 | `She allows SMS reading. On a sideloaded APK …` / `The 90-day scan runs. "212 added · 18 to review" appears.` | `She turns on SMS capture in notification access. On a sideloaded APK running Android 13+, she follows the restricted-settings steps first.` / `Two bank SMS still on screen land: "2 added". The rest of her spending arrives as new SMS come in.` |
| Flow 1 step 7 (climax) | `the Food bar fills, then immediately drains to ₹3,150 / ₹8,000 …` | `the Food bar fills to ₹8,000 / ₹8,000 and is ready to take hits. The first real hit is Flow 2.` |
| Flow 1 failure path | `the permission is denied` | `she leaves notification access off` |
| Flow 2 step 1 | `the resume scan reads the new debit SMS.` | `The debit SMS was captured when it arrived, and it lands as the app opens (or straight away if the app is already open).` |
| l.214 open question | `after a big scan` | `after a big resume import` |
| New note under the Screens table | — | `Mockups predating 2026-10-21 show "Read new SMS"; this document wins.` |
| DESIGN l.286 | `In the Inbox app bar, "Paste SMS" and "Read new SMS" are both button-secondary, so Approve is the only primary action on the screen.` | `In the Inbox app bar, "Paste SMS" is button-secondary, so Approve is the only primary action on the screen.` |

UX consequence to accept: day one no longer shows a bar draining with a month of spend. The first damage moment arrives with the first captured debit (Flow 2).

### 4.6 `epics.md` (index)

| Line | NEW text |
| --- | --- |
| 32 FR6 | `FR6: On builds with SMS capture, the user can import transactions from bank SMS as they arrive, captured from the default SMS app's notifications for chosen senders; the app holds no SMS permission.` |
| 35 FR9 | `FR9: Capture starts when notification access is turned on, including bank SMS still on screen; there is no history import (older messages are pasted). Captured messages are imported on app resume, live while the app is open, and on pull-to-refresh.` |
| 37 FR11 | `FR11: Capturing the same message again creates no duplicates, and a deleted import never reappears.` |
| 91 FR36 | `... SMS capture (notification access, Android 13+ "Allow restricted settings" guidance, and paste fallback) and theme.` |
| 92 FR37 | `... auto-add, SMS capture and theme in settings.` |
| 100 NFR4 | `... GitHub Releases APKs, both with SMS capture through notification access; no build declares an SMS permission. Paste SMS works in every build.` |
| 143 | `Kotlin BankSmsListener (NotificationListenerService) in android/app/src/notify/kotlin/: default SMS app only, loose sender match against a mirrored senderKey set, raw {address, body, receivedAtMs} into PendingStore (max 2000, noBackupFilesDir); SmsChannel (budgetmane/sms) fetchPending/ack/setSenderKeys/status/openAccessSettings, EventChannel budgetmane/sms_events; no parsing.` |
| 147 | `SmsImportNotifier.drain() is the only importer: single-flight with rerun, pages while more, acks processed messages only (failed ones retry); triggers resume, live tick, pull-to-refresh, onboarding.` |
| 148 | `inbox:` → `captured:`; content match ends `...only for a paste, and a captured message vs an unclaimed paste row; a match claims the row (takes over its sourceHash), so one row absorbs one message.` |
| 149 | `Flavors: listener and channel in shared src/notify/ source set; v1 declares only fdroid (opts in); no flavor declares an SMS permission. smsCaptureAvailableProvider (unavailable \| available \| off) from appFlavor and listener state; restricted-settings guidance shown on API ≥ 33 after one Settings visit left it off.` |
| 154 | `reconcile readSms with actual notification access/flavor, reset notificationAccessAsked, run applyRegistry(), push sender keys` |
| 159 | `manifest checks (fail on INTERNET or any SMS permission in any release manifest, or a notification-listener service in a flavor not opted into src/notify/)` |
| 204 UX-DR18 | `... SMS capture (opens notification access; Android 13+ "Allow restricted settings" guidance with "Open app settings"; paste fallback; never blocks), auto-add, theme; then imports bank SMS still on screen and shows the result when non-empty.` |
| 211 UX-DR25 | `Inbox: review queue; "Paste SMS" as secondary button in the app bar (Approve is the only primary action); pull to refresh imports captured SMS; linear progress under app bar while importing (past 300ms); result snackbar "4 added · 2 to review" when non-empty, "Nothing new" on an empty pull-to-refresh; ...` (rest unchanged) |
| 222 UX-DR33 | `no transactions (... "Nothing logged yet. Add one, or let your bank SMS land here." with Add, plus "Turn on SMS capture" when off); review empty (Inbox "All clear." with Paste SMS); import in progress (...); SMS capture off/unavailable (card offering Paste SMS, plus "Turn on SMS capture" when off); SMS capture restricted (guidance + paste fallback); ...` |
| 236 UX-DR41 | `(silent for captured-SMS imports); a non-empty import result announced once as a sentence;` |
| 251, 254 | `FR6: Epic 3 - SMS capture via notification listener from chosen senders` / `FR9: Epic 3 - Capture from grant time, import triggers` |
| 283–284 | `SMS reading` → `SMS capture`; `first scan` → `first import` |
| 374 | `an SMS import or Approve` (unchanged) |

### 4.7 `sprint-status.yaml`

```
-  3-8-sms-inbox-channel-and-flavor: backlog
-  3-9-scan-the-sms-inbox: backlog
+  3-8-sms-notification-listener-and-flavor: backlog
+  3-9-import-captured-sms: backlog
```

`last_updated` is bumped. The uncommitted 2.10 and 2.11 → `done` change in the working tree is kept as is.

## 5. Implementation Handoff

**Scope: Moderate.** The backlog is reshaped (three stories rewritten, several edited) and the binding spine changes, but no epic is added, removed or reordered, and no code is rolled back.

| Who | Responsibility |
| --- | --- |
| Shiva | Approve this proposal. Run `git mv android/app/src/sms android/app/src/notify` (the agent policy blocks deletions). |
| Developer agent (this workflow, on approval) | Apply sections 4.1–4.7 to the SPEC, spine, epic files, UX docs, `epics.md` and `sprint-status.yaml`. |
| `bmad-architecture` (validate, optional) | Run a validate pass on the rewritten AD-9 before Story 3.8 starts. |
| `bmad-build` | Build Stories 3.1–3.7 unchanged in order. Story 3.8 carries the `AppSettings`, `build.gradle.kts` and source-set changes. |

**Success criteria**

- No document, story or spine rule mentions `READ_SMS` except as forbidden: AD-10, Story 3.8's guard and the SPEC constraint.
- No story or rule mentions a 90-day scan, `lastScanAt`, `rescanAfterRestore`, the post-restore content match, `permanentlyDenied` or "Read new SMS".
- AD-9 and Stories 3.8 and 3.9 agree on the channel methods, `PendingStore` limits, the ack rule and the dedupe key.
- AD-11 step 6, Story 6.4 step 6 and the `AppSettings` convention name the same fields.
- The epic files still parse cleanly (55 stories), and the `sprint-status.yaml` slugs match the new story titles.

## 6. Application log (2026-10-21)

- Applied sections 4.1–4.7 to `SPEC.md`, `ARCHITECTURE-SPINE.md`, the epic files for Epics 3, 5 and 6, `EXPERIENCE.md`, `DESIGN.md`, `epics.md` and `sprint-status.yaml`.
- Also corrected in `epics.md`: UX-DR30 ("SMS capture"), UX-DR36 (no "Read new SMS"), the starter-template folder note (`src/sms/` renamed by Story 3.8) and the `AppSettings` summary (`notificationAccessAsked`).
- Epic 1's story file is left as the record of what was built; Story 3.8 owns the code changes.
- Open: Shiva runs `git mv android/app/src/sms android/app/src/notify` before Story 3.8.
