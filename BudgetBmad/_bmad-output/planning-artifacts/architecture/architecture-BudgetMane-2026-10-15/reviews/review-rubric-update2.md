# Rubric review: spine update 2 (story reconciliation)

- **Spine:** `ARCHITECTURE-SPINE.md` (updated 2026-10-16, status final)
- **Against:** Stories 3.5, 3.7, 3.8, 3.9, 3.10 (`epics/epic-3-import-from-bank-sms.md`); 6.2, 6.4, 6.5 (`epics/epic-6-backup-restore-distribution.md`); Story 1.8 (`AppSettings`); Stories 4.4–4.6 (`awardsShelfOpenedAt`, `seenAt`, pause/resume); `implementation-readiness.md` finding 3; `epics.md` AD summaries.
- **Focus:** AD-9 (Kotlin channel, Scanning, Importing body normalisation, Flavors), AD-11 (Export, Validation, Import steps, Rollback, Startup recovery), Settings convention.

## Verdict

**Pass with fixes (CONCERNS).** Every row of readiness finding 3 is now reflected in the spine, and the cross-references inside the amended text resolve (AD-9 Sender rules → "AD-11 step 6" is the `applyRegistry()` step; AD-9 Guard → AD-11 restore flag; AD-3 and AD-8 exceptions → AD-11 Import). The amendments copied the stories faithfully, but in doing so they inherited gaps the stories also have. Four of them can lose or corrupt data, or duplicate a restored ledger, and two builders could easily resolve them differently:

1. A backfill scan can clear `rescanAfterRestore` (R1).
2. The order and atomicity of the step 2 copy and marker, and of the step 9 deletes, is unspecified (R2).
3. The live database is copied, and the file swapped, without handling WAL or journal files (R3).
4. A scan already in flight is not drained before the database closes (R4).

There is also one direct spine-vs-story contradiction outside the amended sections. AD-8 says `seenAt` drives the "new" badge, but Story 4.6 drives it from `awardsShelfOpenedAt` (C1). `epics.md` still carries the pre-amendment AD-9/AD-11 summaries in seven places (S1).

---

## Part 1: Reconciliation (spine vs stories)

### C1 (high): AD-8 says `seenAt` drives the "new" badge; Story 4.6 uses `awardsShelfOpenedAt`

**Where:** spine AD-8 *Unlocks* (line 132): "`seenAt` drives the celebration queue and "new" badge". Story 4.6 (epic-4 lines 260–267) shows NEW when `unlockedAt > awardsShelfOpenedAt` (any unlock when null), and sets `awardsShelfOpenedAt` on opening the Awards screen. The Settings convention (line 230) now lists `awardsShelfOpenedAt`, so the spine contradicts itself.

**Divergence:** Epic 4's celebration story (4.5) and shelf story (4.6) are built independently. One reads `seenAt`, the other the setting. A celebrated award then shows no NEW dot, or one never celebrated clears it.

**Fix:** AD-8 *Unlocks*: "`seenAt` drives only the celebration queue, and only `AwardRepository` writes it. The "NEW" badge is `unlockedAt > AppSettings.awardsShelfOpenedAt`, or any unlock when that is null. It is set only on opening the Awards screen."

### C2 (medium): revocation sets `denied` (spine, Story 3.9), but Story 3.8 re-reads the permission state

**Where:** AD-9 *Scanning → Revocation* (line 153): "the availability state becomes `denied`". Story 3.8 says "`smsInboxAvailableProvider` re-reads the permission state", while Story 3.9 says "the state becomes `denied`".

**Divergence:** after a revoke, the scanner may force `denied` while the provider computes `permanentlyDenied` (or `available` again, after a race). That gives two writers of one state.

**Fix:** "a channel error mid-scan stops the scan, keeps rows already imported, and makes `smsInboxAvailableProvider` re-read the permission state. The scanner never sets the state itself." Align Story 3.9's last AC.

### G1 (high): the `restricted` and `permanentlyDenied` inference needs persisted state that `AppSettings` doesn't list

**Where:** AD-9 *Flavors* (lines 170–172). Story 3.8 says `restricted` is inferred when "the **first** request returned denied without showing a dialog (`shouldShowRequestPermissionRationale` false before and after)". Android can't tell "never asked" from "permanently denied" (rationale is false in both cases), so `permanentlyDenied` and `restricted` both need a persisted "already requested" bit, or a remembered last result.

**Divergence:** one builder adds `shared_preferences` (the Settings convention forbids this in spirit), another adds an `AppSettings` field, and a third infers it per session and misclassifies after a restart. The spine's restricted rule also omits "first request", so a sideloaded user who denied twice is shown "Allow restricted settings" instead of "Open app settings".

**Fix:** add `smsPermissionRequested` (bool, default false) to the Settings convention, written only by `requestSmsPermission()`. In *Flavors*, define both states:
- `permanentlyDenied` = requested before, rationale false, not granted.
- `restricted` = API ≥ 33, non-store installer, first request, rationale false before and after.

Decide whether a restore copies this field from the backup or resets it in AD-11 step 6. The safe choice is to reset it, since it describes this device.

### G2 (medium): "unclaimed paste row" is defined only in Story 3.5

**Where:** AD-9 *Importing → Content match* case 2 (line 162). Story 3.5 defines it: "a paste row is unclaimed while its `sourceHash` still equals the paste hash recomputed from its `sender` and `rawBody`."

**Divergence:** the Story 3.9 builder (post-restore case) or a later refactor could add a `claimed` column (a schema change) or treat any `origin = paste` row as unclaimable.

**Fix:** append to case 2: "unclaimed = its `sourceHash` equals the paste hash recomputed from its stored `sender` and `rawBody`. Claiming needs no extra column."

### G3 (medium): `AppSettings` defaults are not all stated

**Where:** Settings convention (line 230) says "each field has a default" but gives none for `autoAdd`, `readSms`, `lastScanAt`, `onboardingDone`, and `periodStartDay` (its default 1 is stated only in AD-6). Story 1.8 likewise leaves `autoAdd`, `readSms` and `onboardingDone` without defaults, while Story 3.10's toggle is "default on".

**Divergence:** this matters for restored backups whose settings table lacks a key (for example a paste-only user who never reached the SMS step). The codec default then decides behaviour, and Story 1.8 and Story 3.10 can pick different values.

**Fix:** list the defaults inline: `periodStartDay` 1, `autoAdd` true, `readSms` false, `lastScanAt` null, `onboardingDone` false. Also add `smsPermissionRequested` false (G1).

### G4 (low): Story 1.8 lists 8 fields, the spine 10; Story 1.4's checklist ticks "every `AppSettings` field" against the spine

**Where:** Story 1.4 (epic-1 line 176) and Story 1.8 (line 300) vs the convention. `rescanAfterRestore` is "added by" Story 3.9 and `awardsShelfOpenedAt` by Story 4.6.

**Fix:** add one sentence to the convention: "Fields are added by the story that first needs them (the table is key/value, so no migration)." Or tag each field with its owning story. Story 1.4's checklist then ticks only the fields that exist at that point.

### G5 (low): a user re-enable of a removed sender is not stated

**Where:** AD-9 *Sender rules*: "Removing a rule sets `disabledAt`, so it never returns." Stories 3.4 and 3.7 let the user re-enable it, clearing `disabledAt`.

**Fix:** "...so `applyRegistry()` never re-adds it. Only a user add of the same `senderKey` clears `disabledAt`."

### R-readiness (low): the readiness doc doesn't mark finding 3 resolved

All seven rows of the table are now in the spine:
- 3.8: `permanentlyDenied` and `afterId`
- 3.9: the `lastScanAt` formula and content dedupe
- 3.5: `normalizeBody`
- 6.2: `HHmmss`
- 6.4: marker, rollback copy and recovery
- 1.8 / 4.6: the new settings

**Fix:** add "Resolved 2026-10-16 (spine AD-9, AD-11, Settings convention)" under finding 3, as findings 1 and 2 have.

### S1 (medium): stale AD-9/AD-11 summaries in `epics.md`

`epics.md` is what a story author reads first. Each of these lines now contradicts the spine:

| Line | Stale text | Spine now |
| --- | --- | --- |
| 134 | `AppSettings` list lacks `rescanAfterRestore` | Includes `rescanAfterRestore` (default false) |
| 143 | `SmsChannel` input `{senderKeys, sinceMs}`, "ascending" | `{senderKeys, sinceMs, afterId?}`, ordered by `(receivedAtMs, id)`, same-ms `afterId` skip, `SecurityException` → channel error |
| 147 | `scan(full)`; "`lastScanAt` = largest `receivedAtMs` returned" | `scan(full, senderKeys?)`; Guard; `lastScanAt = min(now, largest committed, earliest failed)`, unchanged when nothing commits; Backfill; Post-restore; Revocation |
| 148 | paste hash over `body` | paste hash over `normalizeBody(body)`; inbox hash over the raw body |
| 150 | states `unavailable \| available \| denied \| restricted` | adds `permanentlyDenied`; only `requestSmsPermission()` asks |
| 153 | `yyyyMMdd-HHmm` | `yyyyMMdd-HHmmss`; leftover-target delete; temp cleanup; the Validation bullet is missing |
| 154 | 7-step import order | 9 steps (adds restore flag, copy + marker, and the delete step), plus Rollback and Startup recovery |

**Fix:** rewrite these bullets as one-line pointers ("see spine AD-9 *Scanning*") rather than restating them. That stops the summary going stale again.

---

## Part 2: Rubric (amended sections)

### R1 (high): a backfill scan can clear `rescanAfterRestore`, which then duplicates restored rows

**Where:** AD-9 *Scanning → Backfill* (line 151) and *Post-restore* (line 154): "the flag is cleared only when a scan commits with no failed message."

**Scenario:** the user restores on a new phone where SMS were transferred (`receivedAtMs` shifted). Before the resume scan wins the single-flight lock, they add a sender, and backfill runs `scan(full: true, senderKeys: [X])`. Per *Post-restore* it is "full and post-restore", it commits cleanly, and it clears the flag. It never touched other senders. Backfill doesn't change `lastScanAt`, so it is still null, and the next scan runs full but **without** case-3 matching. Every restored inbox row whose hash shifted is imported again as a duplicate.

**Fix:** "Only a scan without `senderKeys` clears `rescanAfterRestore`. While the flag is set, a backfill call runs as an unfiltered post-restore scan (or is deferred until the flag clears)." Add a Story 3.9 test: restore, backfill one sender, then a full scan, with no duplicates.

### R2 (high): the order inside AD-11 steps 2 and 9, and recovery's preconditions, can revert a good restore or restore a partial copy

**Where:** AD-11 Import steps 2 and 9, and *Startup recovery* (lines 194, 201, 203).

- Step 2 doesn't order "copy" before "write marker". Suppose a builder writes the marker first and the app is killed mid-copy. Recovery then "puts `restore-backup.sqlite` back" over the intact original with a truncated file.
- Step 9 doesn't order its two deletes. If the copy is deleted first and the app dies, the marker exists with no copy, and recovery has nothing to restore. The spine doesn't say what to do then.
- *Rollback* puts the copy back but never says to delete the marker and copy afterwards. The next launch then runs recovery again and shows the false notice "restore didn't finish".

**Fix:**
- Step 2: "copy completes and is flushed (fsync), then the marker is written."
- Step 9: "delete the marker first, then `restore-backup.sqlite`. A failure deleting the copy is ignored, and a stray copy with no marker is deleted at launch."
- Recovery: "if the marker exists but the copy is missing or fails `PRAGMA integrity_check`, keep the current database, delete the marker, and tell the user."
- Rollback: "after a successful put-back, delete the marker and the copy."

### R3 (high): live-database copy and file swap ignore WAL and journal sidecar files

**Where:** AD-11 step 2 ("copy the current database"), step 4 ("swap the file"), *Rollback* and *Startup recovery* ("put … back").

The database is still open at step 2. A plain `File.copy` of the main file misses committed pages that are still in `-wal`. Likewise, swapping only the main file while an old `-wal` or `-shm` remains lets SQLite replay the old WAL onto the new file, which corrupts it. Export already avoids this by using `VACUUM INTO`, but import does not.

**Fix:**
- Step 2: "make the copy with `VACUUM INTO '<appdir>/restore-backup.sqlite'`" (the same mechanism as Export).
- Steps 4, Rollback and Recovery: "delete any `-wal`, `-shm` and `-journal` siblings of the target before moving a file into place."

### R4 (high): an in-flight scan isn't drained before step 3 closes the database

**Where:** AD-11 step 1 sets the flag, and AD-9 *Guard* checks it only when a scan **starts**.

**Scenario:** the resume scan is mid-paging when the user confirms a restore. Step 3 closes the database under it, or worse, its final `lastScanAt` write lands after step 6 has cleared `lastScanAt`. Then the post-restore rescan's incremental window is wrong. The flag clears only on a full scan, but `lastScanAt` is no longer null, which hides the bug.

**Fix:** step 1: "...then await `SmsImportNotifier`'s single-flight lock (any running scan finishes or aborts) before step 2. The restore holds that lock until step 9 or rollback ends."

### R5 (medium): rollback scope covers steps 7–9 and omits re-opening, invalidating and clearing the flag

**Where:** AD-11 *Rollback* (line 202): "a failure after step 4 begins".

- A failure in step 9 (a file delete), after the evaluator has already run against the restored data, would roll back a successful restore.
- Rollback doesn't say to close the new database, re-open the old one, invalidate providers, or clear the restore-in-progress flag.
- **The flag is never cleared anywhere in the spine.** Neither step 9 nor rollback mentions it, so a literal implementation leaves the scan guard and celebration queue blocked until the process dies.

**Fix:**
- Rollback scope: "a failure in steps 4–6".
- Rollback actions: "close whatever is open, put the copy back (R3), re-open, invalidate all providers, resume the evaluator, clear the restore flag, delete marker and copy (R2)."
- Add to step 9 (or a new step 10): "clear the restore-in-progress flag."
- Steps 7–9 failures are logged, not rolled back.

### R6 (medium): `lastScanAt` uses "committed", but which messages are committed is undefined

**Where:** AD-9 *Scanning → `lastScanAt`* (line 150).

These messages are processed without inserting a row:
- dropped `-P` and invalid-sender messages
- unparseable bodies
- `sourceHash` no-ops (already imported, or ignored)
- content-match claims

Builders will differ on whether they count as committed. If only inserts count, a sender whose messages never parse (a `generic` bank with an unknown format) keeps `lastScanAt` null, and every scan becomes a 90-day full scan. A rescan where everything is already imported never advances.

**Fix:** "committed = the message was fully handled: inserted, claimed, a `sourceHash` no-op, or deliberately dropped (`-P`, invalid key, unparseable). Failed = an exception while importing." Story 3.9 should test it: an all-duplicates rescan advances `lastScanAt`.

### R7 (medium): Validation doesn't tie the manifest `schemaVersion` to the database's own version

**Where:** AD-11 *Validation* (line 191).

The manifest is checked, but step 5 migrates according to the database's `PRAGMA user_version`. A hand-edited or mismatched manifest (manifest 1, database 3) passes validation, and the "newer than the app" check is then bypassed.

**Fix:** add "or the database's `PRAGMA user_version` differs from the manifest `schemaVersion`". Also name the eight v1 tables once (Structural Seed), since Story 6.4 says "eight" and the spine says "any v1 table".

### R8 (low): Kotlin paging needs a cursor when the last row of a page was skipped

**Where:** AD-9 *Kotlin channel* (line 142) and *Paging* (line 149).

The over-4000-character skip happens after the 1500 cap. A page can then end on a skipped row, or in the extreme come back empty with `truncated = true`. Dart's "last message's `receivedAtMs` and `id`" then re-reads rows, or has nothing to page from, so it loops forever or stops.

**Fix:** the channel returns `nextSinceMs` and `nextAfterId` (the cursor of the last row it **examined**) whenever `truncated` is set, and Dart pages from that. Also state that `id` is the provider's integer `_id`, compared numerically.

### R9 (low): backfill failures are never retried

**Where:** AD-9 *Backfill*.

Backfill "never changes `lastScanAt`". A message that fails during a backfill and is older than `lastScanAt` is never seen again by incremental scans, which contradicts the retry promise in *`lastScanAt`*.

**Fix:** either accept this explicitly ("a failed backfill message is retried only by the next full or backfill scan"), or have a failed backfill re-arm itself, for example a retry on the next resume.

### R10 (low): `readSms` reconciliation and step 6 atomicity aren't explicit

**Where:** AD-11 step 6.

"Reconcile `readSms` with the actual permission and flavor" leaves the rule open. Step 6 also writes `settings` and `sender_rules` (two repositories) with no stated transaction.

**Fix:** "`readSms := restored.readSms && smsInboxAvailable == available`. Step 6's writes run in one `db.transaction`." Also state that `onboardingDone` and the other settings come from the backup (Story 6.5 relies on this).

### R11 (low): Export details that cross units

**Where:** AD-11 *Export*.

The file-name timestamp and the `exportedAt` encoding aren't fixed (local vs UTC; ISO string vs epoch ms).

**Fix:** "file name in device-local time; `exportedAt` UTC epoch ms."

### Checked and consistent

- **Cross-references:** AD-9 → "AD-11 step 6" matches the `applyRegistry()` step. AD-9 Guard → AD-11 step 1 flag. AD-3 and AD-8 exceptions → AD-11 Import. AD-10 → AD-13.
- **Stories match the spine:** Story 6.4's numbered steps 1–9 match the spine word-for-word, and Story 6.2 matches Export. Story 3.8 matches the Kotlin channel apart from G1. Story 3.5's normalised paste hash matches `normalizeBody`. Story 3.9's `lastScanAt` and post-restore criteria match, apart from R1 and R6.
- **Prevented divergences:** the content-match cases 1–3 with one-to-one claiming do prevent the inbox-to-inbox collapse from readiness finding 1. The validation-before-change rule does prevent half-reading newer or corrupt archives (strengthen it per R7).
