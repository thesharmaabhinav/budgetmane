---
epic: 6
title: 'Backup, restore and distribution'
lane: 'Lane B'
status: final
depends_on: 'Stories 6.1–6.3: Epic 1 complete. Stories 6.4–6.5: Epic 4 (Story 4.4 evaluator pause/resume). Story 6.6: all epics.'
index: ../epics.md
---

# Epic 6: Backup, restore and distribution

The user exports a zip and restores it (replace-all) on a new phone or from onboarding, sees the unencrypted-backup notice and About/credits, and finds BudgetMane on F-Droid.

**Release:** `v1.0.0`, the first F-Droid release. AD-12 migrations are mandatory from this release on.

**Story order:** dependencies are in the frontmatter and on each story. Stories 6.1–6.3 are flex-rule candidates if Epic 3's device stories are blocked.

**FRs covered:** FR34, FR35, FR35a
**UX-DRs covered:** 18 (restore option), 31, 32, 33 (restore in progress)

**Definition of done for every UI story in this epic:** UX-DR36 (motion), UX-DR38 (voice and l10n — no string literals in `ui/`), UX-DR40 (TalkBack labels), UX-DR42 (`Semantics`), UX-DR43 (color never the only signal), UX-DR44 (200% font scale), UX-DR46 (focus order, sheet focus trap), and UX-DR47 (contrast). l10n keys are prefixed `backup*` or `about*`.

---

### Story 6.1: About and credits

As a user,
I want an About screen with the version, license, and credits,
So that I know what I'm running and who made its parts.

**Requirements:** NFR10; UX-DR32
**Shared files:** You section registration, `lib/ui/screens/about/**`, `CREDITS.md`

**Acceptance Criteria:**

**Given** the You screen
**When** it renders
**Then** an About entry is shown as a registered You section

**Given** the About screen
**When** it renders
**Then** it shows the app version and build number, the GPLv3 license (full text viewable offline), and credits for GymMane art (CC BY-SA 4.0) and Kharcha code (MIT)
**And** Flutter's bundled third-party licenses are viewable offline

**Given** `CREDITS.md`
**When** this story is done
**Then** it lists every reused GymMane file and asset, every Kharcha-derived file, Nunito (OFL), and Phosphor (MIT), and a test or CI check fails if a file under `assets/` is not mentioned in it

---

### Story 6.2: Export a backup

As a user,
I want to export all my data to one file I can share or save,
So that I can keep a copy or move to a new phone.

**Requirements:** FR34, FR35a; AD-11 (Export); UX-DR31 (export, notice)
**Shared files:** You section registration, `lib/data/backup/backup_service.dart`, `lib/ui/screens/backup/**`

**Acceptance Criteria:**

**Given** the You screen
**When** it renders
**Then** a Backup entry is shown as a registered You section

**Given** the Backup screen
**When** it renders
**Then** the one-line notice "Backups aren't encrypted. Anyone with the file can read your spending." is always visible above Export, and it never blocks the export

**Given** the user taps Export
**When** they choose Share or Save to device
**Then** `BackupService` writes `budgetmane-backup-<yyyyMMdd-HHmmss>.zip` containing `manifest.json {format: 1, schemaVersion, appVersion, exportedAt}` and `budgetmane.sqlite` made with `VACUUM INTO`
**And** any leftover `VACUUM INTO` target in the temp directory is deleted first, so a second export never fails because the file exists
**And** Share opens the Android share sheet, Save opens the file picker, and a snackbar shows the file name afterwards

**Given** the export
**When** it is inspected
**Then** it contains only persisted facts (no derived values) and is not encrypted, and the app made no network call

**Given** the export finishes, fails (for example no storage space), or the user cancels the share sheet or file picker
**When** control returns to the app
**Then** the temporary zip and database copy are deleted from the app's temp directory in every case, and a failure shows a localized message

---

### Story 6.3: F-Droid metadata and recipe

As a user,
I want BudgetMane's store listing and build recipe ready for F-Droid,
So that it can be published as a reproducible build.

**Requirements:** NFR4; AD-13 (Build, Distribution); spine Environments (Fastlane metadata)
**Shared files:** `fastlane/metadata/android/**`, `metadata/<applicationId>.yml` (draft recipe), `docs/release.md`

**Acceptance Criteria:**

**Given** Fastlane metadata following GymMane's layout
**When** it is added
**Then** `fastlane/metadata/android/en-US/` has the title, short and full description, changelogs keyed by `versionCode`, icon, and phone screenshots of Home, Budget detail, Inbox, and Awards

**Given** a draft F-Droid recipe
**When** it is written
**Then** it builds the `fdroid` flavor with the flags from `docs/spikes/fdroid-repro.md`, matches `app-<abi>-fdroid-release.apk`, and declares reproducible-build verification against the GitHub Release APKs

**Given** the recipe
**When** it is run locally with `fdroidserver` (`fdroid build`)
**Then** the build succeeds and the output matches the CI-built APK for the same tag

**Given** `docs/release.md`
**When** it is read
**Then** it states the release steps, including that from `v1.0.0` every schema change needs an AD-12 drift migration

---

### Story 6.4: Restore a backup

As a user,
I want to restore a backup file, replacing everything on this phone,
So that my bars, XP, streaks, and awards come back exactly as they were.

**Requirements:** FR35; AD-11 (Validation, Ownership, Import, Rollback, Startup recovery), AD-8 (unlock exception), AD-9 (`applyRegistry` after import, drain lock, mirror re-push); UX-DR31 (restore), UX-DR33 (restore in progress)
**Shared files:** `lib/data/backup/backup_service.dart`, `lib/state/commands/restore_command.dart`, `lib/ui/screens/backup/**`, app startup (restore recovery)
**Depends on:** Story 4.4 (evaluator pause/resume), Story 3.9 (drain lock, `smsSenderMirrorProvider`)

**Acceptance Criteria:**

**Given** the Backup screen
**When** the user taps Restore and picks a zip
**Then** a blocking confirmation reads "Restoring replaces everything on this phone." before anything changes

**Given** a backup whose `schemaVersion` is newer than the app's
**When** it is picked
**Then** it is refused with "This backup is from a newer BudgetMane. Update the app first." and nothing changes

**Given** a malformed or non-BudgetMane zip
**When** it is picked
**Then** it is refused with a localized message and nothing changes
**And** this includes a manifest whose `format` isn't 1 or whose `schemaVersion` is missing or not an integer, and a database that, opened read-only before the swap, fails `PRAGMA integrity_check`, has a `PRAGMA user_version` different from the manifest `schemaVersion`, or lacks any of the eight v1 tables

**Given** the user confirms
**When** restore runs
**Then** a full-screen, non-dismissible "Restoring…" state blocks navigation and consumes the system back gesture, and the steps run in this fixed order:
1. `BackupService` sets `restoringProvider` (which drains and the celebration queue check), waits for `SmsImportNotifier`'s single-flight lock and holds it until the restore ends, and pauses `AwardEvaluator`.
2. `VACUUM INTO <appdir>/restore-backup.sqlite.tmp`, fsync, rename it to `restore-backup.sqlite`, and only then write the `restore-in-progress` marker.
3. Close the database.
4. Delete the `-wal`, `-shm` and `-journal` files beside the database, and swap the validated file in by atomic rename.
5. Open and migrate.
6. Using only the capture state read in step 1 and no channel call: set `readSms` to false unless capture was `available`, reset `notificationAccessAsked`, and run `SenderRepository.applyRegistry()`. `PendingStore` is left alone.
7. Invalidate the database provider and its dependents (`smsSenderMirrorProvider` then re-pushes the restored keys); `BackupService`, `restoringProvider`, the drain lock and `AwardEvaluator` are never disposed.
8. Resume the evaluator (it runs once).
9. Delete the marker, then `restore-backup.sqlite`; release the drain lock, clear `restoringProvider`, and call `drain()` once.

**And** the app then shows Home
**And** messages still pending on this device are drained after the restore; one already in the backup is skipped by `sourceHash`, so restored and ignored rows never come back

**Given** a failure during restore
**When** it is caught
**Then** in steps 1–3 the database is untouched: any copy and marker are deleted, the database is reopened if closed, the evaluator resumes, the lock is released and the flag cleared
**And** in steps 4–6 the database is closed, the `-wal`/`-shm`/`-journal` files deleted, `restore-backup.sqlite` put back, reopened and invalidated as in step 7, the evaluator resumed, the marker then the copy deleted, the lock released and the flag cleared; if putting it back fails, the copy and marker are kept and the error tells the user to restart so startup recovery can retry
**And** a failure in steps 7–9 never undoes the restore
**And** a localized error is shown in every case

**Given** the app was killed or the device lost power during a restore
**When** `BackupService.recoverOnLaunch()` runs before the database opens and finds the `restore-in-progress` marker
**Then** when `restore-backup.sqlite` passes `integrity_check`, it deletes the `-wal`/`-shm`/`-journal` files, puts the copy back, deletes the marker then the copy, and shows a localized notice that the restore didn't finish
**And** when the copy is missing or corrupt, it keeps the current database and deletes the marker and any copy
**And** a test kills the restore between the swap and the migration and asserts the original data is intact on the next launch

**Given** an export from one install and a restore on a fresh install
**When** the round-trip test compares them, with the clock and time zone fixed to the same values on both sides
**Then** every budget's HP, max HP, and period streak, total XP, level, `logStreak`, and the set of award unlocks are identical
**And** restored data replaces existing data entirely (no merge), including `award_unlocks`

---

### Story 6.5: Restore from onboarding

As a new user on a new phone,
I want to restore my backup from the first onboarding screen,
So that I skip setup and get straight back to where I was.

**Requirements:** FR35 (onboarding entry); UX-DR18 (restore option)
**Shared files:** onboarding-step registration (first screen), `lib/ui/screens/onboarding/**` (via registry only)

**Acceptance Criteria:**

**Given** a fresh install
**When** onboarding's first screen shows
**Then** it offers "Restore a backup" alongside starting setup, registered through the onboarding-step extension point

**Given** the user chooses "Restore a backup"
**When** the restore from Story 6.4 succeeds
**Then** the remaining setup steps are skipped, `onboardingDone` comes from the backup, and Home shows the restored level, bars, streaks, and awards

**Given** the restored backup had SMS capture on
**When** the new install has no notification access
**Then** `readSms` is reconciled to off, and the Inbox shows the SMS capture card offering "Turn on SMS capture" and Paste SMS

**Given** the user cancels the file picker or the confirmation
**When** they return
**Then** they are back on onboarding's first screen with nothing changed

**Given** the restore is refused (newer, malformed, or corrupt backup) or fails and is rolled back
**When** the error is shown
**Then** the user returns to onboarding's first screen with `onboardingDone` still false, and can try another file or start setup

---

### Story 6.6: v1.0.0 release and F-Droid submission

As a user,
I want to install BudgetMane v1.0.0 from F-Droid,
So that I get trusted, reproducible updates without sideloading.

**Requirements:** NFR1, NFR4; AD-12 (from v1), AD-13 (Distribution, Versioning); SPEC success signal
**Shared files:** `metadata/<applicationId>.yml`, `fastlane/metadata/android/**` (changelog), `.github/workflows/release.yml`
**Depends on:** every epic merged

**Acceptance Criteria:**

**Given** every epic is merged, a fresh `fdroid` release install on an Android 13+ phone that receives bank SMS, and a second device
**When** the SPEC success-signal scenario is run manually
**Then** each of these checks passes:
- the user turns on SMS capture; at least five debit and two credit bank SMS that arrive afterwards land as `auto` or `review` with the right amounts, and the user reviews the uncertain ones
- the user pastes one older bank SMS and approves it
- the user sets a budget, and the bar drops by exactly the counted spend
- the user deletes one counted debit; HP rises by exactly that amount, and total XP equals the value recomputed from the remaining ledger
- a backup restored on the second device shows identical bars, XP, streaks, and awards

**And** the result is recorded in `docs/release.md`
**And** when no such phone is available, the same scenario runs on an emulator, with the bank messages sent by a script over `adb emu sms send` from redacted fixtures, and `docs/release.md` records which was used
**And** the merged release manifest declares no SMS permission

**Given** the tag `v1.0.0`
**When** the release workflow runs
**Then** the GitHub Release is not marked as a pre-release and its APKs match the F-Droid recipe's reproducible build

**Given** the F-Droid recipe
**When** it is submitted as a merge request to `fdroiddata`
**Then** it references the `v1.0.0` tag and passes F-Droid's CI build

**Given** releases after `v1.0.0`
**When** any table changes
**Then** CI fails unless the change includes a drift step migration, a committed schema snapshot, and a passing generated migration test
