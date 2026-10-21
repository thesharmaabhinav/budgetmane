---
review: rubric-validate
target: ARCHITECTURE-SPINE.md (amended 2026-10-21, uncommitted)
reviewer: rubric walker (independent, read-only)
date: 2026-10-21
verdict: pass-with-fixes
counts: {critical: 1, high: 2, medium: 8, low: 10}
---

# Rubric review: ARCHITECTURE-SPINE.md after the notification-listener pivot

## Verdict

**Pass with fixes.** The rewrite is thorough. AD-9, AD-10, AD-11, AD-13, the Settings convention, Stack, Seed and Deferred all moved to the listener model, and no `READ_SMS`, `lastScanAt`, `rescanAfterRestore`, `smsPermissionAsked`, `smsRationaleSeen`, `smsInboxAvailableProvider` or "inbox scan" wording is left in the spine. The weak spot is the new Kotlin half of AD-9. It brings in persistent native state: the sender-key mirror, `PendingStore` and the fallback dedupe list. The spine does not say how that state survives process death, who writes it, or how it relates to `readSms`. Those are the divergence points between Stories 3.8, 3.9, 3.10 and 6.4. One of them (mirror persistence) can silently break CAP-2 after every reboot.

## Rubric walk

| Check | Result |
| --- | --- |
| Fixes the real divergence points for epics/stories | Mostly. Misses mirror persistence and push points, `readSms` vs listener buffering, PendingStore writer discipline, poison-message handling, cold-start drain (C1, H1, M2-M5) |
| Every Rule enforceable and prevents its divergence | AD-9's own Prevents ("the app storing notifications it has no use for") is not delivered by its Rule (H1). The AD-13 Kotlin JVM test of notification extraction is not feasible as written without a named harness (M6) |
| Nothing under Deferred lets two units diverge | OK. The new rows (RCS, Android 15 redaction, OEM unbinding, UPI pushes, Play) are scope deferrals with paste as the fallback |
| Named tech verified-current | APIs checked from platform knowledge (not web-verified in this pass): `requestRebind` API 24 (= minSdk), `ACTION_NOTIFICATION_LISTENER_DETAIL_SETTINGS` API 30, `Telephony.Sms.getDefaultSmsPackage` API 19, `NotificationCompat.MessagingStyle`, restricted settings for NLS on Android 13+ and sensitive-notification redaction on 15+ all match. `androidx.core` has no version (L7). The memlog has no 2026-10-21 version entry (M8) |
| Ratifies the existing codebase | Mostly. The spine is deliberately ahead of `app_settings.dart` and `build.gradle.kts`, and Story 3.8 owns that delta. The code's `allowBackup="false"` guard is not ratified (L6). The Bootstrap note is stale (L5) |
| Covers every CAP | CAP-1, 3-11 covered. CAP-2 is covered on paper, but its "captured while the app is closed are imported on the next resume" success fails under C1 and M3 |
| Altitude dimensions decided/deferred/open | Environments, CI, signing, distribution and versioning are decided. Operations/diagnosability of missed captures is not addressed (L11) |
| Pivot leftovers | None in the spine body. Leftovers are in the memlog (M8), the frontmatter `sources` (L2), the data-flow diagram node id (L3), the `readSms` name (L4) and companion `game-catalog.md` (L1) |

## Findings

### Critical

#### C1. The sender-key mirror has no persistence or push points, so the listener can drop every message after a reboot

- **Location:** AD-9 Listener → Mirror; AD-9 Draining → Triggers
- **Issue:** `BankSmsListener` "runs in the background without a Flutter engine". It keeps a message only when `address` matches "a `senderKey` in its mirror". The mirror is defined only as "a copy that `SmsImportNotifier` pushes with `setSenderKeys` whenever `sender_rules` changes". The spine does not say the mirror is persisted on the Kotlin side, and it does not require a push at app start.
  - A Story 3.8 implementer can reasonably keep it in memory. Android restarts the listener after a reboot or an OEM kill without starting the app, so the mirror is empty and every bank SMS is discarded unread. Nothing is buffered, so the next resume has nothing to import and paste is the only recovery.
  - First run has the same gap. The user grants access mid-onboarding, `onListenerConnected` replays `getActiveNotifications()`, and the mirror may not be populated yet. The onboarding command pushes keys only at commit (Story 3.10). That breaks CAP-2's "notifications still on screen at that moment are imported".
- **Evidence:** spine line 146: "the active `senderKey` set is a copy that `SmsImportNotifier` pushes with `setSenderKeys` whenever `sender_rules` changes". Story 3.9 adds "it is also pushed on every app start", which is a story refinement the spine does not carry. Neither document says the mirror survives process death.
- **Fix:** add to AD-9 Mirror:
  - The mirror is persisted by Kotlin in `noBackupFilesDir`, written atomically, and read on every post and on connect.
  - `setSenderKeys` is called at app start after `applyRegistry()`, on every `sender_rules` change, before `openSmsCaptureSettings()` launches Settings, and in AD-11 step 6.
  - An empty mirror means "capture nothing".

### High

#### H1. `readSms = false` does not stop capture, which contradicts AD-9's Prevents and later imports stale messages

- **Location:** AD-9 Prevents, Mirror, Draining → Guard; Settings convention (`readSms`)
- **Issue:** The drain guard skips when `readSms` is off, but the listener knows nothing about `readSms`. It keeps storing matching bank SMS for as long as notification access is on, up to 2000 messages. When the user turns SMS capture back on, all of them import at once, including ones that arrived while the user had capture "off". The Prevents line claims to stop "the app storing notifications it has no use for", and the Rule does not deliver that. Story 3.10 makes the gap explicit ("the listener keeps buffering only while access stays on"). Stories 3.9 and 3.10 can still diverge on whether re-enabling imports the backlog.
- **Evidence:** spine line 139 (Prevents), line 154 (Guard), line 237 (`readSms` default false: "import captured bank SMS"); epic-3 Story 3.10: "turning SMS capture off stops imports (the listener keeps buffering only while access stays on …)".
- **Fix:** pick one rule and state it in AD-9. Recommended: when `readSms` is false or onboarding is not done, `SmsImportNotifier` pushes an empty key set, so the listener stores nothing. Turning `readSms` on pushes the active set and clears nothing. Alternatively, have Kotlin clear `PendingStore` when the set is emptied. Either way, also state whether a message captured while capture was off may ever be imported.

#### H2. A message that the repository rejects is never acked and is retried forever (poison message)

- **Location:** AD-9 Draining → Outcomes / Ack; Consistency → Validation
- **Issue:** A message is *failed* "only when the repository write throws", and failed messages stay pending "and [are] retried on the next drain". Repositories reject invalid models (Validation row), and that rejection is presumably a throw. A message that parses to an invalid model (amount 0, an unsupported currency code, an empty merchant) therefore fails on every drain and is never acked. It sits in the 2000-message store and pushes real messages toward `dropped`. Implementers will differ on whether a validation rejection counts as "unparsed" (acked) or "failed" (kept).
- **Evidence:** spine line 157: "It is *failed* only when the repository write throws"; line 158: "A failed message stays pending and is retried on the next drain"; line 238: "Repositories reject invalid models."
- **Fix:** define a domain-level rejection, either a parse result that fails model construction or a `DomainError` from validation, as *processed (unparsed)*. Reserve *failed* for `DataError` (I/O or SQLite). Optionally cap retries per id, or acknowledge after N failed drains.

### Medium

#### M1. AD-11 step 6 makes a platform-channel call inside the rollback window

- **Location:** AD-11 Import step 6 and Rollback
- **Issue:** Step 6 now calls `setSenderKeys` (a MethodChannel call). Under Rollback, "a failure in steps 4–6" puts the old database back. A transient channel error, or a future flavor without `src/notify/`, would roll back a restore that has already succeeded at the database level. The mirror is a disposable copy, not data.
- **Evidence:** spine line 202: "… and push the restored sender keys with `setSenderKeys` (AD-9)"; line 208: "A failure in steps 4–6: close, … put `restore-backup.sqlite` back".
- **Fix:** move the `setSenderKeys` push to step 9 (after `restoringProvider` clears) as best-effort, or state that a channel error in step 6 is logged and ignored. Skip the call when the flavor is `unavailable`.

#### M2. The fallback dedupe list and the captured-message `occurredAt` are unspecified

- **Location:** AD-9 Listener → Fields; Importing
- **Issue (a):** On the fallback path, `receivedAtMs = postTime`, and `postTime` changes when the SMS app re-posts or updates the notification. Dedupe then rests only on "a `(sbn.key, address, body)` it has seen in its last 500 entries". The spine does not say whether that list is persisted. If it is in memory, a process restart followed by `onListenerConnected` replaying active notifications can store the same message with a new `postTime`. That gives a new `sourceHash` and a duplicate counted row, which breaks CAP-2's "Capturing the same message again creates no duplicate".
- **Issue (b):** The spine never says what `occurredAt` a captured message gets. Story 3.9 says `receivedAtMs`, but the spine is binding and silent, and HP period placement depends on it.
- **Evidence:** spine line 144; line 162 (hash formula, no `occurredAt`); Story 3.9: "`occurredAt = receivedAtMs`".
- **Fix:** state that the fallback dedupe list is persisted with the mirror (or that `PendingStore` keeps the last 500 acked keys). Add "captured messages set `occurredAt = receivedAtMs`" to AD-9 Importing.

#### M3. The drain triggers omit cold start

- **Location:** AD-9 Draining → Triggers
- **Issue:** The triggers are "app resume, an `sms_events` tick, pull-to-refresh …, and onboarding". In Flutter, a cold launch does not reliably deliver an `AppLifecycleState.resumed` transition to listeners registered after startup. Messages buffered while the app was closed may then wait until the user leaves and returns. CAP-2 says "imported on the next resume". Implementers will differ on whether launch counts.
- **Evidence:** spine line 159.
- **Fix:** list "app start (after `recoverOnLaunch` and the app-start `applyRegistry` / `setSenderKeys`)" as an explicit trigger.

#### M4. `PendingStore` has two native writers and no serialization rule

- **Location:** AD-9 Store, Kotlin channel; AD-3
- **Issue:** `BankSmsListener` appends to `PendingStore`, and `SmsChannel.ack` removes from it, in the same file. "Written atomically" covers a torn file, not a lost update: a read-modify-write append racing an ack can resurrect acked ids or lose a new message. AD-3's single-writer rule covers Dart tables only. If an implementer moves file I/O off the main looper to avoid ANRs, this race is real.
- **Evidence:** spine lines 147 and 149.
- **Fix:** add "`PendingStore` is the only code that touches its file. Append, fetch and ack go through one serialized executor (or a lock) in the app process."

#### M5. The address source assumption is not recorded, and the shared vector lacks display-name forms

- **Location:** AD-9 Fields / Match; Shared vector; Deferred
- **Issue:** `address` is now "the sender person's name" from `MessagingStyle`, not the SMS originating address. SMS apps may render it as a saved contact name ("HDFC Bank"), a formatted header, or a header with the operator prefix dropped. Matching, `senderKey`, the captured-message hash and paste-row claiming all depend on that string. The proposal names this as a risk ("how the SMS app titles its notifications") and gives it to the 3.8 device matrix. The spine does not record it in Deferred or as an open question, and `sender_normalisation.yaml` has no notification-title cases.
- **Evidence:** spine line 144; sprint-change-proposal §3 Risk row; spine line 141 (vector cases).
- **Fix:** add a Deferred or open-question row: "A sender saved as a contact, or a title the SMS app rewrites, normalises to an invalid key and is dropped; paste covers it; revisit with device-matrix results". Add the observed title forms to the shared vector when Story 3.8 records them.

#### M6. The AD-13 Kotlin JVM test of "notification field extraction" has no feasible harness named

- **Location:** AD-13 Jobs; AD-9 Shared vector
- **Issue:** `Notification`, `Bundle` and `NotificationCompat.MessagingStyle` are Android framework stubs in a plain JVM unit test ("Stub!"). Story 3.8 requires the test to cover MessagingStyle, plain, group-summary and re-post cases. Without a rule, one implementer adds Robolectric (a new test dependency the Stack does not list) and another builds a pure-Kotlin adapter. CI may also fail to build either one.
- **Evidence:** spine line 224: "the Kotlin JVM test (loose matching and notification field extraction)".
- **Fix:** either name Robolectric (with a pinned version in Stack, test scope only), or require extraction to be written as a pure function over a plain data class that the listener fills from the `StatusBarNotification`, and JVM-test that function.

#### M7. AD-2's closed list of persisted facts now omits native persisted state

- **Location:** AD-2 Rule
- **Issue:** AD-2 says "only these facts are persisted: transactions, categories, …, settings and award unlocks", with the widget snapshot as "the single exception". The pivot adds three native files: `PendingStore`, the mirror (once C1 is fixed) and the fallback dedupe list. AD-9 says the mirror "is not game state (AD-2)", but AD-2's wording still makes these violations, and an architecture-minded reviewer could reject Story 3.8.
- **Evidence:** spine line 58 vs lines 146-147.
- **Fix:** AD-2: "Native capture buffers (`PendingStore`, the sender-key mirror and its dedupe list, AD-9) are transport state, not ledger or game facts. They are never read for derived values and are excluded from backup."

#### M8. The memlog was not updated for the pivot and still marks superseded decisions as `[ADOPTED]`

- **Location:** `.memlog.md`
- **Issue:** The spine frontmatter says `updated: '2026-10-21'` and `status: final`, but the memlog's last entry is 2026-10-16. It still lists, unmarked as superseded: "[ADOPTED] AD-9 Kotlin channel: args {senderKeys, sinceMs, afterId?}", "[ADOPTED] AD-9 availability states: unavailable|available|denied|permanentlyDenied|restricted", "[ADOPTED] AD-9 Scanning: scan(full, senderKeys?) … lastScanAt …" and "[ADOPTED] Conventions Settings: AppSettings adds rescanAfterRestore". A later update or validate run that trusts the memlog would reintroduce the inbox model. No reviewer-gate event or version check is logged for the new APIs.
- **Evidence:** `.memlog.md` tail. The last line is "(event) gate fixes applied … spine finalized (update 2026-10-16)".
- **Fix:** append 2026-10-21 entries: an event for the sprint-change-proposal application, decisions for the listener / PendingStore / drain / availability / notificationAccessAsked model, a version entry for the APIs checked, and `(superseded 2026-10-21)` markers on the four inbox-era `[ADOPTED]` lines.

### Low

#### L1. The companion `game-catalog.md` still says "from the SMS inbox"

- **Location:** game-catalog.md:43 (`first-sms`)
- **Issue:** It reads "≥ 1 counted transaction with `isImported` (from the SMS inbox or a paste)". The catalog is the authority the spine binds to.
- **Fix:** change it to "(captured from an SMS notification or pasted)". This is a spec edit, owned by the spec workflow.

#### L2. Frontmatter `sources` still cites the inbox reader

- **Location:** frontmatter `sources`
- **Issue:** It cites `kharcha … mobile/modules/kharcha-sms`, which is Kharcha's `READ_SMS` inbox module (its manifest declares `READ_SMS`). Only `parser.ts` and `model.ts` are still ported.
- **Fix:** drop `mobile/modules/kharcha-sms` from `sources`, or annotate it "superseded 2026-10-21".

#### L3. The data-flow diagram node id is still `scan`

- **Location:** Structural Seed data-flow diagram
- **Issue:** `scan[SmsImportNotifier.drain]` keeps the old id. The label is right, but grep-based leftover checks keep hitting it.
- **Fix:** rename the node id to `drain`.

#### L4. `readSms` kept its old name but changed meaning

- **Location:** Settings convention
- **Issue:** The setting now means "import captured bank SMS". Keeping the key avoids a settings rename, but the name invites agents to believe the app reads SMS.
- **Fix:** keep the key and add one clause: "(key name kept from v0; the app never reads SMS)". Or rename it in Story 3.8, since no release has shipped (`git tag` is empty).

#### L5. The Bootstrap note is stale for a brownfield repo

- **Location:** Structural Seed → Bootstrap
- **Issue:** "the current repository is a `dart create` console template" is false: Epics 1-2 are built.
- **Fix:** replace it with "Bootstrapped by Story 1.1 (`flutter create --platforms=android --org com.budgetmane`)".

#### L6. The existing manifest guard enforces `allowBackup="false"`, which the spine never states

- **Location:** AD-10 / AD-11 vs `android/app/build.gradle.kts:143-145`
- **Issue:** The code fails a release manifest without `android:allowBackup="false"`, which keeps financial data and `PendingStore` out of Android Auto Backup and so off the device. The spine does not ratify it, so a future edit could drop it as an unexplained extra. The current code also still allows SMS permissions for opted-in flavors (`smsOptedIn`), which contradicts the new AD-10. Story 3.8 owns that change.
- **Fix:** add "and `<application>` without `android:allowBackup="false"`" to AD-10's CI bullet.

#### L7. `androidx.core` has no pinned version

- **Location:** Stack (Kotlin row)
- **Issue:** "`androidx.core` for `NotificationCompat`" gives no version and doesn't say whether it is declared directly or taken transitively from the Flutter embedding. The F-Droid reproducible build needs a fixed resolution.
- **Fix:** name the version (and that it is declared in `android/app/build.gradle.kts`), or state "transitive from the Flutter 3.47.7 embedding; not declared".

#### L8. "Reconcile `readSms`" in AD-11 step 6 is ambiguous

- **Location:** AD-11 step 6
- **Issue:** It does not say what reconciliation means when access is off (force `readSms = false`?) or when access is on but the backup has `readSms = false` (keep it?).
- **Fix:** "set `readSms = false` when the flavor is `unavailable` or access is off; otherwise keep the restored value".

#### L9. `dropped` semantics are not in the spine

- **Location:** AD-9 Kotlin channel
- **Issue:** The spine does not say whether `dropped` is cumulative or resets once read or acked. Story 3.9 shows a "one-time snackbar", which needs reset semantics.
- **Fix:** "`dropped` counts messages discarded since the last `fetchPending` that returned it, and resets when read."

#### L10. Sharing one manifest from `src/notify/` across flavors is not spelled out

- **Location:** AD-9 Flavors; Structural Seed
- **Issue:** An AGP source set has one `AndroidManifest.xml`. Adding `src/notify/` to a flavor needs either `manifest.srcFile` (which displaces the flavor's own manifest) or a Gradle library module. Stories may pick different mechanisms.
- **Fix:** one line in AD-9 Flavors naming the mechanism, for example "`src/notify/` is added to each opted-in flavor's `java`/`kotlin`/`res` dirs, and its manifest is that flavor's manifest", or "an Android library module `:notify`".

#### L11. A missed capture can't be diagnosed

- **Location:** AD-9 Kotlin channel `status()`; Deferred (OEM row)
- **Issue:** `status()` reports `listenerEnabled` but not whether the listener is bound. On OEMs that unbind it, the state shows `available` while nothing is captured. With no logs (Logging convention), neither the user nor the developer can tell why.
- **Fix:** optional. Add `listenerConnected` (set in `onListenerConnected`/`onListenerDisconnected`) to `status()` and let the UI hint when access is enabled but the listener is disconnected. Otherwise record it under the OEM Deferred row.

## Pivot leftover sweep

| Term | Spine | Elsewhere (for the owner) |
| --- | --- | --- |
| `READ_SMS` | only as a forbidden permission (AD-9 Flavors, AD-10). Correct | `build.gradle.kts` comments (Story 3.8); `epic-1` (historical, accepted) |
| `lastScanAt`, `rescanAfterRestore`, `smsPermissionAsked`, `smsRationaleSeen` | none (AD-9 explicitly says "There is no `lastScanAt`") | `lib/domain/settings/model/app_settings.dart` (Story 3.8); memlog `[ADOPTED]` lines (M8) |
| inbox / scan | diagram node id `scan` (L3) | `game-catalog.md:43` (L1); frontmatter `sources` (L2); UX mockups (covered by the `EXPERIENCE.md` note) |
| `src/sms/` | none | `build.gradle.kts:13-14,56-57,101-102` (Story 3.8) |
| internal consistency | AD-9 Prevents vs Rule (H1); AD-2 closed list vs native state (M7); AD-11 step 6 vs Rollback (M1) | Story 3.9 is ahead of the spine (app-start push, `occurredAt`, `dropped`); the spine should ratify it (C1, M2, L9) |
