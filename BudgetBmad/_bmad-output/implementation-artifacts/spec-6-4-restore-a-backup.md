---
title: 'Story 6.4: Restore a backup'
type: 'feature'
created: '2026-10-25'
status: 'done'
baseline_revision: '7294d97bc9fd7868f8e0e106d71db11f2031bc9c'
review_loop_iteration: 0
followup_review_recommended: true
context:
  - '{project-root}/BudgetBmad/_bmad-output/implementation-artifacts/epic-6-context.md'
  - '{project-root}/BudgetBmad/_bmad-output/planning-artifacts/architecture/architecture-BudgetMane-2026-10-15/ARCHITECTURE-SPINE.md'
warnings: [oversized]
deferred:
  - summary: >-
      The production drift_flutter connection (background isolate) is never closed, swapped and reopened in a test.
    evidence: |-
      Every restore test opens AppDatabase(NativeDatabase(file)) in the test isolate. The real _Host closes
      slot.current.executor (a DatabaseConnection.delayed over drift_flutter's isolate) and renames the backup
      onto the path before AppDatabase.open() reopens it. Settle with the Story 6.6 device run: export, restore
      on a second device, then kill mid-restore and relaunch.
    location: >-
      lib/state/commands/restore_command.dart (_Host.closeDatabase / openDatabase)
    severity: medium (unverified)
---

<intent-contract>

## Intent

**Problem:** Story 6.2 lets the user export a backup zip, but nothing can read one back, so a new phone or a wiped install cannot get the user's bars, XP, streaks and awards back (FR35, AD-11).

**Approach:** Add a "Restore a backup" row to the Backup screen. It picks a zip, validates it before anything changes, asks for a blocking replace-all confirmation, and then shows a full-screen, non-dismissible "Restoring…" screen while `BackupService.restore` runs AD-11's nine import steps in fixed order through a `RestoreHost` that the state layer implements (flag, drain lock, evaluator, database swap, provider invalidation). Success lands on Home. Failures roll back as AD-11 says, and `BackupService.recoverOnLaunch()` in `main()` repairs an interrupted restore before the database opens.

## Boundaries & Constraints

**Always:**
- Validation runs before step 1 and changes nothing. A refused archive leaves no extracted file behind.
- The steps run exactly in AD-11 order 1→9.
- Restore replaces every table, `award_unlocks` included. Nothing is merged.
- HP, XP, levels and streaks are recomputed from the restored ledger and never written (AD-2).
- `restoringProvider` is set and cleared only through `RestoreHost.setRestoring`, which only `BackupService.restore` calls.
- `BackupService`, `restoringProvider`, `SmsImportNotifier` (the drain lock) and `AwardEvaluator` are never disposed or invalidated by a restore.
- The evaluator resumes only after the first snapshot built from the restored database has loaded. It never evaluates a pre-restore snapshot against the restored `award_unlocks`.
- Bar damage does not animate the jump from the old data to the restored data. The restored snapshot is a new baseline, like a cold start.
- Rollback, startup recovery, marker and copy follow AD-11 exactly. All restore files live beside the database file: `restore-backup.sqlite.tmp`, `restore-backup.sqlite`, `restore-in-progress` and `restore-incoming.sqlite`.
- Every outcome shows localized text, with keys prefixed `backup*`.
- UI DoD: `Semantics` and TalkBack labels, 200% text scale without overflow, theme-token contrast, and the back gesture consumed while restoring.
- Platform plugins and `dart:io` stay in `data/` (architecture test).

**Never:**
- No merge or partial restore.
- No change to `PendingStore` and no `clearPending` call. No platform-channel call in step 6.
- No drift schema change or `schemaVersion` bump.
- No new pub package. Making the already-locked transitive `sqlite3` a direct dependency, at its locked version, is allowed. `sqlite3_flutter_libs` is never added.
- No `INTERNET`.
- No onboarding entry point (Story 6.5).
- No edits to `BudgetBmad/` (except this spec), `.claude/` or `graphify-out/`.

## I/O & Edge-Case Matrix

| Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----------|--------------|---------------------------|----------------|
| Happy path | valid v2 zip, user confirms | Restoring screen, steps 1–9, Home tab selected, "Backup restored" snackbar; DB holds exactly the backup's rows (settings reconciled) | — |
| Older schema | manifest `schemaVersion` 1, DB `user_version` 1 | accepted; step 5 migrates 1→2 | — |
| Newer | `schemaVersion` 3 | `backupRestoreNewer` snackbar; nothing changes; no confirmation | refused before step 1 |
| Not a backup | not a zip; zip missing `manifest.json` or `budgetmane.sqlite`; manifest not JSON object; `format` ≠ 1; `schemaVersion` missing / non-int / < 1; DB fails `integrity_check`; `user_version` ≠ manifest; any of the 8 v1 tables missing | `backupRestoreInvalid`; nothing changes | refused before step 1 |
| Cancel | picker returns nothing, or Cancel / back on the confirmation | nothing changes, no snackbar; extracted file deleted | — |
| Capture off | step-1 capture state is `off`/`unavailable`/loading/error; backup `readSms` true | restored `readSms` false, `notificationAccessAsked` false | — |
| Capture available | step-1 state `available`; backup `readSms` true | `readSms` stays true; `notificationAccessAsked` false; mirror pushes restored active keys | — |
| Fail steps 1–3 | e.g. `VACUUM INTO` throws | DB untouched; `.tmp`/copy/marker deleted; reopened+invalidated if closed; evaluator resumed; lock released; flag cleared | `backupRestoreFailed` |
| Fail steps 4–6 | e.g. open/migrate throws | close, delete sidecars, rename copy back, reopen, invalidate, resume, delete marker then copy, release, clear | `backupRestoreFailed` |
| Put-back fails | rename of copy back throws | copy + marker kept; flag stays set and evaluator paused; lock released; Restoring screen turns into the restart message (no way out but leaving the app) | `backupRestoreRestart` |
| Fail steps 7–9 | e.g. invalidation hook throws | restore kept; remaining steps still attempted; Home shown | `backupRestoreFinishFailed` |
| Marker present at start | earlier put-back failed this session | restore not started | `backupRestoreRestart` |
| Killed mid-restore | marker + valid copy on launch | sidecars deleted, copy renamed over DB, marker then copy deleted; `backupRestoreInterrupted` snackbar on first screen | — |
| Killed, bad copy | marker + missing/corrupt copy | current DB kept; marker and copy deleted; no notice | — |
| Leftovers, no marker | `.tmp`, copy or incoming file on launch | deleted quietly | — |

</intent-contract>

## Code Map

- `lib/data/backup/backup_service.dart` -- Story 6.2 export. The constructor takes `AppDatabase _db` and `tempDirectory`. Change it to a database getter (`AppDatabase Function()`) so the service never holds a stale instance, and add `databaseFile`. Keep the `_deleteQuietly` and `DataError`-wrapping idioms. Callers: `lib/state/backup/backup_export_provider.dart:15-20` and `test/data/backup/backup_service_test.dart`.
- `lib/state/backup/backup_export_provider.dart` -- `backupServiceProvider` currently uses `ref.watch(databaseProvider)`. That would dispose the service on invalidation, so switch to `() => ref.read(databaseProvider)`. The single-flight notifier and the sealed-result pattern are the model for the restore notifier.
- `lib/data/db/app_database.dart:36` -- `AppDatabase.open()` uses `driftDatabase(name: 'budgetmane')`. drift_flutter 0.3.1 puts the file at `getApplicationDocumentsDirectory()/budgetmane.sqlite` (`drift_flutter-0.3.1/lib/src/native.dart` `databaseFile()`). Add `static Future<File> databaseFile()` returning that path, and keep `open()` unchanged.
- `lib/state/database_provider.dart` -- today a throwing `Provider<AppDatabase>`. About 40 tests use `databaseProvider.overrideWithValue(db)`; keep that working.
- `lib/main.dart:63-100` -- `bootstrap(db, {overrides})` overrides `databaseProvider` and keeps the mirror, the importer and the evaluator listened. `main()` opens the DB at line 33, which is where `recoverOnLaunch` goes (before `AppDatabase.open()`). `BudgetManeApp.home` at lines 135-143 is where the interrupted-restore notice wraps.
- `lib/state/backup/restoring_provider.dart` -- the flag. Update its doc to say that only `BackupService.restore` sets it, through `RestoreHost`.
- `lib/state/sms/sms_import_notifier.dart:451-468` -- `runExclusive(body)` waits for a running drain and holds the lock for `body`. Hold it from a `RestoreHost` with a completer-gated body; no change to the notifier. `drain()` at line 172, the guard at lines 403-425, and the restoring listener at lines 116-118 (a rerun after the flag clears).
- `lib/state/award_evaluator.dart:64-81` -- `pause()` (awaits the in-flight evaluation) and `resume()` (the last resume schedules one run on `_latest`). The listener keeps `_latest` updated while paused, but loading states are ignored.
- `lib/state/game_snapshot_provider.dart:58-82` -- uses `source.value`, so a stream provider rebuilt after invalidation (AsyncLoading that still holds the old value) yields a stale `AsyncData`. Return `AsyncLoading` while any source `isLoading`, so the first `AsyncData` after a swap is fresh data.
- `lib/state/budget/bar_changes_provider.dart:46-60` -- invalidate `barChangesProvider` (and `userLedgerEditsProvider`) in step 7, so the restored snapshot becomes the baseline (`before == null`).
- `lib/state/settings/settings_provider.dart:37-46` -- `SettingsNotifier.adopt(settings)` sets already-saved settings without writing. Step 7 adopts the reconciled settings (never invalidate `settingsProvider`: defaults would flash `onboardingDone=false`).
- `lib/data/repositories/settings_repository.dart` (`load`/`save`) and `lib/data/repositories/sender_repository.dart:56` (`applyRegistry`) -- what step 6 calls over the newly opened DB (the AD-3 exception).
- `lib/state/sms/sms_capture_available_provider.dart` -- capture is available iff `AsyncData` holding `SmsCaptureAvailable`.
- `lib/state/sms/sms_sender_mirror_provider.dart` -- re-pushes on rebuild after DB invalidation (watches `activeSenderKeysProvider` → `senderRepositoryProvider` → `databaseProvider`). Nothing to change.
- `lib/ui/overlays/celebration_host.dart:55,115` -- already blocks on `restoringProvider`.
- `lib/ui/screens/backup/backup_screen.dart` -- add the Restore row under Export in the same `PrefGroup`. Snackbar margin pattern at lines 33-56. Capture the messenger, both navigators and `ShellNavigation.maybeOf(context)` before the first await.
- `lib/ui/shell/shell_navigation.dart` (`selectTab`), `lib/ui/shell/registrations.dart:57` (`TabId.home`) -- "then Home": pop the restoring route, pop the tab navigator to its first route, and select Home.
- `lib/ui/screens/budget_detail/budget_detail_screen.dart:125-150` -- the `showDialog<bool>` + `AlertDialog` confirmation pattern.
- `lib/ui/screens/onboarding/onboarding_screen.dart:76` / `lib/ui/shell/app_shell.dart:88` -- `PopScope(canPop: false)` pattern.
- `lib/data/backup/backup_delivery.dart` -- the interface-plus-plugin pattern for the new picker. `file_picker` 13.1.0: `FilePicker.pickFile(type: FileType.any)` returns `PlatformFile?` (null = cancel); `PlatformFile.xFile.saveTo(path)` copies a `content://` pick.
- `sqlite3` 3.7.1 (locked): `sqlite3.open(path, mode: OpenMode.readOnly)`, `db.select('PRAGMA integrity_check')`, `db.userVersion`, `sqlite_master`, `db.close()` (`dispose()` is deprecated in 3.7.1).
- `archive` 4.5.2: `ZipDecoder().decodeStream(InputFileStream(path))`, `archive.findFile(name)`. Story 6.2 already writes with `ZipFileEncoder`.
- `lib/domain/backup/model/backup_manifest.dart` -- `currentFormat = 1`. Validation constants go in a new domain rule.
- Domain game rules for the round-trip check: `hp`/`maxHp` via `deriveBudgetViews(snapshot)` (`lib/state/budget/budget_views_provider.dart`), `periodStreak` and `logStreak(snapshot)` in `lib/domain/game/rules/terms.dart:283,499`, `totalXp(snapshot, now)` in `xp.dart:56`, `level(totalXp)` in `level.dart:18`.
- Test support: `test/support/test_database.dart`, `fixed_clock.dart` (`FixedClock`, `ist`), `fake_sms_channels.dart` (`FakeSmsChannel.pending/fetches/pushes`, `fakeSmsChannelOverrides`, `availableStatus`), `onboarded.dart`. The `test/ui/screens/backup_screen_test.dart` harness. File DBs: `AppDatabase(NativeDatabase(file))` in a `Directory.systemTemp.createTemp` dir.

## Tasks & Acceptance

**Execution:**
- `pubspec.yaml` / `pubspec.lock` -- add `sqlite3: ^3.7.1` under dependencies, then run `flutter pub get`. The lock entry changes to `direct main` with the same version and sha. This is needed for read-only validation without opening an `AppDatabase` (which would migrate).
- `lib/domain/backup/rules/check_manifest.dart` -- `ManifestCheck checkManifest(Object? json, int appSchemaVersion)`. It returns sealed `ManifestAccepted(schemaVersion)` / `ManifestNewer` / `ManifestInvalid`, using the matrix rules: non-map, `format` ≠ 1 or not an int, `schemaVersion` missing, non-int or < 1 → invalid; greater than `appSchemaVersion` → newer. `appVersion` and `exportedAt` are ignored.
- `lib/domain/backup/model/restore_outcome.dart` -- `enum RestoreOutcome { restored, restoredWithErrors, rolledBack, needsRestart }` and `enum RestoreRefusal { newer, invalid }`.
- `lib/data/backup/restore_host.dart` -- `abstract interface class RestoreHost`:
  - `void setRestoring(bool)`
  - `Future<void> holdDrainLock()`, `void releaseDrainLock()`
  - `Future<void> pauseEvaluator()`, `void resumeEvaluator()`
  - `bool captureAvailable()`
  - `Future<void> closeDatabase()`
  - `Future<AppDatabase> openDatabase()` (opens and migrates; the new instance becomes current)
  - `Future<void> invalidate(AppSettings? adopted)`
  - `void drain()`

  Each method gets a one-line doc naming its AD-11 step.
- `lib/data/backup/backup_file_picker.dart` -- a `BackupFilePicker` interface (`Future<bool> pickZip(String destinationPath)`: true = copied, false = cancelled; throws on platform failure) and `PluginBackupFilePicker` over `file_picker`.
- `lib/data/backup/backup_service.dart`:
  - `BackupService(AppDatabase Function() database, {required tempDirectory, required Future<File> Function() databaseFile})`.
  - `Future<RestoreCandidate?> prepareRestore(Future<bool> Function(String zipPath) pick)`. It works in `<temp>/backup-restore/` (wiped before and after). It extracts `budgetmane.sqlite` to `restore-incoming.sqlite` beside the DB and validates it. It returns null on cancel and throws `BackupRefused(RestoreRefusal)` on refusal or on any read failure of the picked file (`invalid`), deleting the incoming file first. `RestoreCandidate` exposes `discard()`.
  - `Future<RestoreOutcome> restore(RestoreCandidate, RestoreHost, Clock)`. It runs steps 1–9 and the rollbacks exactly as AD-11 and the matrix say, and never throws: failures are logged with `debugPrint` in debug builds only. It returns `needsRestart` without starting when the marker already exists. Writes are fsynced (`RandomAccessFile.flush`) before the renames, and the marker is written after the copy's rename.
  - `static Future<bool> recoverOnLaunch(File databaseFile)`. It returns true only when it put the copy back, and handles the matrix's leftover cases.
- `lib/state/database_provider.dart` -- add `final class DatabaseSlot { AppDatabase current; final AppDatabase Function() open; }`, a `databaseSlotProvider` (throws unless overridden), and `List<Override> databaseSlotOverrides(DatabaseSlot slot)`. That function overrides the slot and `databaseProvider` with `(ref) => ref.watch(databaseSlotProvider).current`, so `ref.invalidate(databaseProvider)` picks up a swapped instance. `databaseProvider` keeps its current definition.
- `lib/state/commands/restore_command.dart`:
  - `backupFilePickerProvider`.
  - `backupRestoreProvider`, a `NotifierProvider<BackupRestoreNotifier, RestorePhase>` with `enum RestorePhase { idle, ready, restoring, needsRestart }`.
  - `Future<RestorePick> pick()`, with sealed results `RestorePickCancelled` / `RestorePickRefused(RestoreRefusal)` / `RestorePickReady`. It holds the candidate and refuses while an export or restore runs.
  - `Future<void> discard()`.
  - `Future<RestoreOutcome> restore()`.
  - A private `RestoreHost` implementation over the slot (closeDatabase → `slot.current.close()`; openDatabase → `slot.current = slot.open()` then a `SELECT 1` to run migrations), `restoringProvider`, `smsImportNotifierProvider.notifier.runExclusive` (completer-gated), `awardEvaluatorProvider.notifier`, and `smsCaptureAvailableProvider`. `invalidate`:
    - `ref.invalidate(databaseProvider)`, `barChangesProvider` and `userLedgerEditsProvider`;
    - `settingsProvider.notifier.adopt(adopted)` when it is non-null;
    - then await the first `AsyncData`/`AsyncError` of `gameSnapshotProvider`.
- `lib/state/game_snapshot_provider.dart` -- return `AsyncLoading` while any source `isLoading` (after the error check), and update the doc.
- `lib/state/backup/backup_export_provider.dart` -- the service built with the getter and `AppDatabase.databaseFile`.
- `lib/state/backup/restore_interrupted_provider.dart` -- `NotifierProvider<…, bool>` with `markInterrupted()` and `consume()` (returns and clears).
- `lib/main.dart` -- `main()` awaits `BackupService.recoverOnLaunch(await AppDatabase.databaseFile())` (debug-log and continue on throw) before `AppDatabase.open()`, then marks `restoreInterruptedProvider` when it returns true. `bootstrap` uses `databaseSlotOverrides(DatabaseSlot(db, open: reopen))` with `reopen` defaulting to `AppDatabase.open`, and `home` is wrapped in `RestoreInterruptedNotice`.
- `lib/ui/screens/backup/restore_interrupted_notice.dart` -- wraps a child. After the first frame it calls `consume()` and shows the `backupRestoreInterrupted` floating snackbar once.
- `lib/ui/screens/backup/restore_confirm_dialog.dart` -- `showRestoreConfirmDialog(context) → Future<bool>`: an `AlertDialog` titled `backupRestoreConfirmTitle`, with the body `backupRestoreConfirmBody` ("Restoring replaces everything on this phone.") plus `backupRestoreConfirmSms`, and the buttons `backupRestoreCancel` / `backupRestoreConfirm`. The barrier is not dismissible; back = cancel.
- `lib/ui/screens/backup/restoring_screen.dart` -- a full-screen route (`PageRouteBuilder`, opaque, root navigator) under `PopScope(canPop: false)`. It watches `backupRestoreProvider`: a spinner plus `backupRestoring` (a live-region `Semantics`), or the `backupRestoreRestart` message when `needsRestart`.
- `lib/ui/screens/backup/backup_screen.dart` -- the Restore row (`static const Key restoreRowKey`, icon `PhosphorIconsRegular.clockCounterClockwise`). Flow: pick → refusal snackbar, or confirm → push restoring route → `restore()`. Then by outcome: restored or restoredWithErrors → pop the route, pop the tab to root, select `TabId.home`, and show the `backupRestored`/`backupRestoreFinishFailed` snackbar. rolledBack → pop the route and show `backupRestoreFailed`. needsRestart → the route stays.
- `lib/l10n/app_en.arb` + `flutter gen-l10n` -- add these keys, each with a description: `backupRestore` "Restore a backup", `backupRestoreConfirmTitle` "Restore this backup", `backupRestoreConfirmBody`, `backupRestoreConfirmSms` "SMS imported after this backup was made won't come back. You can paste them again.", `backupRestoreConfirm` "Restore", `backupRestoreCancel` "Cancel", `backupRestoring` "Restoring…", `backupRestored` "Backup restored", `backupRestoreNewer` (exact AC copy), `backupRestoreInvalid` "This file isn't a BudgetMane backup.", `backupRestoreFailed` "Couldn't restore the backup. Nothing was changed.", `backupRestoreRestart` "Couldn't finish restoring. Close and reopen BudgetMane to get your data back.", `backupRestoreFinishFailed` "Backup restored, but something went wrong. Restart BudgetMane if anything looks off.", `backupRestoreInterrupted` "The last restore didn't finish. Your data is as it was before it started."
- `CREDITS.md` -- add any new UI file that copies GymMane layout under the existing settings-layout bullet (only if it carries the header).
- `test/domain/backup/check_manifest_test.dart` -- every manifest row of the matrix.
- `test/data/backup/backup_restore_test.dart` -- real file DBs in a temp dir and a recording fake `RestoreHost`:
  - the host calls arrive in the exact step order;
  - every refusal row leaves the DB bytes and directory listing unchanged;
  - the 1–3, 4–6, put-back and 7–9 failure rows, plus marker-present;
  - the **kill test**: `openDatabase` never completes, so `restore` is left pending after the swap; then `recoverOnLaunch` returns true and the original rows read back intact;
  - the recovery rows for a bad copy and for leftovers;
  - an exported v2 zip passes validation;
  - a v1 file DB (via `schemaVersion` 1 + `user_version` 1) migrates.
- `test/data/backup/backup_service_test.dart` -- adapt to the new constructor.
- `test/state/commands/restore_round_trip_test.dart`:
  - install A: in-memory DB with categories, two budgets (one `carryPenalty`), limits, a reset and transactions across several periods. Run the evaluator to unlock at `FixedClock`/`ist`, then export through `BackupService`.
  - install B: a file DB in a slot with different rows and unlocks, the same clock and zone, and fake channels (capture available, one pending SMS whose `sourceHash` is in the backup and one new).
  - After `restore()`, assert:
    - every budget's `hp`, `maxHp` and `periodStreak`, plus `totalXp`, `level` and `logStreak`, equal A's;
    - the `award_unlocks` rows equal A's;
    - no B-only row remains;
    - `restoringProvider` is false, the drain ran (the new SMS imported, the duplicate skipped), the mirror pushed the restored keys, and the evaluator was paused across the swap (no unlock written between steps 1 and 7).
- `test/state/commands/restore_command_test.dart` -- the capture-off reconcile, cancel/discard, busy, and `restorePhase` transitions.
- `test/state/game_snapshot_provider_test.dart` -- add: after invalidating `databaseProvider` over a swapped slot, no `AsyncData` holds pre-swap rows.
- `test/ui/screens/backup_screen_test.dart`:
  - the Restore row appears under Export;
  - the newer and invalid snackbars;
  - the confirmation copy; Cancel changes nothing;
  - confirm shows "Restoring…", back is consumed, then Home is selected with the "Backup restored" snackbar;
  - rolledBack shows `backupRestoreFailed`; needsRestart keeps the restart screen;
  - 200% text scale for the dialog and the restoring screen.

  Fake the notifier by overriding `backupRestoreProvider`.
- `test/main_test.dart` -- `bootstrap` still works, and `databaseProvider` resolves through the slot.

**Acceptance Criteria:**
- Given the Backup screen, when the user taps Restore and picks a valid zip, then a blocking confirmation reading "Restoring replaces everything on this phone." shows before anything changes.
- Given the user confirms, when restore runs, then a full-screen non-dismissible "Restoring…" screen consumes back, `BackupService` performs AD-11 steps 1–9 in order, and the app then shows the Home tab.
- Given an export from install A and a restore onto a fresh install B with the same fixed clock and zone, when compared, then every budget's HP, max HP and period streak, total XP, level, `logStreak` and the award unlocks are identical, and no pre-restore row of B survives.
- Given messages pending on the device at restore, when the restore ends, then `drain()` runs once and imports the new ones, while one whose `sourceHash` is in the backup is skipped.
- Given the app is killed between the swap and the migration, when it next launches, then `recoverOnLaunch` restores the pre-restore database and the first screen shows the "restore didn't finish" notice.

## Spec Change Log

## Review Triage Log

### 2026-10-25 — Review pass
- verdicts: 44 findings — high 0, medium 3, low 26, false 9, maybe-false 6
- findings:
  - `[medium]` `[patch]` (verification-gap 1) failed restore never driven through the real `_Host`; a broken reopen/invalidate/lock/flag on rollback would pass every test — added a real-host step 4–6 failure test in `restore_command_test.dart` (outcome, open DB with original rows, flag cleared, drain reaches the channel).
  - `[low]` `[patch]` (verification-gap 2) `databaseFile()` and drift_flutter's own path are two calculations — `AppDatabase.open()` now passes `DriftNativeOptions(databasePath:)` from `databaseFile()`.
  - `[low]` `[patch]` (verification-gap 3) recovery → `markInterrupted` wiring only in `main()`, untested — moved into `bootstrap(restoreInterrupted:)` with a `main_test` case.
  - `[false]` `[reject]` (verification-gap other) `holdDrainLock` hangs if `runExclusive` throws before its body — `runExclusive` only awaits lock completers that always `complete()` normally, and the provider read throws synchronously into the service's step-1 rollback.
  - `[low]` `[reject]` (intent 1) kill test simulates a kill with a pending future, not a process kill — host tests cannot kill a process; the test leaves the exact on-disk state a kill leaves and runs the real recovery.
  - `[low]` `[patch]` (intent 2) `main()` recovery chain untested — same root cause as verification-gap 3.
  - `[low]` `[reject]` (intent 3) a throwing `recoverOnLaunch` is only debug-logged — needs a new failure branch at launch for a case (failed delete of a file the app owns) not seen in practice; the next launch retries.
  - `[maybe-false]` `[defer]` (intent 4) the drift_flutter background-isolate connection is never closed/reopened in a test (`executor.close()` over `DatabaseConnection.delayed`, rename beside it) — settle with the Story 6.6 device run; medium if it fails (unverified).
  - `[low]` `[reject]` (intent 5) `PluginBackupFilePicker` only faked — same as Story 6.2's delivery: host tests resolve the desktop picker; Story 6.6 device run covers it.
  - `[low]` `[reject]` (intent 6) no directory fsync after renames — Dart has no directory-fsync API; window is milliseconds and needs power loss.
  - `[low]` `[reject]` (intent 7) widget tests use a fake notifier and a stub shell — the notifier is tested with the real host and real files; the join is one provider override (as in 6.2).
  - `[low]` `[reject]` (intent 8) only 200% text scale of the DoD tested — `Semantics`/live regions are in place; TalkBack/focus/contrast need a device pass (Story 6.6).
  - `[low]` `[reject]` (intent 9) round-trip target B is not a fresh install — B holding other rows is the stronger replace-all check; an empty target is the `backup_restore_test` happy path.
  - `[low]` `[reject]` (intent 10) A exports through `BackupService.export`, not the export notifier — the notifier adds only naming and delivery, tested in 6.2.
  - `[low]` `[reject]` (intent 11) "evaluator runs once" not observable in the round trip — `award_evaluator_test` already covers that the last resume schedules exactly one run.
  - `[false]` `[reject]` (intent 12) marker check before start departs AD-11 — it reads the marker only to refuse, changes nothing, and is the spec matrix's chosen row.
  - `[false]` `[reject]` (intent 13) failed put-back keeps the flag set — the spec matrix chooses this (no usable database this session); a literal clear would let drains write into an unknown file.
  - `[false]` `[reject]` (intent 14) steps run in `state/` via `RestoreHost` — `BackupService.restore` alone orders and calls every step; `data/` cannot import Riverpod (AD-1).
  - `[false]` `[reject]` (intent 15) `restore-incoming.sqlite` written before confirm contradicts "nothing changes" — the database, settings and every table are untouched; the file is deleted on cancel or refusal.
  - `[false]` `[reject]` (intent 16) extra confirmation copy — the epic context requires the confirm copy to say post-backup SMS imports are lost.
  - `[false]` `[reject]` (blind 1) `holdDrainLock` can hang — same refutation as verification-gap other.
  - `[low]` `[reject]` (blind 2) no timeouts on snapshot/pause/lock waits — each waits on local work that completes (a DB query, an in-flight evaluation, a drain); a kill afterwards is handled by recovery; timeouts add a new failure mode.
  - `[low]` `[reject]` (blind 3) an existing marker shows the restart screen though data is intact — the matrix row chooses restart (startup recovery is the only code that resolves a marker); a refusal snackbar edits the spec.
  - `[low]` `[reject]` (blind 4) marker + bad copy keeps an unreconciled swapped DB silently — AD-11's startup-recovery rule prescribes keeping the current DB; the copy is fsynced before the marker exists, so a bad copy needs storage corruption.
  - `[low]` `[reject]` (blind 5) validation runs on the UI isolate with no progress — ledgers are a few MB (6.2 design note); decompress + `integrity_check` take milliseconds.
  - `[low]` `[reject]` (blind 6) no size cap / zip-bomb guard — the user picks their own file; a write that fills storage throws into the refusal path, which deletes the incoming file.
  - `[low]` `[reject]` (blind 7) confirmation doesn't show which backup — the copy is the epic's; adding the export date is new surface.
  - `[low]` `[reject]` (blind 8) renames not directory-fsynced — same as intent 6.
  - `[low]` `[reject]` (blind 9) no tests for other kill windows / in-flight drain / suppressed celebrations — the windows follow AD-11's documented recovery; `sms_drain_test` covers `runExclusive` waiting for a running drain; `celebration_host` already blocks on `restoringProvider`.
  - `[low]` `[reject]` (blind 10) export doesn't check the restore phase — unreachable: `ready` sits behind a modal dialog and `restoring` behind an opaque root route.
  - `[low]` `[patch]` (blind 11) old instance closed via executor only, and service tests use `current.close()` — the leak part is false (the connection is closed; dropped streams go with their invalidated providers); the untested production close path is covered by the verification-gap 1 test.
  - `[low]` `[reject]` (blind 12) interrupted-restore snackbar margin includes nav clearance on onboarding — cosmetic, rare (only after a killed restore), and a fix adds a branch; Story 6.5 owns onboarding layout.
  - `[low]` `[patch]` (edge 1) step 4 deletes the old `-wal`/`-shm` non-strictly before the swap; a stale WAL could replay onto the backup — `_deleteSidecars(db, strict: true)` so a failed delete rolls back.
  - `[low]` `[reject]` (edge 2) a failed rollback close still puts the copy back — the rename replaces the path; an open handle keeps the unlinked inode and the slot is replaced on reopen; rare and needs a new branch.
  - `[false]` `[reject]` (edge 3) a failed step-9 marker delete makes the next launch revert the restore — the copy is still deleted right after, so recovery finds a marker without a copy and keeps the current DB.
  - `[low]` `[reject]` (edge 4) `recoverOnLaunch` throwing leaves marker and copy for a later revert — same as intent 3.
  - `[medium]` `[patch]` (edge 5) a restored snapshot that is `AsyncError` leaves the evaluator's `_latest` on the pre-restore snapshot, so step 8 can unlock old-data awards into the restored table — evaluator now clears `_latest` on `AsyncError`; test added.
  - `[maybe-false]` `[reject]` (edge 6) the snapshot may never load after invalidation — needs a query on a just-opened local file that never returns; if true it would be low (kill → recovery); same as blind 2.
  - `[maybe-false]` `[reject]` (edge 7) a running drain or evaluation may never finish before step 1 — would need a hung platform channel; low if true; same as blind 2.
  - `[false]` `[reject]` (edge 8) `pauseEvaluator` future errors after `_pauses++` — `pause()` returns `_running.future`, whose completer only ever `complete()`s in a `finally`.
  - `[maybe-false]` `[reject]` (edge 9) UI freeze validating large backups — same as blind 5; low if true.
  - `[maybe-false]` `[reject]` (edge 10) zip bomb fills storage — same as blind 6; low if true.
  - `[maybe-false]` `[reject]` (edge 11) power loss may persist the marker without the copy's rename — same as intent 6; recovery then finds no copy and keeps the current DB, which is untouched before step 4; low if true.
  - `[medium]` `[patch]` (edge 12) `closeDatabase` deviates from the spec's `slot.current.close()` — kept: `AppDatabase.close()` waits for paused query streams and hung `restore_command_test`; the executor close releases the connection; real-host rollback test added (verification-gap 1) so the production close path runs.

## Design Notes

**Why a `RestoreHost`:** `data/` has no Riverpod (AD-1), but AD-11 makes `BackupService` own the step order. The service calls the host at each step, so the order is one readable method that the data test can check with a recording fake. The state layer only says *how* to set the flag, hold the lock, swap and invalidate.

**Why `DatabaseSlot`:** `databaseProvider` is a value override today, so it cannot be swapped. Overriding it with `(ref) => ref.watch(databaseSlotProvider).current` lets the restore close the old connection, put a new instance in the slot and `ref.invalidate(databaseProvider)`. Every repository, stream and the mirror then rebuild, while notifiers that only `listen` (importer, evaluator, bar changes, settings) survive. Tests that use `overrideWithValue` keep working.

**Stale snapshot hazard:** when a stream provider is rebuilt, Riverpod 3 keeps the old value inside `AsyncLoading`, and `gameSnapshotProvider` reads `.value`, so it would publish pre-restore rows as `AsyncData`. The evaluator would then unlock awards earned by the *old* data into the restored table. The `isLoading` gate plus waiting for the first fresh snapshot before step 8 closes this.

**Picking before confirming:** validation runs right after the pick, so a newer or foreign file is refused without the user first confirming a replace-all that can never happen. The validated file waits as `restore-incoming.sqlite` beside the database (the same filesystem, so step 4's rename is atomic) until confirm or `discard()`.

## Verification

**Commands:**
- `flutter pub get` -- expected: `sqlite3` becomes `direct main` with the same version; no other lock change.
- `flutter gen-l10n` -- expected: regenerated `lib/l10n/app_localizations*.dart`.
- `flutter analyze` -- expected: No issues found.
- `flutter test` -- expected: all pass, including `test/architecture_test.dart`, the new backup and restore tests, and the existing snapshot, drain, evaluator and backup tests.
- `flutter build apk --release --flavor fdroid` -- expected: builds, and the release-manifest check passes (a new direct dependency).

## Auto Run Result

Status: done

**Summary:** The Backup screen has a "Restore a backup" row. It picks a zip and validates it before anything changes, refusing newer and non-BudgetMane files with localized messages. It then asks for a blocking replace-all confirmation and shows a full-screen, non-dismissible "Restoring…" screen while `BackupService.restore` runs AD-11's steps 1–9 through a `RestoreHost`. The state layer implements the host: the flag, the drain lock, the evaluator, the `DatabaseSlot` swap and provider invalidation. Success lands on Home with "Backup restored". Failures roll back as AD-11 says, and a failed put-back leaves a restart screen. `BackupService.recoverOnLaunch()` runs in `main()` before the database opens and shows a "restore didn't finish" notice on the first screen.

**Deviation from the spec:** step 3 closes `slot.current.executor` instead of calling `slot.current.close()`. `AppDatabase.close()` waits for every query stream to close, a stream whose provider has no listener is paused, and the close then never finishes (`restore_command_test` hung on it). The old instance's streams are dropped when step 7 invalidates their providers.

**Files changed:**
- `pubspec.yaml`, `pubspec.lock` -- `sqlite3` becomes a direct dependency at its locked version (3.7.1), for read-only validation.
- `lib/domain/backup/rules/check_manifest.dart`, `lib/domain/backup/model/restore_outcome.dart` -- manifest rules, the eight required tables, and the outcome and refusal enums.
- `lib/data/backup/restore_host.dart` -- the host interface, one method per AD-11 step.
- `lib/data/backup/backup_file_picker.dart` -- the picker interface and its `file_picker` implementation.
- `lib/data/backup/backup_service.dart` -- a database getter; `prepareRestore`, `restore` (steps 1–9 and rollbacks) and `recoverOnLaunch`.
- `lib/data/db/app_database.dart` -- `databaseFile()`, which is now also the path `open()` uses.
- `lib/state/database_provider.dart` -- `DatabaseSlot` and `databaseSlotOverrides`.
- `lib/state/commands/restore_command.dart` -- `backupRestoreProvider` (pick, discard, restore) and the real `RestoreHost`.
- `lib/state/game_snapshot_provider.dart` -- reports loading while any source reloads, so no snapshot holds pre-restore rows.
- `lib/state/award_evaluator.dart` -- drops its latest snapshot on `AsyncError`.
- `lib/state/backup/backup_export_provider.dart` -- the service reads the database instead of watching it.
- `lib/state/backup/restore_interrupted_provider.dart`, `lib/state/backup/restoring_provider.dart` -- the interrupted-notice flag; the restoring flag's ownership doc.
- `lib/main.dart` -- recovery before the database opens, the slot in `bootstrap(restoreInterrupted:)`, and the notice wrapping `home`.
- `lib/ui/screens/backup/{backup_screen,restore_confirm_dialog,restoring_screen,restore_interrupted_notice}.dart` -- the Restore row and flow, the confirmation, the Restoring and restart screen, and the startup notice.
- `lib/l10n/app_en.arb` + generated `app_localizations*.dart` -- 14 `backup*` keys.
- Tests:
  - new: `test/domain/backup/check_manifest_test.dart`, `test/data/backup/backup_restore_test.dart`, `test/state/commands/{restore_command,restore_round_trip}_test.dart`;
  - extended: `game_snapshot_provider_test`, `award_evaluator_test`, `main_test`, `backup_screen_test`, `backup_service_test`, `backup_export_provider_test`;
  - `award_single_writer_test` now allows `restore_command.dart` to pause and resume the evaluator.

**Review findings:** 44 findings. 5 entries patched:
- **Medium:** a real-host rollback test (which also covers the production close path); the evaluator's stale snapshot after an `AsyncError`.
- **Low:**
  - one source for the database path;
  - recovery-to-notice wiring moved into `bootstrap`, with a test;
  - a strict sidecar delete in step 4, with the rollback putting the copy back only when the swap happened.

1 deferred: the real drift_flutter isolate connection is not closed and reopened in any test (medium, unverified). Every rejected finding and its reason is in the triage log above:
- **Low or maybe-false:** timeouts, UI-isolate validation, size caps, directory fsync, the confirmation date, the marker-present restart screen, the onboarding snackbar margin, the one-way export exclusion, fakes for the picker and shell, and other kill windows.
- **False:** drain-lock and pause errors, the marker-delete revert, and the AD-ownership readings.

**Follow-up review recommendation:** true. Patched entries by verdict: high 0, medium 2, low 3. Unverified risk: the step 4–6 rollback was reworked after review (strict sidecar delete, put-back only after a swap), and the evaluator's error handling changed. Only the tests added with those patches have checked them.

**Verification:**
- `flutter gen-l10n` -- output committed.
- `flutter analyze` -- No issues found.
- `flutter test` -- 1987 passed, 3 failed, before and after the patches. The 3 are timing tests: `awards_test` and `xp_test` ("under 5 s", 7.3 s measured) and `budget_views_benchmark_test` ("under 50 ms", 51–64 ms measured). They exercise `lib/domain/game` and `lib/domain/budget`, which this diff does not change. They pass alone in most reruns, and the machine was loaded.
- `flutter build apk --release --flavor fdroid` -- built. impellerc printed an error for `medal.frag`, which this diff does not touch.
- Matrix audit: every row has a passing test.

**Residual risks:**
- Not run on a device: the real picker, drift_flutter's isolate close and reopen, TalkBack, and power loss (renames are not directory-fsynced).
- Step 9 can run the drain twice (a rerun queued during the restore plus the explicit call); harmless, since messages dedupe by `sourceHash`.
- `sprint-status.yaml` was not updated by this run (6-1 to 6-4 are still `backlog`).
- `dart format test` would reformat `test/data/repositories/award_repository_test.dart`, a file outside this story.
