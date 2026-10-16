# Adversarial review (update 2): AD-9, AD-11, AppSettings

- **Spine:** `ARCHITECTURE-SPINE.md` (updated 2026-10-16)
- **Scope:** the amended parts of AD-9 (Kotlin channel paging, Scanning, `lastScanAt`, backfill, post-restore rescan, Importing / `normalizeBody` / content match and claiming, availability states, `requestSmsPermission`), AD-11 (export, validation, the 9-step import, rollback, startup recovery, the restore-in-progress flag), and the Settings convention.
- **Method:** for each finding, two units that each follow every AD exactly but still don't fit together, then the smallest Rule text that closes the gap.
- **Verdict:** **Needs tightening before Epic 3/6 stories go to dev.** The amendments fixed the earlier holes in intent. But they still leave 4 high-severity seams where conforming code diverges: channel paging over filtered rows, a scan in flight during a restore, crash safety of the restore copy, and backfill during the post-restore rescan. There are also 4 medium seams. Each one has a fix of one or two sentences.

---

## F1 [High]: The page cap and the cursor are defined over different row sets, so paging can loop or stop early

**Pair:** Kotlin `SmsChannel` vs. the Dart paging loop in `SmsImportNotifier.scan`.

- The Kotlin story, written to the letter: it queries `content://sms/inbox WHERE date >= sinceMs ORDER BY date, _id LIMIT 1500`. It then matches addresses loosely against `senderKeys` in memory and drops bodies over 4000 characters. `truncated = (cursor hit 1500)`. SQL can't run `normalizeSender`, so filtering after the limit is the natural build.
- The Dart story, written to the letter: "loops while `truncated`, passing the **last message's** `receivedAtMs` and `id`".
- **Result:** most inbox rows are OTPs and personal texts, so a page often returns 0 to a few matches while `truncated = true`.
  - With 0 matches there is no "last message". Dart either re-sends the same `sinceMs` and loops forever, or stops and silently skips the rest of the window.
  - With a few matches, the next page restarts at the last *match*, not the last row Kotlin *examined*. The same non-matching rows are rescanned every page, so there are O(n²) cursor reads over 90 days of inbox.
- **Second divergence in the same seam: `afterId` type and comparison.** The Rule says "an id at or before `afterId`" but gives no type.
  - One Kotlin build returns `_id` as `Long`, which Dart receives as `int`.
  - Another returns `getString(...)`, so the id arrives as a `String`. A Dart-side tie-break or test then compares `"9" > "10"` lexicographically.
  - The source of `receivedAtMs` is also unnamed: `date` or `date_sent`. Switching between them later changes every inbox `sourceHash`.

**Proposed Rule text (replace the Kotlin channel bullet's paging sentences):**
> `SmsChannel` returns `{messages, truncated, next: {sinceMs, afterId}?}`. `id` is the inbox `_id` as a 64-bit integer and is compared numerically, and `receivedAtMs` is the inbox `date` column. Kotlin walks the cursor in `(date, _id)` order with no SQL `LIMIT` on unfiltered rows. It stops after 1,500 **returned** messages or 20,000 **examined** rows, whichever comes first. `next` is the `(date, _id)` of the last **examined** row and is present iff `truncated`. Dart passes `next` back unchanged and never derives the cursor from returned messages. The rows that follow are those with `date > sinceMs OR (date = sinceMs AND _id > afterId)`.

---

## F2 [High]: A scan already in flight survives the restore, and the restore flag has no owner or clear point

**Pair:** `SmsImportNotifier.scan` vs. `BackupService.import`, with startup and the celebration queue as third parties.

- **Guard checked only at entry.** The AD-9 guard only says scan "returns without calling the channel when … a restore is in progress". A scan that passed the guard before step 1 keeps paging and calling `TransactionRepository.importSms` through:
  - step 2 (the copy, so the rows it writes are missing from `restore-backup.sqlite`),
  - step 3 (close, where it gets a `DataError` and counts it as a "failed" message),
  - or past step 6. It then writes `lastScanAt` from pre-restore data over the value step 6 just cleared, and it can clear `rescanAfterRestore` because it "committed with no failed message".

  Both units obey their ADs, and the restore is still defeated.
- **No owner for the flag.** Step 1 says "set the in-memory restore-in-progress flag" but names no owner. The Epic 6 story might put it in a `restoreInProgressProvider` in `state/`, while the Epic 3 story reads it from `BackupService` or checks whether the **marker file** exists. The marker exists from step 2 to step 9, while the flag starts at step 1, so the two guards cover different windows.
- **No clear point for the flag.** Neither the 9 steps nor Rollback ever clear it, so implementations will clear it at step 8, at step 9, or never.
- **Step 7 can destroy the flag mid-sequence.** "Invalidate all providers" has no Riverpod primitive, so the practical build recreates the `ProviderContainer`. That disposes the flag (if it lives in a provider), the paused `AwardEvaluator` that step 8 is supposed to "resume", the `SmsImportNotifier` lock, and possibly the `BackupService` instance that is running the import.

**Proposed Rule text (AD-11 Import step 1, plus a new bullet):**
> 1. Set `BackupService.restoring` (a `ValueListenable<bool>` held by the `BackupService` instance and exposed through `restoringProvider`). Then await `SmsImportNotifier.quiesce()`, which takes the single-flight lock and holds it until the restore ends, so no scan is running or can start. Then pause `AwardEvaluator`.
>
> **Flag lifetime:** `restoring` is cleared only by `BackupService`, as the last action of step 9 or of Rollback (success or failure). The quiesce lock is released at the same moment. Step 7 invalidates the database provider and its dependents. It never disposes `BackupService`, `restoringProvider`, `SmsImportNotifier`'s lock or `AwardEvaluator`, which live outside the invalidated graph. The marker file is read only by startup recovery. Runtime code checks `restoring`, never the marker.

---

## F3 [High]: The restore copy and swap are not crash-safe with WAL, and recovery can restore a truncated file

**Pair:** `BackupService.import` steps 2–4 vs. the startup recovery code in `main.dart`.

- **Step 2 copies a live database.** Step 2 "copies the current database" **before** step 3 closes it. A plain file copy of a WAL-mode drift database leaves out committed pages that are still in `-wal`, so the "backup" is missing recent transactions.
- **Order inside step 2 is unspecified.** "Copy … and write a marker" doesn't say which happens first or whether the copy is atomic. If the marker is written first, or the copy is a non-atomic stream, a crash mid-copy leaves the marker beside a truncated `restore-backup.sqlite`. Startup recovery then follows the Rule exactly: it puts the truncated copy back, which **destroys the user's good database**.
- **Stale journal files at swap.** Step 4 swaps the file but leaves the old `budgetmane.sqlite-wal` / `-shm` in place. SQLite replays the old WAL into the new file on the next open, which corrupts it.
- **Rollback and pre-step-4 failures are incomplete.** Rollback only "puts `restore-backup.sqlite` back and resumes the evaluator". It doesn't reopen the database closed at step 3, invalidate providers, delete the marker, or clear the flag. A failure in steps 1–3 (for example, the disk is full during the copy) is not covered at all, and the database might be left closed.

**Proposed Rule text:**
> Step 2: run `VACUUM INTO '<appdir>/restore-backup.sqlite.tmp'`, fsync it, rename it to `restore-backup.sqlite`, then write the marker. **The marker is never present unless the copy is complete.**
>
> Steps 3 and 4: after closing, delete `-wal` and `-shm`, then move the validated archive database into place with an atomic rename from a temporary file in the same directory.
>
> **Rollback** (any failure from step 2 on): close the database if it is open, delete `-wal`/`-shm`, put back `restore-backup.sqlite` if the marker exists, reopen, invalidate (as in step 7), resume the evaluator, delete the marker and copy, then clear `restoring`. A failure before the marker exists only deletes the `.tmp` file, clears `restoring` and resumes.
>
> **Startup recovery** (`BackupService.recoverOnLaunch()`, called by `main.dart` before the database opens): this runs only when the marker exists **and** the copy passes `PRAGMA integrity_check`. Otherwise it keeps the current database, deletes the stray copy and marker, and reports the restore as failed.

---

## F4 [High]: A backfill during the post-restore rescan clears the flag after covering one sender, and single-flight can drop backfills

**Pair:** the "sender re-enabled" backfill story vs. the post-restore story, both inside `SmsImportNotifier.scan`.

- **A backfill can clear the flag.** "While `rescanAfterRestore` is set, **every** scan is full and post-restore", and "the flag is cleared only when **a scan** commits with no failed message". A backfill is `scan(full: true, senderKeys: [X])`. Under both rules together it is a post-restore scan limited to sender X. If it succeeds, it clears `rescanAfterRestore`, and the claim pass (case 3) never runs for any other sender. The restored rows for those senders then duplicate on the next incremental scan, because their hashes differ and no further content match is allowed.
- **"Backfill never changes `lastScanAt`" clashes with post-restore.** Whether a backfill that is also a post-restore scan sets `lastScanAt` (left null since step 6) is undefined.
- **What single-flight does with a second call is undefined** (drop, queue or join).
  - If the build drops it, the backfill fired by re-enabling a sender while a resume scan is running is lost, and that sender's last 90 days are never imported.
  - Backfill failures are never retried: `lastScanAt` doesn't move, and the next incremental scan won't reach back 90 days.

**Proposed Rule text (AD-9 Scanning):**
> **Single-flight:** a call made while a scan runs is coalesced into one pending call (`full` is OR-ed, and `senderKeys` are unioned; an unrestricted call absorbs restricted ones), which runs when the current scan ends.
>
> **Backfill vs. restore:** while `rescanAfterRestore` is set, `senderKeys` is ignored and the scan is the unrestricted post-restore scan. Only an unrestricted scan may clear `rescanAfterRestore` or set `lastScanAt`.
>
> **Backfill retry:** a backfill with any failed message keeps its `senderKeys` in a pending set (in memory) and is retried on the next trigger.

---

## F5 [Medium-High]: "Committed" and "failed" are undefined, so `lastScanAt` can stall and `rescanAfterRestore` can stick forever

**Pair:** two readings of `lastScanAt = min(now, largest committed receivedAtMs, earliest failed receivedAtMs)`, "left unchanged when nothing committed", and "cleared only when a scan commits with no failed message".

- **Reading A:** "committed" means a new row was inserted. On a same-device restore, every inbox hash already matches, so nothing is inserted.
  - `lastScanAt` stays null, so every scan remains a full 90-day scan.
  - `rescanAfterRestore` is never cleared, so every scan keeps paying for the read-all-pages pass and stays exposed to case 3 claims.
  - The same happens in ordinary use. An incremental scan that sees only OTPs and duplicates never advances `lastScanAt`, so the window grows without bound during a quiet spell.
- **Reading B:** "committed" means the message was handled, including duplicates, no-match results, `-P` drops and invalid senders. This advances normally.
- **Two readings of "failed".**
  - A parse miss counted as "failed" pins `lastScanAt` to the first OTP in the window forever.
  - Treating only a `DataError` as "failed" behaves correctly.
- **Claims are unclassified.** Whether a claim (case 2 or 3) counts as committed is undefined.

**Proposed Rule text:**
> A message is **processed** once it reaches a terminal outcome: inserted, claimed, duplicate (`sourceHash` exists), dropped (`-P`, invalid `senderKey`, over 4000 chars) or unparsed. It is **failed** only when a repository write throws. Then `lastScanAt = min(now, max processed receivedAtMs, min failed receivedAtMs)`, unchanged when nothing was processed. `rescanAfterRestore` is cleared when an unrestricted scan reads every page of its window without a channel error and has no failed message, **even if nothing was inserted**.

---

## F6 [Medium]: Claim semantics are underspecified: "unclaimed" can't be detected, and the claimed row's origin and pairing order are open

**Pair:** the Epic 3 paste story vs. the Epic 3 inbox-import story (and the Epic 6 post-restore story).

- **"Unclaimed paste row" has no stored test.** Implementations will:
  - (a) recompute the paste hash from `sender` and `rawBody` and compare it with `sourceHash`;
  - (b) add a `claimedAt` column (a schema change the AD doesn't mention);
  - (c) treat every `origin = paste` row as unclaimed.

  Reading (c) lets a second, identical inbox message re-claim an already claimed row. That breaks "each row absorbs at most one message", and the first message's row is then resurrected as a new insert on the next scan.
- **Claim effects are unspecified.** Whether claiming changes `origin` (paste→sms), `status` (review→auto), `occurredAt` or `rawBody`/`sender` is undefined. `isImported` doesn't care, but the review queue and the "paste" award terms might, and two stories will choose differently.
- **Pairing order with identical bodies.** With identical bodies (k messages, k candidate rows), the pairing order is undefined. That gives nondeterministic `sourceHash`↔`occurredAt` pairing and flaky tests.
- **Case 3 tests `occurredAt`, which users can edit.** An sms row whose user-edited `occurredAt` falls outside the window is excluded and then duplicated.

**Proposed Rule text (AD-9 Content match):**
> Claiming replaces only `sourceHash`; it never changes `origin`, `status`, `occurredAt`, `rawBody` or `sender`. A row is **unclaimed** iff `origin = paste` and `sourceHash = pasteHash(sender, rawBody)` (case 2), or iff it is `origin = sms`, has a `sourceHash` absent from the fully read window, and has `createdAt` before the restore (case 3, which tests the original `receivedAtMs` stored as `smsReceivedAtMs`, not `occurredAt`). When several messages match several rows, pair them in `(receivedAtMs, id)` order with rows in `(createdAt, id)` order.

(If adding `smsReceivedAtMs` is unwanted, say instead that case 3 ignores the window test and matches on `senderKey` + `normalizeBody` + unmatched hash alone.)

---

## F7 [Medium]: The availability state has two writers and relies on unpersisted facts

**Pair:** `smsInboxAvailableProvider` ("derived from `appFlavor` and the permission state") vs. the Revocation rule ("the availability state becomes `denied`") vs. `requestSmsPermission()` ("in `data/`/`state/`").

- **Two writers.** Revocation makes the scan assign `denied`, so a derived provider gets a second writer. If the user had permanently denied the permission, re-derivation would say `permanentlyDenied` while the scan says `denied`. The UI then offers "Allow SMS", which calls a request that Android ignores silently.
- **Facts Android doesn't expose.** `permanentlyDenied` vs. never-asked, and `restricted`, can't be derived from Android at runtime. `shouldShowRequestPermissionRationale` is false in both "never asked" and "permanently denied", and "denied without showing a dialog" is a timing heuristic.
  - One story stores a "has asked" fact in `shared_preferences`, which breaks the Settings convention.
  - Another adds an `AppSettings` field.
  - A third uses `permission_handler`'s internal storage.

  The three give different states after a backup restore or a reinstall.
- **`restricted` latches with no exit.** `requestSmsPermission` "does nothing when `restricted`", so after the user enables restricted settings nothing re-derives the state and SMS stays off.
- **No single owner for `requestSmsPermission()`.** "`data/`/`state/`" allows two implementations.

**Proposed Rule text:**
> `SmsChannel` exposes `permissionStatus()` and `requestPermission()`, which return `{granted, rationale, dialogShownMs}`. A pure `classifySmsAvailability(flavorHasSms, apiLevel, installerIsStore, status, askedBefore)` in `domain/parsing/rules/` maps these to the five states. `askedBefore` is a new `AppSettings` field, `smsPermissionAsked` (default false), and step 6 of a restore does not restore it. `smsInboxAvailableProvider` is the only holder of the state and re-derives it on every app resume and after any channel error; no other code assigns it. `requestSmsPermission()` lives only in `SmsImportNotifier`. `restricted` and `permanentlyDenied` are re-checked on resume, so leaving system settings clears them.

---

## F8 [Low-Medium]: Nothing triggers the post-restore rescan, and step 6 has no stated write path for settings

**Pair:** the AD-11 import vs. the AD-9 Triggers list.

- **No trigger.** Step 6 sets `rescanAfterRestore`, but the trigger list (onboarding, resume, manual, pull-to-refresh, backfill) doesn't include restore completion. One story fires a scan after step 9 and another waits for the next resume. Tests that assert "restored rows claimed" will disagree.
- **No write path for step 6.** Step 6 writes `settings` under the AD-3 exception. It might go through `SettingsRepository` (its codec) or write raw `valueJson`. Writing raw rows bypasses the "`SettingsRepository` alone maps" convention, and the codecs drift apart.

**Proposed Rule text:**
> Add "**restore completion** (after step 9)" to Triggers. Step 6 writes settings only through `SettingsRepository` on the newly opened database.

---

## Checked and not raised

- The `min(now, …)` cap for future-dated messages, the 120 s overlap and duplicate idempotence are consistent.
- Export naming and cleanup can't cause cross-unit divergence. The timezone of the timestamp in the file name is cosmetic.
- Validation using the manifest `schemaVersion` instead of `PRAGMA user_version` is a lie-tolerance issue, not a divergence, because drift migrates from `user_version` anyway. Optionally require both to agree.
- The paste hash and `normalizeBody` split (raw for inbox, normalized for paste and matching) is consistent as written.
