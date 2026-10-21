# Adversarial review (validate): AD-9 notification-listener rewrite, AD-10/11/13, whole spine

- **Spine:** `ARCHITECTURE-SPINE.md` (updated 2026-10-21)
- **Scope:** mainly the rewritten AD-9 (`BankSmsListener`, `PendingStore`, `SmsChannel`, mirror, Draining, Importing, Flavors) and the matching AD-10, AD-11 and AD-13 edits. AD-1 to AD-8 and the conventions were re-read for seams with the new pipeline. Epics 3 and 6 were read as the units that build on the spine.
- **Method:** for each finding, two units that each follow every AD exactly but still don't fit together, then the Rule text that closes the gap. Findings raised in `review-adversary.md`, `-update.md` and `-update2.md` and since fixed are not repeated. Most of the update2 findings (inbox paging, `lastScanAt`, backfill, post-restore rescan, permission states) no longer apply, because the mechanisms they covered were removed.
- **Verdict:** **Not ready for Stories 3.8 and 3.9 yet.** The rewrite is simpler than the inbox design, and the restore/drain lock, ack and outcome definitions hold. But capture now depends on state that lives outside the database: the mirror, the seen-set, `PendingStore` ids and the `dropped` counter. The spine doesn't say whether those survive process death, who serialises access to them, or which side enforces sender rules. Two critical seams follow: removed senders still import, and re-posts after a process restart duplicate rows and bring back ignored rows. There are also 4 high, 6 medium and 6 low seams.

| Severity | Count |
| --- | --- |
| Critical | 2 |
| High | 4 |
| Medium | 6 |
| Low | 6 |

---

## Critical

### C1: Sender rules are enforced only by the Kotlin mirror, and the mirror's lifetime is undefined

**Units:** Story 3.7 (remove a sender) and Story 3.9 (`SmsImportNotifier.drain`), with Story 3.8 (`BankSmsListener` mirror) in between.

- **How each obeys the ADs:**
  - 3.7 sets `disabledAt` through `SenderRepository`, and the watch stream pushes the new key set with `setSenderKeys` (AD-9 Mirror).
  - 3.9's drain drops only `-P` headers and invalid `senderKey`s (AD-9 Outcomes) and imports everything else. AD-9 never asks Dart to check that `senderKey` belongs to an active `SenderRule`.
  - 3.8 keeps the mirror as "a copy that `SmsImportNotifier` pushes". AD-2 lists every persisted fact and the mirror isn't on that list, and "It is not game state (AD-2)" doesn't say whether it may be persisted. So a careful Kotlin author keeps it in memory.
- **How they diverge:**
  1. **Removed sender still imports.** Messages buffered before the removal, or between the removal and the push, sit in `PendingStore` and are imported on the next drain, although the user removed that sender. Story 3.7 promises the opposite.
  2. **Mirror lost on process death.** `NotificationListenerService` usually runs while the Flutter app process is dead. An in-memory mirror is empty after a reboot or an OEM kill, so every bank SMS is discarded until the user opens the app. That is the most common way the listener runs.
  3. **Persisted mirror goes stale.** If the Kotlin author persists the mirror (SharedPreferences, for example), it can't be refreshed while the engine is dead. Then 1 above is the only path for a removed sender.
  4. **Two match policies.** Kotlin's "loose" match (see M1) can keep an address whose `normalizeSender` result isn't a rule key at all, and Dart imports it.
- **Proposed rule (AD-9 Mirror and Draining):**
  > **Mirror:** `BankSmsListener` persists the mirror in `noBackupFilesDir` with `PendingStore` (it is capture configuration, outside AD-2's list of ledger facts) and loads it before handling any post. **Authority:** the drain is the authority on sender rules. Before parsing, it drops (as *processed*) every message whose `senderKey` is not an active `SenderRule` at drain time. The mirror only reduces what gets buffered.

### C2: Re-posts after a process restart get a new `receivedAtMs`, so they duplicate rows and bring back ignored rows

**Units:** the Story 3.8 listener (fallback path without a messaging style) and Story 3.5/3.9 `importSms` (dedupe on `sourceHash`, tombstones).

- **How each obeys the ADs:**
  - Without a `MessagingStyle`, AD-9 sets `receivedAtMs = postTime` and dedupes re-posts only against a seen-set of the "last 500 entries". The spine doesn't say whether that set is persisted, so the natural build keeps it in memory.
  - `importSms` hashes `address + body + receivedAtMs` and forbids content matching between captured messages ("`sourceHash` is otherwise the only duplicate key").
- **How they diverge:** SMS apps re-post the same notification when another message arrives, when the user dismisses a heads-up, or when conversations re-sync after a reboot. `postTime` changes on each re-post.
  - After a process restart or `onListenerConnected` (a rebind, or a `requestRebind` at app start), the seen-set is empty. The re-posted message gets a new `receivedAtMs` and so a new `sourceHash`. `PendingStore`'s exact-triple check doesn't help, because the earlier copy was already acked.
  - The result is a second auto-added row, so the bar takes damage twice. If the user had ignored the first row, the message comes back as a fresh review item, which is the "resurrected import" AD-9 says it prevents.
  - Story 3.8's JVM test ("a re-post of the same message (stored once)") passes with an in-memory set, so CI can't catch this.
- **Proposed rule (AD-9 Fields):**
  > Without a messaging style, `receivedAtMs` is `Notification.when` (set by the SMS app to the message time), falling back to `postTime` only when `when` is 0. The seen-set is keyed by `(address, body, receivedAtMs)` and persisted with `PendingStore`, so it survives process death and rebinds. The JVM test covers a re-post after the listener is recreated.

---

## High

### H1: `PendingStore` has two concurrent writers and no stated serialisation or process

**Units:** the `BankSmsListener` post handler (append) and the `SmsChannel` `ack(ids)` / `fetchPending` handler.

- **How each obeys the ADs:** both write `PendingStore` "atomically" (write a temp file and rename it). The listener runs on the service's thread and the channel on the platform main thread. AD-9 also doesn't forbid `android:process=":listener"`, which some authors add to isolate a service.
- **How they diverge:**
  - Atomic rename isn't mutual exclusion. Take this read-modify-write interleaving: the listener reads the file, `ack` writes it without the acked ids, then the listener writes its stale copy plus a new message. The acked messages come back. Sourcehash dedupe absorbs that, but in the reverse order a newly stored message is lost for good.
  - In a separate process, the in-memory mirror, the seen-set and the `sms_events` tick don't cross process boundaries.
- **Proposed rule (AD-9 Store):**
  > The listener runs in the app's default process (no `android:process`). `PendingStore` is a process-wide singleton. Every operation on it (append, fetch, ack, mirror replace, seen-set update) runs under one lock, and each mutation is written through atomically before the lock is released.

### H2: Late drains bypass AD-8's grace rule, so overspent periods can still be scored as survived

**Units:** AD-8 grace ("a closed period is judged … only on transactions created before `period.end + 3 days`") and the Story 3.9 drain (`createdAt` = drain time, `occurredAt = receivedAtMs`).

- **How each obeys the ADs:** the grace rule keys on `createdAt` to stop back-dated farming. The drain sets `createdAt` when it inserts. The `PendingStore` design deliberately holds messages until the app opens, possibly weeks later.
- **How they diverge:** a user who doesn't open the app for 4 days after a period ends gets the last days' bank debits inserted after the grace window. Those debits change HP (AD-5) but not survival. So the evaluator scores the period as survived and unlocks sticky awards (`survivor`, streaks) for a period the user actually overspent. The inbox-scan design had a short version of this. The buffer makes it routine, and the user can trigger it by simply not opening the app.
- **Proposed rule (AD-8 Grace, plus `Transaction`):**
  > A transaction's **game time** is `capturedAt` for `origin = sms` and `createdAt` otherwise. `capturedAt` is the immutable `receivedAtMs`, set once by `importSms` and never edited. Grace compares game time with `period.end + 3 days`. *Day logged* keeps using `createdAt`.

  If the team rejects this, the spine should at least state that late SMS debits never break survival, so that Epic 4 tests assert it.

### H3: Mirror push timing contradicts "imports what is still on screen at grant time", and capture keeps buffering after the user turns it off

**Units:** Story 3.10 onboarding (grant access, then run the onboarding command, which runs `applyRegistry` and pushes keys) and Story 3.8 `onListenerConnected`. Also the Settings toggle `readSms = false` and the listener.

- **How each obeys the ADs:**
  - AD-9 Connect runs the active-notification pass once, when the listener connects.
  - The mirror is pushed only "whenever `sender_rules` changes" (Story 3.9 adds "on every app start").
  - The mirror is the *active `senderKey` set*, and nothing ties it to `readSms` or `onboardingDone`.
- **How they diverge:**
  - **Grant time.** On a fresh install the user grants access in onboarding before any key has been pushed, for example when the app-start push hasn't finished or a story omits it. `onListenerConnected` filters on-screen bank SMS against an empty mirror and drops them. Nothing re-runs the pass when the keys arrive. So the Story 3.10 criterion "3 added · 1 to review before Home" depends on timing.
  - **After turn-off.** With `readSms = false` (a Settings toggle, or a restored backup reconciled to off), the listener keeps writing bank SMS into `PendingStore` for as long as access stays on. That breaks AD-9's own Prevents clause ("the app storing notifications it has no use for"). The buffer fills to 2000 and starts counting `dropped`, which later shows the "missed while the app was closed" snackbar falsely. Turning capture back on imports months of stale messages at once.
- **Proposed rule (AD-9 Mirror and Connect):**
  > The pushed set is the active `senderKey`s when `onboardingDone`, or while the onboarding SMS step is shown, and `readSms`. Otherwise it is empty. `setSenderKeys` re-runs the Connect pass whenever a key is added. Pushing an empty set clears `PendingStore` and resets `dropped`.

### H4: Body and address equality across the notification and paste paths is too strict, so claims miss and a re-sent message hashes differently

**Units:** Story 3.5 paste (content match case 1 and the claim in case 2, both on `normalizeBody`) and the Story 3.8/3.9 capture (raw notification text, raw `address` in the hash).

- **How each obeys the ADs:** `normalizeBody` only trims and converts line endings to `\n`. The captured hash uses the raw `address` and the raw body.
- **How they diverge:**
  - **Body text.** Notification text isn't the SMS body:
    - several SMS apps fold newlines into spaces or collapse repeated spaces in `EXTRA_TEXT` and `MessagingStyle` text;
    - copy from the SMS app keeps the original line breaks.

    So a paste followed by the capture of the same SMS never content-matches. The result is two rows, one in review and one auto-added, and a double hit once the user approves the paste.
  - **Sender address.** The display address of one SMS can differ between posts, for example `VM-HDFCBK` versus `HDFCBK` after the app's sender resolution changes. That gives two hashes for one message.
- **Proposed rule (AD-9 Importing):**
  > `normalizeBody` trims, converts line endings, and collapses every run of whitespace to one space. The captured hash is `sha256("sms\n" + senderKey + "\n" + normalizeBody(body) + "\n" + receivedAtMs)`. Hash only after the C2 `receivedAtMs` fix. `rawBody` still stores the raw text.

  This changes the hash before any release, so no migration is needed.

---

## Medium

### M1: "Loosely matches" is undefined, and so is a `MessagingStyle` message with no sender person

**Units:** the Story 3.8 Kotlin matcher and the Story 3.1 Dart `normalizeSender`, with the Kotlin JVM test in between.

- **How each obeys the ADs:** AD-9 says "loosely matches (prefix and suffix stripped per the shared vector)". AD-13 requires a JVM test of loose matching. Story 3.8 only says it "agrees with every case".
- **How they diverge:**
  - **Matching rule.** One author implements exact equality after normalisation. Another uses `contains` or `endsWith` to tolerate display decorations. Both pass a vector that has only positive cases. The `contains` version buffers `HDFCBKX` or `AXHDFCBK1`, and with C1 unfixed those get imported.
  - **Missing sender person.** In `MessagingStyle`, `Message.getSenderPerson() == null` means the message is from the device user (a reply), although some apps also leave it null for the other party. One author skips the message. Another falls back to `conversationTitle` or `EXTRA_TITLE`, which attributes the user's own replies to the bank.
- **Proposed rule:**
  > Kotlin match = the Kotlin port of `normalizeSender(address)` is valid and `∈ mirror` (exact). The shared vector adds near-miss negatives. A `MessagingStyle` message with a null sender person uses `conversationTitle` only when the style is not a group conversation, and messages from the device user are skipped.

### M2: `dropped` has no reset semantics

**Units:** the Kotlin `fetchPending` → `dropped`, and the Story 3.9 "one-time snackbar when `dropped > 0`".

- **How each obeys the ADs:** AD-9 says the store counts drops in `dropped` and returns them.
- **How they diverge:**
  - **Cumulative counter.** The snackbar shows on every drain forever.
  - **Reset on read.** The count is lost when the drain then fails or is revoked before the UI shows it.
  - **Dart-side "seen" flag.** That flag isn't in `AppSettings`, so it can't persist under the Settings convention.
- **Proposed rule:**
  > `dropped` is cumulative until `ack(ids, droppedSeen: n)` subtracts `n`. The drain passes the value it read once the result has been surfaced.

### M3: `PendingStore` ids after a store reset can be reused, so an ack deletes the wrong messages

**Units:** a Kotlin store that recovers from a corrupt or unreadable file by starting empty, and a Dart drain holding a fetched page.

- **How each obeys the ADs:** ids are "monotonically increasing 64-bit". The spine doesn't say whether the counter survives the loss of the store file, a corrupt write, or an app data clear while an engine is attached.
- **How they diverge:** after a reset, the ids restart at 1. A drain that fetched ids 1–40 before the reset acks them afterwards and deletes 40 different, never-imported messages.
- **Proposed rule:**
  > `fetchPending` also returns the store's `epoch`, a random 64-bit value regenerated whenever the store is recreated. `ack(epoch, ids)` with a stale epoch is a no-op. Ids are never reused within an epoch.

### M4: The claim pairing order can't be honoured across id-ordered pages

**Units:** the AD-9 claim pairing ("messages paired in `(receivedAtMs, id)` order") and the AD-9 paging (pages ordered by `id`, imported page by page with an ack after each page).

- **How they diverge:** the Connect pass and `MessagingStyle` history store older messages with higher ids. A message with an earlier `receivedAtMs` can sit on a later page. One build processes in id order and so violates the pairing order. Another reads every page before importing, which conflicts with ack-after-each-page. Tests of "two identical captured messages after one paste" then disagree about which hash ends up on the paste row.
- **Proposed rule:**
  > Pairing follows drain processing order: `id` order within one drain. The `(receivedAtMs, id)` clause is removed.

  Alternatively: the drain fetches every page (at most 2000) before importing, then acks per page.

### M5: Two writers push the mirror, and rollback leaves the restored keys in it

**Units:** the Story 3.9 sender-key sync (push on each `sender_rules` watch emission and at app start) and AD-11 step 6 (an explicit `setSenderKeys` push), with AD-11 rollback for steps 4–6.

- **How each obeys the ADs:** both push. The rollback for steps 4–6 restores the database and re-invalidates, but says nothing about the mirror.
- **How they diverge:** if step 6 pushes the restored keys and then fails, rollback puts the old database back. Whether the old keys are re-pushed depends on whether the watch-based sync re-emits after invalidation, which is an implementation detail of whichever story built it. If it doesn't, the listener filters against the abandoned backup's senders.
- **Proposed rule:**
  > Only one provider pushes the mirror. It is derived from the active-rule watch stream plus `readSms` and `onboardingDone` (H3), and it re-pushes on every emission, including the first emission after the database provider is invalidated. AD-11 step 6 drops its explicit push and relies on step 7.

### M6: Android Auto Backup and device transfer restore the database outside AD-11

**Units:** AD-11's single restore path (validation, evaluator pause, drain lock, mirror) and the default Flutter manifest (`android:allowBackup` defaults to true, with no `dataExtractionRules`).

- **How each obeys the ADs:** AD-10 checks only `INTERNET` and SMS permissions. AD-11 governs "backup" without naming the platform's own backup.
- **How they diverge:**
  - Google's cloud backup uploads `budgetmane.sqlite` and restores it on a new phone. That breaks "nothing leaves the phone" (the onboarding copy in Story 3.10).
  - The restore skips every AD-11 safeguard: no schema-version check, no `readSms` or `notificationAccessAsked` reconciliation, and a mirror that is never seeded. The restored settings claim capture is on while access is off.
- **Proposed rule (AD-10 Manifests and CI):**
  > Release manifests set `android:allowBackup="false"` and `dataExtractionRules` / `fullBackupContent` that exclude everything. CI fails a merged release manifest that doesn't.

---

## Low

### L1: Restore completion isn't a drain trigger, and ticks during a restore are discarded

The guard returns without setting the single-flight rerun flag, and the trigger list doesn't include "restore finished". Messages captured during the restore wait for the next resume, while the restore screen hands back to the app without a resume event. Story 6.4 line 154 ("pending messages are drained after the restore") then depends on timing.

**Rule:** AD-11 step 9 ends with one `drain()` call, and a guarded-out call made while `restoringProvider` is true sets the rerun flag.

### L2: The guard is checked only on entry

If `readSms` is turned off, or capture becomes `off`, mid-drain, the remaining pages are still imported.

**Rule:** the drain re-checks the guard before each page.

### L3: Captured `occurredAt` and the hash's integer encoding live only in stories

AD-9 states `occurredAt` for paste but not for captured messages (only Story 3.9 says `occurredAt = receivedAtMs`). It also doesn't say that `receivedAtMs` enters the hash as base-10 ASCII.

**Rule:** state both in AD-9 Importing.

### L4: `listenerEnabled` means enabled, not bound

`status()` can report enabled while an OEM has killed the service, so the state is `available` while nothing is captured. `requestRebind` runs only at app start.

**Rule:** also call `requestRebind` on resume when enabled, and have `status()` return `listenerConnected` for diagnostics. The availability state stays based on enablement.

### L5: Restoring an older backup permanently loses captures acked after it was taken

The inbox rescan that used to recover these is gone, and `PendingStore` holds only un-acked messages.

**Rule:** the AD-11 confirm copy (Story 6.4) says that transactions added after the backup date, including imported SMS, are not recovered and can be pasted.

### L6: The epics are behind the spine

- Story 6.4 step 1 doesn't wait for or hold the drain lock (AD-11 step 1).
- Epic 1's `AppSettings` story still lists `lastScanAt` and lacks `notificationAccessAsked`.
- Story 3.11 says "a drain … that auto-adds", but no AD names the damage-queue source for imports.

**Rule:** none needed in the spine. Run correct-course on Stories 1.x (settings) and 6.4 before dev.

---

## Checked and not raised

- **AD-11 restore vs drain:** step 1 waits for and holds the single-flight lock, `restoringProvider` has one owner, and `PendingStore` is outside the database swap. That seam is closed.
- **Processed vs failed:** Outcomes and Ack are well defined. A crash between import and ack is safe, because the next drain sees "already present by `sourceHash`".
- **Tombstones vs re-capture with a stable `receivedAtMs`** (`MessagingStyle`): the same hash keeps the row ignored. Only the fallback path breaks this (C2).
- **AD-10 CI guard for the listener service in a flavor that hasn't opted in:** consistent with the AD-9 Flavors bullet and AD-13 Jobs.
- **Single-writer rule (AD-3) for `notificationAccessAsked`:** it is set by `SmsImportNotifier` through `SettingsRepository` and reset only by AD-11 step 6 under the documented exception.
- **AD-1 to AD-8 outside the SMS seams:** no new conflicts beyond H2.
