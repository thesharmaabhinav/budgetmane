# Epic 6 Context: Backup, restore and distribution

<!-- Generated from planning artifacts. Regenerate with compile-epic-context if planning docs change. -->

## Goal

Let the user keep and move their data without ever touching the network: export everything to one unencrypted zip, restore it (replace-all, never merge) from the Backup screen or onboarding's first screen so bars, XP, streaks and awards come back exactly, and see an About screen with version, license and credits. The epic ends with the `v1.0.0` release, the first F-Droid release, published as a reproducible build alongside GitHub Releases APKs. From `v1.0.0` on, every schema change must ship as a drift migration.

## Stories

- Story 6.1: About and credits
- Story 6.2: Export a backup
- Story 6.3: F-Droid metadata and recipe
- Story 6.4: Restore a backup
- Story 6.5: Restore from onboarding
- Story 6.6: v1.0.0 release and F-Droid submission

## Requirements & Constraints

- Export writes one zip that can be shared via the Android share sheet or saved through the file picker. It holds only persisted facts (no derived values), is not encrypted, and makes no network call.
- The Backup screen always shows a one-line notice that backups are unencrypted. The notice never blocks export.
- Restore replaces all data, `award_unlocks` included. It refuses a backup from a newer schema, and a round-trip onto a fresh install (same fixed clock and time zone) reproduces identical HP, max HP, period streaks, total XP, level, `logStreak` and award unlocks.
- A crash or power loss mid-restore must never lose the user's data. Startup recovery restores the pre-restore database.
- No network ever: no release manifest declares `INTERNET` or any SMS permission. Platform cloud backup and device transfer stay off, so this zip is the only way data leaves the phone.
- Licensing is GPLv3. GymMane art (CC BY-SA 4.0) and Kharcha code (MIT) are credited, along with Nunito (OFL) and Phosphor (MIT). Every file under `assets/` must be listed in `CREDITS.md`, and a test enforces this.
- Distribution in v1 is F-Droid (reproducible) plus GitHub Releases APKs only. SMS capture uses notification access, and Paste SMS works in every build.
- Release success signal (manual, on a real Android 13+ phone, or an emulator fed by `adb emu sms send` from redacted fixtures): SMS capture lands debits and credits, a pasted SMS is approved, a budget bar drops by exactly the counted spend, deleting a debit restores HP and recomputed XP, and a backup restored on a second device matches. Record the result in `docs/release.md`.
- Definition of done for UI stories: motion, l10n (no string literals in `ui/`; keys prefixed `backup*` or `about*`), TalkBack labels, `Semantics`, color never the only signal, 200% font scale, focus order and sheet focus trap, and contrast.

## Technical Decisions

- **Export format:** `budgetmane-backup-<yyyyMMdd-HHmmss>.zip` (device-local time) containing `manifest.json {format: 1, schemaVersion, appVersion, exportedAt}` (`exportedAt` in UTC ISO-8601) and `budgetmane.sqlite` made with `VACUUM INTO`. Delete any leftover `VACUUM INTO` target first. Delete the temp zip and database copy on success, failure and cancel. `format: 2` is reserved for a future encrypted backup.
- **Validation before anything changes:** refuse an archive when manifest `format` != 1, `schemaVersion` is missing, not an integer or newer than the app's, or the database (opened read-only) fails `PRAGMA integrity_check`, has a `user_version` different from the manifest, or lacks any of the eight v1 tables (`transactions`, `categories`, `budgets`, `budget_limits`, `budget_resets`, `sender_rules`, `settings`, `award_unlocks`).
- **Ownership:** `BackupService` (`lib/data/backup/backup_service.dart`) alone runs the restore. It is the only code that sets or clears `restoringProvider`, and only startup recovery reads the `restore-in-progress` marker. Restore is the single sanctioned exception to single-writer-per-table and to never-revoked unlocks.
- **Import steps (fixed order):** (1) set `restoringProvider`, wait for and hold `SmsImportNotifier`'s single-flight drain lock, pause `AwardEvaluator`; (2) `VACUUM INTO restore-backup.sqlite.tmp`, fsync, rename, then write the marker; (3) close the DB; (4) delete `-wal`/`-shm`/`-journal` and atomically rename the validated file in; (5) open and migrate; (6) using only the capture state read in step 1, with no channel call: set `readSms` false unless capture is `available`, reset `notificationAccessAsked`, and run `SenderRepository.applyRegistry()`, leaving `PendingStore` alone; (7) invalidate the DB provider and its dependents so `smsSenderMirrorProvider` re-pushes keys (never dispose `BackupService`, `restoringProvider`, the drain lock or the evaluator); (8) resume the evaluator, which runs once; (9) delete the marker, then the copy, release the lock, clear the flag, and call `drain()` once.
- **Rollback:** a failure in steps 1–3 leaves the DB untouched, so clean up and resume. A failure in steps 4–6 puts the copy back, reopens, invalidates and resumes. If putting it back fails, keep the copy and marker for startup recovery and tell the user to restart. A failure in steps 7–9 never undoes the restore. Show a localized error in every case.
- **Startup recovery:** `BackupService.recoverOnLaunch()` runs before the DB opens. If the marker exists and the copy passes `integrity_check`, delete the sidecars, put the copy back, delete the marker then the copy, and show a "restore didn't finish" notice. If the copy is missing or corrupt, keep the current DB and delete the marker and any copy.
- **Drain interplay:** the drain guard returns early while `restoringProvider` is true and sets a rerun flag. Pending messages already in the backup are skipped by `sourceHash`. Native capture state (`PendingStore`, mirror, seen-set) lives in `noBackupFilesDir` and is never backed up. SMS imports acked after the backup was taken are lost on restore. The confirm copy says so, and paste covers them.
- **Derived state:** HP, XP, levels and streaks are never persisted. They are recomputed from the restored ledger via `gameSnapshotProvider`.
- **Settings:** `onboardingDone` comes from the restored `settings` table. Settings keys no longer in `AppSettings` are ignored when read.
- **Migrations (from v1.0.0):** every table change bumps `schemaVersion` via `dart run drift_dev make-migrations`, which produces a step migration, a committed schema snapshot and a generated migration test. Never drop or recreate tables. CI must fail a table change without these.
- **Build/release:** `flutter build apk --release --flavor fdroid --split-per-abi --split-debug-info=build/symbols` with Flutter pinned. The recipe matches `app-<abi>-fdroid-release.apk` and uses the flags from `docs/spikes/fdroid-repro.md`. SQLite comes from the vendored amalgamation with `--build-id=none`. Signing comes from GitHub Secrets. `versionCode = flutter.versionCode × 10 + abi`. `release.yml` runs on `v<semver>` tags, and the `v1.0.0` GitHub Release is not a pre-release. Dispatch `build.yml` on the commit before tagging. Fastlane metadata follows GymMane's layout, with changelogs keyed by `versionCode`.
- **Errors:** repositories rethrow as `DataError`, and the UI shows only localized messages.

## UX & Interaction Patterns

- You screen: Backup and About appear as registered You sections. Features register through registries and never edit another feature's screen.
- Export: offer a choice of Share or Save to device, then a snackbar with the file name.
- Restore: file picker, then a blocking confirmation "Restoring replaces everything on this phone.", then a full-screen non-dismissible "Restoring…" that blocks navigation and consumes back, then Home. A newer backup shows "This backup is from a newer BudgetMane. Update the app first." Copy is direct; avoid "Are you sure?".
- About: version and build number, GPLv3 full text and Flutter third-party licenses viewable offline, and credits.
- Onboarding first screen: "Restore a backup" sits alongside starting setup, registered via the onboarding-step registry. On success, skip the remaining setup. On cancel, refusal or rollback, return to the first screen with `onboardingDone` still false. If capture was on but the new device lacks notification access, the Inbox shows the SMS capture card ("Turn on SMS capture" plus Paste SMS).

## Cross-Story Dependencies

- Stories 6.1–6.3 need only Epic 1. They are flex-rule candidates if Epic 3's device stories are blocked.
- Story 6.4 depends on Story 4.4 (evaluator pause/resume) and Story 3.9 (drain lock, `smsSenderMirrorProvider`), and on Story 6.2's `BackupService` and Backup screen.
- Story 6.5 depends on Story 6.4's restore flow and on the onboarding-step registry.
- Story 6.6 depends on every epic being merged and on Story 6.3's recipe and metadata.
