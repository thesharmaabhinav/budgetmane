---
title: 'Backup reminder'
type: 'feature'
created: '2026-11-12'
status: 'done'
baseline_commit: 'ad8c0ab2c9ce70595e2b4deac1d4de5587244f05'
route: 'dispatch'
review_loop_iteration: 1
context:
  - '{project-root}/_bmad-output/implementation-artifacts/epic-6-context.md'
---

<frozen-after-approval reason="human-owned intent — do not modify unless human renegotiates">

## Intent

**Problem:** Uninstalling the app wipes budgets, limits and the ledger, because platform backup is off (AD-10). Only a manual export (AD-11) survives a reinstall. Nothing tells the user when they last exported or reminds them to, so the user lost everything on a reinstall.

**Approach:** Remember when the last backup was exported. Show the date on You → Backup. Put a Home card that nudges the user to back up when the last backup is 7 or more days old, with Back up and Later. Export and Restore stay as they are.

## Boundaries & Constraints

**Always:**
- **State:** add `lastBackupAt` and `backupNudgeSnoozedUntil` to `AppSettings`. Both are nullable UTC epoch ms; JSON and `copyWith` follow `awardsShelfOpenedAt`. Only `SettingsRepository` writes them, through new `SettingsNotifier` methods.
- **Recording:** `BackupExportNotifier.export` saves `lastBackupAt` = the manifest's `exportedAtUtcMs` when the result is `ExportDone`, and only then. If that save fails, the result is still `ExportDone`.
- **After a restore:** after a `restored` or `restoredWithErrors` outcome, from the Backup screen or onboarding, `lastBackupAt` becomes the later of the restored database's value and the backup manifest's `exportedAt`. `prepareRestore` parses `exportedAt` and carries it on `RestoreCandidate`; a missing or unparsable `exportedAt` leaves the restored value alone. That way a fresh reinstall-and-restore does not nag at once.
  - **Decision (2026-11-12, review loop 1):** the same restored outcomes also set `backupNudgeSnoozedUntil` = now + 7 days (the interval), whatever `exportedAt` is. Restoring a backup that is 7 or more days old therefore does not nag at once, and the Backup screen still shows the backup's real date.
- **Decision (2026-11-12): 7 days.** A pure rule `isBackupNudgeDue` in `lib/domain/backup/rules/` takes `lastBackupAt`, `snoozedUntil`, `oldestEntryAt` (the earliest `createdAt` in the ledger, or null), `nowUtcMs` and `interval` = 7 days. It returns true when all of these hold:
  - `snoozedUntil` is null or `now ≥ snoozedUntil`;
  - with a backup: `now − lastBackupAt ≥ interval`;
  - **Decision: interval after first entry.** With no backup: `oldestEntryAt` is not null and `now − oldestEntryAt ≥ interval`. An empty ledger is never due.
- **Decision: Home card.** Add a `HomeSlot.backupReminder` slot, registered in `register_backup.dart` and placed after `reviewPrompt`. It is a `surface-raised` card in `ReviewPrompt`'s style with:
  - a message: "Last backup was {n} days ago." or "You haven't backed up yet.";
  - **Back up:** runs the same Share/Save choice and export as the Backup screen's Export row, extracted to one shared helper, with the same snackbars;
  - **Later.**

  It renders nothing while the inputs load, on an error, or when the nudge is not due. It re-evaluates when the clock ticks (`clockTickProvider`). Both buttons are at least 48dp, and all text comes from `AppLocalizations`.
- **Decision: Later hides it for 3 days.** Later saves `backupNudgeSnoozedUntil` = now + 3 days. A finished export clears the snooze.
- **Backup screen:** under the notice, a line reads "Last backup: {date}" (the local date, `DateFormat.yMMMd`) or "No backup yet". It updates after an export.

**Never:**
- A system notification, a background job, or a new permission.
- A change to the backup zip format, the manifest fields, AD-11 validation, or the schema; `settings` is key/value, so no migration is needed.
- `DateTime.now()` in `domain/`; take now from the injected clock.
- String literals in `ui/`.

## I/O & Edge-Case Matrix

| Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----------|--------------|---------------------------|----------------|
| Fresh install | no backup, empty ledger | no card | N/A |
| New user | no backup, oldest entry 6 days ago | no card; at 7 days, the card says "haven't backed up yet" | N/A |
| Stale backup | last backup 9 days ago | card says "9 days ago" | N/A |
| Recent backup | last backup 2 days ago | no card | N/A |
| Later | card shown, tap Later | hidden; it returns 3 days later if still due | snooze save fails: card stays, no crash |
| Back up | tap Back up → Save done | `lastBackupAt` = export time, snooze cleared, card gone, snackbar | Cancelled: card stays; Failed: failure snackbar, card stays |
| Restore | restored db `lastBackupAt` 30 days ago, manifest `exportedAt` yesterday | `lastBackupAt` = yesterday; no card | unparsable `exportedAt`: keep the restored value |
| Restore old backup | manifest `exportedAt` 10 days ago | `lastBackupAt` = 10 days ago; snoozed for 7 days, so no card; Backup screen shows that date | N/A |
| Clock moved back | `lastBackupAt` later than now | not due | N/A |

</frozen-after-approval>

## Code Map

- `lib/domain/settings/model/app_settings.dart` -- add the two nullable epoch-ms fields, mirroring `awardsShelfOpenedAt` (`fromJson` `epochMs`, keys, `copyWith` `_unset`, `toJson`, `==` and `hashCode` if present).
- `lib/state/settings/settings_provider.dart:82` -- `markAwardsShelfOpened(atUtcMs)` via `_commit`; add `recordBackup(atUtcMs)` (sets `lastBackupAt`, clears the snooze) and `snoozeBackupNudge(untilUtcMs)`.
- `lib/state/backup/backup_export_provider.dart` -- `export()`; on `ExportDone` call `recordBackup(manifest.exportedAtUtcMs)` in its own try/catch.
- `lib/data/backup/backup_service.dart:37-47, 200-230` -- `RestoreCandidate._(file, schemaVersion)`; `_extract` decodes the manifest JSON. Add `exportedAtUtcMs` (nullable) from `json['exportedAt']` (ISO-8601).
- `lib/state/backup/restoring_provider.dart`, `lib/ui/screens/backup/restore_flow.dart:43-100` -- where the restore runs and its outcome is known; apply the restore rule there (state layer). Onboarding restore (`register_restore_onboarding.dart`, `restore_onboarding_step.dart`) uses the same flow, so check that it does.
- `lib/domain/backup/rules/` -- new `backup_nudge.dart` with `isBackupNudgeDue` and `backupAgeDays(lastBackupAt, now)` (whole days, floor).
- `lib/state/backup/` -- new `backup_nudge_provider.dart`: combines `settingsProvider`, `allTransactionsProvider` (`lib/state/ledger/ledger_provider.dart:18`; oldest = min `createdAt`) and `clockProvider`/`clockTickProvider` into a nullable view model (`days` or `never`).
- `lib/ui/shell/shell_entries.dart:39` -- `HomeSlot` enum; insert `backupReminder` after `reviewPrompt` (`home_screen.dart:57` renders the slots in enum order).
- `lib/ui/screens/home/review_prompt.dart` -- the card pattern to follow.
- `lib/ui/screens/backup/backup_screen.dart:36-62` -- the inline `export()`; move it to a shared helper (e.g. `backup/export_flow.dart`) that both the screen and the card call. Add the last-backup line.
- `lib/ui/screens/backup/register_backup.dart` -- register the Home slot.
- `lib/l10n/app_en.arb` -- new `backupLast*` and `backupNudge*` strings (plural for days); run `flutter gen-l10n`.

## Tasks & Acceptance

**Execution:**
- [x] `app_settings.dart` + `settings_provider.dart` -- the fields and notifier methods -- persisted state.
- [x] `lib/domain/backup/rules/backup_nudge.dart` -- `isBackupNudgeDue`, `backupAgeDays` -- the pure rule.
- [x] `backup_export_provider.dart` -- record on `ExportDone` -- the date tracks exports.
- [x] `backup_service.dart` + the restore state code -- carry `exportedAt` and apply the restore rule -- no nag after a restore.
- [x] `backup_nudge_provider.dart`, `HomeSlot.backupReminder`, the card widget, `register_backup.dart`, the shared export helper, the Backup screen line, the ARB strings and gen-l10n -- the UI.
- [x] Tests -- the rule's matrix rows (domain); the settings JSON round trip; export records only on `ExportDone`; the restore rule (the later value wins, unparsable keeps the restored value); the card shows, Later snoozes, Back up exports and hides it (widget, fixed clock, fake delivery); the Backup screen line in both states. Update tests that pin `HomeSlot.values`, `AppSettings` JSON or `RestoreCandidate`.

**Acceptance Criteria:**
- Given a backup exported today, when the clock passes 7 days, then the Home card appears without restarting the app.
- Given the card, when the user taps Back up and the export completes, then the card disappears and You → Backup shows today's date.

## Spec Change Log

- **Review loop 1 (2026-11-12), intent_gap.**
  - **Finding:** restoring a backup 7 or more days old made the card due at once (blind 1, edge 5), because the later-of rule protects only backups under 7 days old.
  - **Amended (human decision):** a restored outcome also snoozes the reminder for 7 days; there is a new matrix row.
  - **Known-bad state avoided:** a nag right after a reinstall-and-restore.
  - **Process deviation:** the code was not reverted. The change is additive (one snooze write in the restore path), so the pass-1 implementer applied it with the review patches, and the review layers' findings on pass 1 were triaged below.
  - **KEEP:** all of pass 1.

## Verification

**Commands:**
- `flutter gen-l10n` -- expected: `lib/l10n/` regenerated.
- `flutter analyze` -- expected: 0 issues.
- `flutter test` (Flutter's dart first on PATH) -- expected: all pass.

## Implementation Notes

- **Rule:** `lib/domain/backup/rules/backup_nudge.dart` holds `isBackupNudgeDue`, `backupAgeDays` and `lastBackupAfterRestore`; `manifestExportedAtUtcMs` is in `check_manifest.dart`, and `backup_service.dart` carries `exportedAtUtcMs` on `RestoreCandidate`. A zoneless `exportedAt` counts as unparsable, because the app always writes UTC with `Z`.
- **Settings:** `SettingsNotifier` gains `recordBackup` (sets the time and clears the snooze), `snoozeBackupNudge`, and `recordRestoredBackup`. `recordRestoredBackup` reloads first, because the restore replaced the stored settings; a failed load throws and is caught in `BackupRestoreNotifier.restore` (`restore_command.dart`), which both the Backup screen and onboarding use.
- **Card:** `backupNudgeProvider` watches `clockTickProvider`, so the card appears at the next tick (local midnight, resume or a time change), not at the exact instant. It reads the ledger only while there is no backup.
- **Shared export flow:** `export_flow.dart` is used by the Backup screen and the card.
- **Test fixes:** `backup_screen_test`'s 200% text-scale tests scroll to the rows, which the new line pushes down.
- **Verification:** `flutter analyze` reports 0 issues and `flutter test` passes 2135 tests.
- **Review loop 1 patches:**
  - A restore also snoozes the reminder for 7 days.
  - `backupNudgeSnoozeEnd` moved to domain; the card calls it through a state wrapper (AD-1).
  - Tests for the restore guard, the never-backed-up snooze and the `createdAt` anchor.
  - Final: `flutter analyze` reports 0 issues and `flutter test` passes 2139 tests.

## Review Triage Log

Pass 1 (blind, edge-case, verification-gap):

| # | Finding | Verdict | Evidence / route |
|---|---------|---------|------------------|
| 1 | Restoring a backup 7+ days old nags at once (blind 1, edge 5) | medium | Real: `lastBackupAfterRestore` gives the export time, and `isBackupNudgeDue` is true at 7 days. intent_gap; the human chose a 7-day snooze after a restore. |
| 2 | Rolled-back and needsRestart restores never assert `lastBackupAt` (gap 1) | medium | Pre-verified regression gap. Patch. The `restoredWithErrors` command branch needs a host failure seam: low, rejected. |
| 3 | The never-backed-up snooze branch is untested (gap 2) | medium | Pre-verified. Patch. |
| 4 | `createdAt` vs `occurredAt` anchor is not distinguished (gap 3) | medium | Pre-verified. Patch. |
| 5 | `backupNudgeSnoozeEnd` time maths sits in `state/` (blind 8) | low | AD-2 puts such maths in `domain/**/rules/`; moving it is a direct correction. Patch. The cross-feature `ledgerSnackBarMargin` import: low, rejected. |
| 6 | Weak restore tests: a null restored value, and a test name that doesn't match (blind 9) | low | Direct test corrections. Patch. Onboarding restore uses the same `BackupRestoreNotifier.restore`: rejected. |
| 7 | The card appears only at the next tick, not at the exact 7-day or 3-day instant (edge 3, edge 7, blind 4) | low | `clockTickProvider` ticks at local midnight, on resume and on time changes, so the card shows on the next open or at midnight without a restart, which meets the AC. Rejected: a timer adds state for at most hours of delay. |
| 8 | A future manifest `exportedAt` or snooze suppresses the reminder (edge 1, edge 2, blind 2, blind 3) | low | Needs a wrong device clock or a hand-edited manifest. Rejected: unlikely, and the fix adds guards. |
| 9 | A missing `exportedAt` and no restored value nags at once (edge 6) | false | Fixed by #1: the restore snooze applies whatever `exportedAt` is. |
| 10 | A Share to any target (or `unavailable`) counts as a backup (blind 5) | low | The spec records on `ExportDone`; sending the file to a chat or Drive is a backup. Rejected. |
| 11 | Time-only nudge, no "data changed" condition (blind 6) | low | A frozen choice (7-day interval). Rejected. |
| 12 | Full-ledger stream for the min `createdAt`, and review/ignored rows start the clock (blind 7, edge 4) | low | `allTransactionsProvider` is shared with Home's own slots, and pending SMS are data worth backing up. Rejected. |
| 13 | No loading, error or provider-unit tests (blind 9, blind 10) | low | Loading and errors render nothing, as in `ReviewPrompt`; the widget tests drive the provider. Rejected. |
| 14 | No feedback on a failed snooze, and no busy state during an export (blind 10) | false | The matrix says a failed snooze leaves the card with no crash; `runExportFlow` ignores taps while busy, as the Backup screen does. |
| 15 | Generated l10n files and the spec are not in the review diff; the implementation note misplaces `manifestExportedAtUtcMs` (blind 11) | low | The l10n files were left out on purpose and regenerated with `gen-l10n`. The note is corrected. |
