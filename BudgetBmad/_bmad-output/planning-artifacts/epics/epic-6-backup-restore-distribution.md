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

**FRs covered:** FR34, FR35, FR35a
**UX-DRs covered:** 18 (restore option), 31, 32, 33 (restore in progress)
**Release:** `v1.0.0`, the first F-Droid release. AD-12 migrations are mandatory from this release on.

**Definition of done for every UI story in this epic:** UX-DR36, UX-DR38, UX-DR40, UX-DR42, UX-DR43, UX-DR44, UX-DR46, UX-DR47. l10n keys are prefixed `backup*` / `about*`.

**Story order:** 6.1–6.3 need only Epic 1 (flex-rule candidates if Epic 3's device stories are blocked). 6.4–6.5 need Epic 4's evaluator pause/resume. 6.6 is last and needs every epic merged.

---

### Story 6.1: About and credits

As a user,
I want an About screen with the version, licence and credits,
So that I know what I'm running and who made its parts.

**Requirements:** NFR10; UX-DR32
**Shared files:** You section registration, `lib/ui/screens/about/**`, `CREDITS.md`

**Acceptance Criteria:**

**Given** the You screen
**When** it renders
**Then** an About entry is shown as a registered You section

**Given** the About screen
**When** it renders
**Then** it shows the app version and build number, the GPLv3 licence (full text viewable offline), and credits for GymMane art (CC BY-SA 4.0) and Kharcha code (MIT)
**And** Flutter's bundled third-party licences are viewable offline

**Given** `CREDITS.md`
**When** this story is done
**Then** it lists every reused GymMane file and asset, every Kharcha-derived file, Nunito (OFL) and Phosphor (MIT), and a test or CI check fails if a file under `assets/` is not mentioned in it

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
**Then** `BackupService` writes `budgetmane-backup-<yyyyMMdd-HHmm>.zip` containing `manifest.json {format: 1, schemaVersion, appVersion, exportedAt}` and `budgetmane.sqlite` made with `VACUUM INTO`
**And** Share opens the Android share sheet, Save opens the file picker, and a snackbar shows the file name afterwards

**Given** the export
**When** it is inspected
**Then** it contains only persisted facts (no derived values) and is not encrypted, and the app made no network call

**Given** the export fails (for example no storage space)
**When** the error surfaces
**Then** a localized message is shown, and no partial file is left in the app's temp directory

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
**Then** `fastlane/metadata/android/en-US/` has the title, short and full description, changelogs keyed by `versionCode`, icon and phone screenshots of Home, Budget detail, Inbox and Awards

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
So that my bars, XP, streaks and awards come back exactly as they were.

**Requirements:** FR35; AD-11 (Import), AD-8 (unlock exception), AD-9 (`applyRegistry` after import); UX-DR31 (restore), UX-DR33 (restore in progress)
**Shared files:** `lib/data/backup/backup_service.dart`, `lib/state/commands/restore_command.dart`, `lib/ui/screens/backup/**`
**Depends on:** Story 4.4 (evaluator pause/resume)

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

**Given** the user confirms
**When** restore runs
**Then** a full-screen, non-dismissible "Restoring…" state blocks navigation, and the steps run in this fixed order: pause `AwardEvaluator`; close the database; swap the file; open and migrate; reconcile `readSms` with the actual permission and flavor, clear `lastScanAt`, run `SenderRepository.applyRegistry()`; invalidate all providers; resume the evaluator (it runs once)
**And** the app then shows Home

**Given** a failure after the file swap begins
**When** it is caught
**Then** the previous database is put back, the evaluator resumes, and a localized error is shown

**Given** an export from one install and a restore on a fresh install
**When** the round-trip test compares them
**Then** every budget's HP, max HP and period streak, total XP, level, `logStreak`, and the set of award unlocks are identical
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
**Then** the remaining setup steps are skipped, `onboardingDone` comes from the backup, and Home shows the restored level, bars, streaks and medals

**Given** the restored backup had SMS reading on
**When** the new install has no SMS permission
**Then** `readSms` is reconciled to off, and the Inbox shows the SMS-unavailable card offering "Allow SMS" and Paste SMS

**Given** the user cancels the file picker or the confirmation
**When** they return
**Then** they are back on onboarding's first screen with nothing changed

---

### Story 6.6: v1.0.0 release and F-Droid submission

As a user,
I want to install BudgetMane v1.0.0 from F-Droid,
So that I get trusted, reproducible updates without sideloading.

**Requirements:** NFR1, NFR4; AD-12 (from v1), AD-13 (Distribution, Versioning); SPEC success signal
**Shared files:** `metadata/<applicationId>.yml`, `fastlane/metadata/android/**` (changelog), `.github/workflows/release.yml`
**Depends on:** every epic merged

**Acceptance Criteria:**

**Given** every epic is merged
**When** the SPEC success signal is run by hand on a fresh `fdroid` release install
**Then** the user imports 90 days of bank SMS, reviews uncertain ones, sets a budget, sees the bar drop by exactly the counted spend, deletes one transaction and sees HP and XP restored, and a backup restored on a second device shows identical bars, XP, streaks and awards
**And** the result is recorded in `docs/release.md`

**Given** the tag `v1.0.0`
**When** the release workflow runs
**Then** the GitHub Release is not marked as a pre-release and its APKs match the F-Droid recipe's reproducible build

**Given** the F-Droid recipe
**When** it is submitted as a merge request to `fdroiddata`
**Then** it references the `v1.0.0` tag and passes F-Droid's CI build

**Given** releases after `v1.0.0`
**When** any table changes
**Then** CI fails unless the change includes a drift step migration, a committed schema snapshot and a passing generated migration test
