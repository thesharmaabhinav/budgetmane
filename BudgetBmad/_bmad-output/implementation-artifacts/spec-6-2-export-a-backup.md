---
title: 'Story 6.2: Export a backup'
type: 'feature'
created: '2026-10-25'
status: 'done'
baseline_revision: '24b7d1fc6328ebe4f8fbe5457742c79cc606d158'
review_loop_iteration: 0
followup_review_recommended: false
context:
  - '{project-root}/BudgetBmad/_bmad-output/implementation-artifacts/epic-6-context.md'
warnings: [oversized]
deferred: []
---

<intent-contract>

## Intent

**Problem:** The You tab reserves `YouOrder.backup` but nothing registers there, so the user has no way to get their data off the phone (platform cloud backup is off by design), which also blocks Story 6.4's restore.

**Approach:** Register a "Backup" You section that pushes a Backup screen with an always-visible unencrypted notice above an Export row. Export asks Share or Save to device; `BackupService` (`lib/data/backup/backup_service.dart`) writes `budgetmane-backup-<yyyyMMdd-HHmmss>.zip` (manifest + `VACUUM INTO` copy) in the temp directory, hands it to the share sheet (`share_plus`) or the save picker (`file_picker.saveFile`), and deletes its temp files in every outcome. A snackbar shows the file name after success, or a localized failure message.

## Boundaries & Constraints

**Always:** Zip holds exactly `manifest.json` and `budgetmane.sqlite`. Manifest is exactly `{"format": 1, "schemaVersion": <db.schemaVersion>, "appVersion": "<name>+<build>", "exportedAt": "<UTC ISO-8601>"}`. File name uses device-local time from the injected `Clock`. The database copy is made with `VACUUM INTO` (so `PRAGMA user_version` carries the schema version). Any leftover temp target is deleted before `VACUUM INTO`; temp zip and copy are deleted on success, failure and cancel (`try/finally` in `BackupService`). Notice copy: "Backups aren't encrypted. Anyone with the file can read your spending." — never a dialog, never disables Export. One export at a time (a second tap while exporting is ignored). Platform plugins are used only from `data/` (architecture test forbids them in `ui/`). All user text via `AppLocalizations`, keys prefixed `backup*`. UI DoD: `Semantics`/TalkBack labels, 200% text scale without overflow, theme-token contrast, sheet via `showAppSheet`.

**Never:** No restore, validation, marker or `restoringProvider` writes (Story 6.4). No new pub dependency (`archive`, `path_provider`, `share_plus`, `file_picker` are already direct deps). No encryption. No `INTERNET`. No edits to `YouScreen`, Settings or About files, or to the drift schema. Do not touch `BudgetBmad/` (except this spec), `.claude/`, `graphify-out/`.

## I/O & Edge-Case Matrix

| Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----------|--------------|---------------------------|----------------|
| Share done | clock 2026-10-25 14:03:09 local (IST), share returns success | share sheet gets `budgetmane-backup-20261025-140309.zip`; snackbar names it; temp files gone | — |
| Save done | save picker returns a URI | bytes of the zip written via picker; snackbar names the file; temp files gone | — |
| Cancel | share returns `dismissed` / picker returns `null` | no snackbar; temp files gone | — |
| Leftover target | `budgetmane-export.sqlite` already in the export temp folder | removed first; export succeeds | — |
| Failure | `VACUUM INTO`, zip write or delivery throws (e.g. no space) | localized `backupExportFailed` snackbar; temp files gone; DB untouched | caught in the notifier; never shows `toString` |
| Version unknown | `appVersionProvider` errors | export still runs; manifest `appVersion` is `"unknown"` | — |

</intent-contract>

## Code Map

- `lib/ui/shell/registrations.dart` -- `YouOrder.backup = 50` reserved; add `registerBackup(r)` in `buildRegistrations` (before `registerAbout`).
- `lib/ui/screens/about/register_about.dart` -- golden registrar pattern; About pads `top: AppSpacing.s4` because Settings leaves no gap — Backup does the same (Backup sits between them; About keeps its own top padding).
- `lib/ui/screens/about/about_screen.dart` -- screen layout pattern (`Scaffold(pageBg)`, `ListView(padding: ShellInsets.scroll)`, `BackHeader`, `PrefGroup`, `PrefRow`, `static const Key` row keys).
- `lib/ui/screens/categories/categories_screen.dart:46-62` -- floating snackbar with `ShellInsets.scrollBottom` margin pattern; capture the messenger before awaiting.
- `lib/ui/widgets/sheets/app_sheet.dart` + `lib/ui/screens/settings/period_day_sheet.dart`, `settings_sheet_parts.dart` -- `showAppSheet` and sheet title/padding helpers for the Share/Save choice.
- `lib/data/db/app_database.dart` -- `schemaVersion` (2); `customStatement` runs `VACUUM INTO ?` (must be outside a transaction).
- `lib/state/database_provider.dart` -- `databaseProvider`; `lib/state/clock_provider.dart` -- `clockProvider`; `lib/state/about/app_version_provider.dart` -- `appVersionProvider` (Story 6.1, reused for `appVersion`).
- `lib/domain/time/rules/local_time.dart` -- `localWallClock(utcMs, clock)` for the file-name timestamp.
- `lib/data/errors/data_error.dart` -- `DataError` to wrap storage failures.
- `lib/state/backup/restoring_provider.dart` -- exists for 6.4; not touched here.
- `test/architecture_test.dart` -- `ui/` must not import `archive`, `path_provider`, `file_picker`, `share_plus`, `dart:io`.
- `test/support/test_database.dart` (`openTestDatabase`), `test/support/fixed_clock.dart` (`FixedClock`, `ist`, `localMs`), `test/ui/screens/about_screen_test.dart` (screen test harness, `english()`).
- Plugin APIs (locked versions): `SharePlus.instance.share(ShareParams(files: [XFile(path, mimeType: 'application/zip')]))` → `ShareResult.status` (`dismissed` = cancel); `FilePicker.saveFile(fileName:, bytes:, mimeType:)` → `Uri?` (`null` = cancel); `archive` 4.5.2 `ZipFileEncoder` / `ArchiveFile.bytes`; `path_provider` `getTemporaryDirectory()`.

## Tasks & Acceptance

**Execution:**
- `lib/domain/backup/model/backup_manifest.dart` -- `BackupManifest(schemaVersion, appVersion, exportedAtUtcMs)` with `format = 1` and `toJson()` (keys above, `exportedAt` via `DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true).toIso8601String()`); `BackupTarget { share, save }` enum in `lib/domain/backup/model/backup_target.dart`.
- `lib/domain/backup/rules/backup_file_name.dart` -- `backupFileName(int utcMs, Clock clock)` → `budgetmane-backup-yyyyMMdd-HHmmss.zip` from `localWallClock`.
- `lib/data/backup/backup_delivery.dart` -- `BackupDelivery` interface (`Future<bool> share(String path, String name)`, `Future<bool> save(String path, String name)`; `true` = completed, `false` = cancelled) and `PluginBackupDelivery` over `share_plus` / `file_picker`.
- `lib/data/backup/backup_service.dart` -- `BackupService(db, {required Future<Directory> Function() tempDirectory})`; `Future<String?> export({manifest, fileName, required Future<bool> Function(String zipPath) deliver})`: wipe `<tmp>/backup-export/`, `VACUUM INTO` `budgetmane-export.sqlite`, write zip (`manifest.json`, `budgetmane.sqlite`), call `deliver`, return the file name on completion or `null` on cancel; delete the folder in `finally`; wrap non-delivery failures in `DataError`.
- `lib/state/backup/backup_export_provider.dart` -- `backupServiceProvider` (`getTemporaryDirectory`), `backupDeliveryProvider`, and `backupExportProvider` (`Notifier<bool>` = exporting) with `Future<BackupExportResult> export(BackupTarget)`; sealed `BackupExportResult` = `ExportDone(fileName)` / `ExportCancelled` / `ExportFailed` / `ExportBusy`; reads clock and `appVersionProvider.future` (error → `"unknown"`).
- `lib/l10n/app_en.arb` + `flutter gen-l10n` -- `backupTitle`, `backupYouLink`, `backupNotice`, `backupExport`, `backupExportChoiceTitle`, `backupShare`, `backupSave`, `backupExported(fileName)`, `backupExportFailed`.
- `lib/ui/screens/backup/register_backup.dart` -- `kBackupSectionId = 'backup'`, `registerBackup(r)` at `YouOrder.backup`, archive icon `PrefRow` pushing `BackupScreen`.
- `lib/ui/screens/backup/backup_screen.dart` -- `BackHeader(backupTitle)`, notice (warning icon + text, one `Semantics` node) above a `PrefGroup` with the Export row; tap → choice sheet → notifier → snackbar.
- `lib/ui/screens/backup/export_choice_sheet.dart` -- `showExportChoiceSheet` returning `BackupTarget?` with Share and Save rows.
- `lib/ui/shell/registrations.dart` -- call `registerBackup(r)`.
- `test/domain/backup/backup_file_name_test.dart`, `test/domain/backup/backup_manifest_test.dart` -- name in IST and UTC, zero padding; JSON keys/values exactly.
- `test/data/backup/backup_service_test.dart` -- real in-memory DB with rows + temp dir: zip has exactly two entries, manifest matches, extracted sqlite has `user_version` 2, exactly the eight v1 tables and the inserted rows; leftover target removed; cancel, delivery throw and VACUUM failure each leave the temp folder empty.
- `test/state/backup/backup_export_provider_test.dart` -- fake delivery + fixed clock: done/cancel/failed/busy results; `"unknown"` appVersion on channel failure.
- `test/ui/screens/backup_screen_test.dart` -- section at `YouOrder.backup` between Settings and About; notice visible above Export; Share and Save each show the file-name snackbar; cancel shows none; failure shows `backupExportFailed`; 200% text scale has no overflow.

**Acceptance Criteria:**
- Given the You screen built from `buildRegistrations()`, when it renders, then a "Backup" row is shown as a registered You section between Settings and About.
- Given the Backup screen, when it renders, then "Backups aren't encrypted. Anyone with the file can read your spending." is visible above Export and Export stays tappable.
- Given the user taps Export and chooses Share or Save to device, when the delivery completes, then the share sheet or save picker received `budgetmane-backup-<yyyyMMdd-HHmmss>.zip` holding the manifest and a `VACUUM INTO` copy, and a snackbar shows that file name.
- Given the export, when it is inspected, then it holds only the database's persisted tables and the manifest, unencrypted, and no network code is involved (release manifests stay `INTERNET`-free per the existing Gradle check).
- Given the export completes, fails or is cancelled, when control returns, then the export temp folder is empty, and a failure shows a localized message.

## Spec Change Log

## Review Triage Log

### 2026-10-25 — Review pass
- verdicts: 30 findings — high 0, medium 1, low 21, false 7, maybe-false 1
- findings:
  - `[medium]` `[patch]` (blind 1) `backup_screen.dart` has a GymMane layout header but is not in CREDITS.md — added to the settings-layout bullet.
  - `[low]` `[patch]` (blind 2) share `unavailable` counted as done without saying so; `PluginBackupDelivery` untested — share_plus returns `unavailable` only when the sheet opened without a result callback (`Share.kt` `manager.unavailable()`), so done is right; documented it on `share` and on the `BackupDelivery` contract. The untested half is rejected under verification-gap 1.
  - `[low]` `[reject]` (blind 3) Save snackbar shows the suggested name, not a name the user typed in the save dialog — rare, and using the real name means resolving a SAF display name from the `Uri`, which is new platform code.
  - `[low]` `[reject]` (blind 4) no busy indicator during export — `VACUUM INTO` plus zip of a few-MB database finishes in well under a second; a repeat tap is already ignored.
  - `[low]` `[reject]` (blind 5) a killed export leaves a copy in `cache/backup-export/` until the next export — it sits in the app's private sandbox next to the live database; a startup sweep adds a new entry point.
  - `[low]` `[patch]` (blind 6) export failures swallowed without a trace — `catch (e, s)` now logs with `debugPrint` in debug builds only, as `bootstrap` does.
  - `[low]` `[reject]` (blind 7) Save reads the zip into memory — `file_picker.saveFile` only takes bytes; ledgers are a few MB (design note).
  - `[low]` `[reject]` (blind 8) the busy test's wait loop has no bound — a failure before delivery still fails the test at the runner timeout.
  - `[low]` `[reject]` (blind 9) no test for a zip-write failure — it goes through the same `catch` → `DataError` → `finally` path that the tested `VACUUM INTO` failure uses.
  - `[low]` `[patch]` (blind 10) manifest test named "whatever the zone" never varies the zone — renamed to what it checks.
  - `[maybe-false]` `[reject]` (blind 11) choice rows reuse `SettingsOptionRow` with `selected: false`, maybe read as "not selected" — needs a TalkBack check on a device; at most low, and a fix means a new row widget.
  - `[false]` `[reject]` (blind 12) notice is plain text to a screen reader — the spoken text itself states the warning ("Backups aren't encrypted…"), so meaning does not rest on the glyph or colour.
  - `[low]` `[patch]` (edge 1) `unavailable` mapped to done — same as blind 2; documented.
  - `[low]` `[reject]` (edge 2) out-of-memory on Save — same as blind 7.
  - `[false]` `[reject]` (edge 3) `saveFile` returns null on a write failure — `FilePickerDelegate.saveFile` posts `finishWithError` on `IOException`, so Dart gets a `PlatformException` → `ExportFailed`; `null` comes only from `RESULT_CANCELED` or a null `Uri`.
  - `[false]` `[reject]` (edge 4) the `finally` delete can throw a non-`FileSystemException` — `Directory.delete` throws `FileSystemException` (and subtypes such as `PathAccessException`), which is caught.
  - `[false]` `[reject]` (edge 5) screen unmounted while the choice sheet is open — the sheet is a modal route on the root navigator above the screen; back closes the sheet first, and after the export only the pre-captured messenger is used.
  - `[low]` `[reject]` (edge 6) `ExportBusy` is silent — same as blind 4.
  - `[low]` `[reject]` (edge 7) a failed version read is cached for the session — `BuildConfig` reads over a local channel do not fail transiently on a real build (as in 6.1); the manifest field is informational.
  - `[low]` `[reject]` (edge 8) two exports in the same second share a name — the save dialog de-duplicates; seconds precision is the AD-11 format.
  - `[low]` `[reject]` (edge 9) a failed final delete leaves files — the next export wipes the folder first; retry logic is not worth it.
  - `[low]` `[patch]` (edge 10) the `true` = completed contract is wrong for `unavailable` — same as blind 2; contract doc updated.
  - `[low]` `[reject]` (verification-gap 1) `PluginBackupDelivery`'s done/cancel mapping is never run by a test — checked by hand against the locked plugin sources (share_plus result strings; `android_file_picker` cancel and error paths). Host tests resolve the desktop `file_picker` implementation, so a channel-mock test cannot reach the Android code; the device run in Story 6.6 covers it.
  - `[low]` `[reject]` (intent 1) share sheet and picker only checked through fakes — same as verification-gap 1.
  - `[low]` `[reject]` (intent 2) share_plus keeps its own copy in `cache/share_plus/` — the receiving app may read that `content://` URI after the chooser returns, so deleting it would break shares; the plugin clears the folder on the next share.
  - `[low]` `[reject]` (intent 3) storage-full failures are simulated — real ones throw into the same `DataError` path the tests exercise.
  - `[low]` `[reject]` (intent 4) the UI and the real service are tested in two halves — the provider test runs the real service and the widget test runs the real notifier; the join is one provider override.
  - `[false]` `[reject]` (intent 5) no test for "no network call" — the release-variant Gradle check (`verify<Variant>Permissions`, run in `build.yml`) fails on `INTERNET`, and the diff adds no dependency or manifest change.
  - `[false]` `[reject]` (intent 6) no check for derived columns — AD-2 keeps derived values out of the schema, and the test checks the copy holds exactly the eight v1 tables.
  - `[false]` `[reject]` (intent 7) reading R5b (snackbar after a cancel too) — a cancel exports nothing, so there is no file name to report; the spec's matrix picks completed-only.

## Design Notes

Temp layout: everything lives in `<getTemporaryDirectory()>/backup-export/`, deleted recursively before and after each export; that covers the leftover `VACUUM INTO` target and any zip left by a killed process. `share_plus` copies shared files into its own `cache/share_plus/` folder (cleared by the plugin on the next share), so deleting ours right after `share` returns is safe. `file_picker.saveFile` takes bytes, so the zip is read into memory for Save; databases here are small (a few MB).

`appVersion` falls back to `"unknown"` so a channel failure never blocks the user's only way to get data off the phone; restore validation (6.4) ignores `appVersion`.

## Verification

**Commands:**
- `flutter gen-l10n` -- expected: regenerated `lib/l10n/app_localizations*.dart` committed.
- `flutter analyze` -- expected: No issues found.
- `flutter test` -- expected: all pass, including the new backup tests and `test/architecture_test.dart`.

## Auto Run Result

Status: done

**Summary:** Added a Backup You section (at `YouOrder.backup`, between Settings and About) that pushes a Backup screen. It shows the always-visible unencrypted notice above an Export row. Export asks Share or Save to device; `BackupService` writes `budgetmane-backup-<yyyyMMdd-HHmmss>.zip` (`manifest.json` + a `VACUUM INTO` copy) in `cache/backup-export/`, hands it to `share_plus` or `file_picker.saveFile`, and deletes the folder in every outcome. A snackbar names the file on success, or shows a localized failure.

**Files changed:**
- `lib/domain/backup/model/{backup_manifest,backup_target}.dart`, `lib/domain/backup/rules/backup_file_name.dart` -- manifest JSON, Share/Save target, local-time file name.
- `lib/data/backup/backup_service.dart` -- export with `VACUUM INTO`, zip, `try/finally` cleanup, `DataError` wrapping.
- `lib/data/backup/backup_delivery.dart` -- `BackupDelivery` and its `share_plus` / `file_picker` implementation.
- `lib/state/backup/backup_export_provider.dart` -- service, delivery and single-flight export notifier with sealed results.
- `lib/ui/screens/backup/{register_backup,backup_screen,export_choice_sheet}.dart` -- section, screen, choice sheet.
- `lib/ui/shell/registrations.dart` -- `registerBackup(r)`.
- `lib/l10n/app_en.arb` + generated `app_localizations*.dart` -- nine `backup*` keys.
- `CREDITS.md` -- `backup_screen.dart` under the GymMane settings layout.
- `test/domain/backup/*`, `test/data/backup/backup_service_test.dart`, `test/state/backup/backup_export_provider_test.dart`, `test/ui/screens/backup_screen_test.dart` -- tests.

**Review findings:** 30 findings. 6 rows triaged `patch`, in 4 entries: the CREDITS.md entry (medium); documenting `unavailable` as done, debug-only failure logging, and a test rename (low). Nothing deferred. Rejected as low: Save snackbar name after a rename, busy indicator / silent busy tap, leftover copy after a killed export, Save in memory, unbounded test wait, untested zip-write failure, cached version failure, same-second names, failed final delete, plugin mapping untested on host, share_plus' own cache copy, simulated storage failures, split UI/service tests. Rejected as maybe-false: "not selected" semantics on the choice rows. Rejected as false: screen-reader notice, `saveFile` null on failure, non-`FileSystemException` delete, unmount during the sheet, no-network test, derived columns, snackbar after cancel.

**Follow-up review recommendation:** false. Patched entries by verdict: high 0, medium 1, low 3.

**Verification:** `flutter gen-l10n` (output committed); `flutter analyze` -- No issues found; `flutter test` -- 1901 passed, before and after the review patches.

**Residual risks:** Not run on a device: the real share sheet, save dialog, and plugin result mapping were checked against plugin sources only. After a share, share_plus keeps its own copy of the zip in `cache/share_plus/` until the next share. `sprint-status.yaml` not updated by this run (6-1 and 6-2 still `backlog`). The branch `Story-6.2-Export-a-backup` is stacked on the unmerged `Story-6.1-About-and-credits`.
