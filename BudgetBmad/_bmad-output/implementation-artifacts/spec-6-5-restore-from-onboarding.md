---
title: 'Story 6.5: Restore from onboarding'
type: 'feature'
created: '2026-10-25'
status: 'done'
baseline_revision: '9f1e083d3a2cfcd3f40dff33906b921f8ccb858e'
review_loop_iteration: 0
followup_review_recommended: false
context:
  - '{project-root}/BudgetBmad/_bmad-output/implementation-artifacts/epic-6-context.md'
  - '{project-root}/BudgetBmad/_bmad-output/implementation-artifacts/spec-6-4-restore-a-backup.md'
warnings: [oversized]
deferred: []
---

<intent-contract>

## Intent

**Problem:** Story 6.4's restore only lives on the You → Backup screen, which a new phone cannot reach until onboarding is finished, so a returning user must set up from scratch before getting their data back (FR35 onboarding entry, UX-DR18).

**Approach:** Register a first onboarding step at the reserved `OnboardingOrder.restore` slot that welcomes the user and offers a "Restore a backup" row next to onboarding's own Next (start setup). The row runs Story 6.4's pick → validate → confirm → Restoring flow, extracted into one shared UI function that the Backup screen also uses. A successful restore adopts the backup's settings (`onboardingDone` included), so the app swaps onboarding for the shell on Home; anything else leaves the user on the first step with `onboardingDone` false.

## Boundaries & Constraints

**Always:**
- The step is added only through `AppRegistrations.onboarding` in a `registerX(r)` function called from `buildRegistrations` (every flavor). `OnboardingScreen`, `OnboardingCommand` and the step registry are not edited.
- The flow reuses Story 6.4 unchanged: `backupRestoreProvider` (`pick`/`discard`/`restore`), `showRestoreConfirmDialog`, `RestoringScreen.route()` on the root navigator. `BackupService` and the `RestoreHost` are not edited.
- `onboardingDone`, `readSms` and `notificationAccessAsked` after a restore are exactly what Story 6.4's steps 6–7 store and adopt; the onboarding path adds no settings write.
- Everything the flow needs from `context`/`ref` (notifier, messenger, root navigator, margin, l10n) is captured before the first `await`: on success the onboarding step is unmounted mid-restore.
- Every message is localized; new keys are prefixed `backup*`. UI DoD: header `Semantics` on the title, 200% text scale without overflow, back on the step still exits the app, back on the confirmation cancels, back consumed while restoring.

**Never:**
- No schema change, no new package, no `INTERNET`.
- No new onboarding-screen API (no custom button labels, no hidden steps).
- No edits to `BudgetBmad/` (except this spec), `.claude/` or `graphify-out/`.

## I/O & Edge-Case Matrix

| Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----------|--------------|---------------------------|----------------|
| First screen | fresh install | step 1 of N: title, body, "Restore a backup" row; Next starts setup (period day next) | — |
| Restored | valid backup (`onboardingDone` true), confirm | Restoring screen, then the shell on Home with the restored data; `backupRestored` snackbar | — |
| Restored with errors | outcome `restoredWithErrors` | Restoring screen closes; `backupRestoreFinishFailed` snackbar; shell if the settings were adopted, else onboarding | — |
| Capture lost | backup `readSms` true, no notification access | restored `readSms` false; Inbox shows the SMS capture card with Turn on and Paste SMS | — |
| Cancel | picker cancelled, or Cancel/back on the confirmation | still step 1; nothing stored; no snackbar | — |
| Refused | newer / not a backup | step 1; `backupRestoreNewer` / `backupRestoreInvalid` snackbar; `onboardingDone` false | — |
| Rolled back | outcome `rolledBack` | Restoring screen closes; step 1; `backupRestoreFailed`; `onboardingDone` false | — |
| Needs restart | outcome `needsRestart` | Restoring screen stays with the restart message | — |
| Retry | after any non-success row | the row can be tapped again; Next still starts setup | — |

</intent-contract>

## Code Map

- `lib/ui/shell/registrations.dart:44-54` -- `OnboardingOrder.restore = 0` is already reserved; `buildRegistrations` (line 74) is where the new `registerRestoreOnboarding(r)` call goes, after `registerOnboarding(r)`. Update the `OnboardingOrder` doc (restore no longer "reserved").
- `lib/ui/screens/onboarding/register_onboarding.dart`, `register_sms_onboarding.dart` -- the registration pattern (`OnboardingStep(id, order, widget: (_) => const X())`, no `write`, a top-level id constant).
- `lib/ui/screens/onboarding/onboarding_steps.dart:18-53` -- `OnboardingStepLayout(title, body, control)`; title is already a `Semantics(header: true)`. `PeriodDayStep` shows `PrefGroup` + `PrefRow` as the control (model for the restore row).
- `lib/ui/screens/onboarding/onboarding_screen.dart` -- read-only. Pages `steps`; step 0 has no Back, `PopScope(canPop: _index == 0)` exits on back; Next is the "start setup" action. The step widget lives inside its `SingleChildScrollView`.
- `lib/main.dart:145-173` -- `BudgetManeApp` shows `OnboardingScreen` until `settingsProvider.onboardingDone`; Story 6.4 step 7 `adopt`s the restored settings, so home switches to the shell (tab Home is the shell's first tab) while the Restoring route is still on top. Read-only.
- `lib/ui/screens/backup/backup_screen.dart:70-145` -- the 6.4 `restore()` closure: busy guard (`backupRestoreProvider != idle` or `backupExportProvider`), captures before awaits, pick → refusal snackbar, confirm → `discard` on cancel, push route, `notifier.restore()`, `closeRoute()` (pop if current else `removeRoute`), outcome switch. Move this into the shared flow; the screen keeps only its outcome handling (pop tab to root, `selectTab(TabId.home)`, snackbar).
- `lib/ui/screens/backup/restoring_screen.dart`, `restore_confirm_dialog.dart` -- reused unchanged.
- `lib/state/commands/restore_command.dart` -- `backupRestoreProvider` (not auto-dispose; survives the onboarding widget), sealed `RestorePick*`, re-exports `RestoreOutcome`/`RestoreRefusal`. Read-only.
- `lib/ui/shell/shell_insets.dart:259` -- `ShellInsets.scrollBottom` (96 + gesture inset): used for the snackbar margin on both screens; on onboarding it floats above the Next button row.
- `lib/ui/widgets/sms_capture_card.dart` -- shows Turn on + Paste when `smsCaptureAvailableProvider` is `SmsCaptureOff`. Nothing to change.
- `lib/l10n/app_en.arb` -- `backupRestore` "Restore a backup" (6.4) is reused for the row label.
- Tests: `test/ui/screens/onboarding_screen_test.dart` (asserts `progress(1, 3)` … and starts on the period step), `test/ui/screens/sms_onboarding_settings_test.dart:166-215` (`toSmsStep` expects `progress(3, 4)`; step-id order lists), `test/ui/screens/backup_screen_test.dart` (`_FakeRestore` pattern, restore flow tests that must keep passing), `test/state/commands/restore_command_test.dart:101-143` (real host + real files; setUp stores `onboardingDone: true` for install B), `test/support/fake_sms_channels.dart` (`captureStatus(listenerEnabled: false)`, `fakeSmsChannelOverrides`).

## Tasks & Acceptance

**Execution:**
- `lib/ui/screens/backup/restore_flow.dart` -- add `enum RestoreFlowEnd { cancelled, newer, invalid, restored, restoredWithErrors, rolledBack, needsRestart }` and `Future<RestoreFlowEnd> runRestoreFlow(BuildContext context, WidgetRef ref)`: the 6.4 sequence moved verbatim from `backup_screen.dart` (busy guard → `cancelled`, pick, confirm, root-navigator Restoring route, restore, close the route unless `needsRestart`). Plus `String? restoreFlowMessage(AppLocalizations l10n, RestoreFlowEnd end)` (null for `cancelled`/`needsRestart`). -- one flow, two entry points.
- `lib/ui/screens/backup/backup_screen.dart` -- `restore()` captures messenger, tab navigator, `ShellNavigation.maybeOf`, margin and l10n, awaits `runRestoreFlow`, then for `restored`/`restoredWithErrors` pops the tab to root and selects `TabId.home`, and shows `restoreFlowMessage` as today. Behavior unchanged.
- `lib/ui/screens/backup/restore_onboarding_step.dart` -- `RestoreOnboardingStep` (`ConsumerWidget`, `static const Key restoreRowKey`): `OnboardingStepLayout(title: backupOnboardingTitle, body: backupOnboardingBody, control: PrefGroup[PrefRow(icon: PhosphorIconsRegular.clockCounterClockwise, label: backupRestore)])`. The tap captures the messenger, margin (`ShellInsets.scrollBottom`) and l10n, awaits `runRestoreFlow`, and shows `restoreFlowMessage` as a floating snackbar. No navigation of its own: success swaps home through the adopted settings.
- `lib/ui/screens/backup/register_restore_onboarding.dart` -- `const String kRestoreOnboardingStepId = 'restore'` and `registerRestoreOnboarding(AppRegistrations r)` registering the step at `OnboardingOrder.restore` with no `write`.
- `lib/ui/shell/registrations.dart` -- call `registerRestoreOnboarding(r)` in `buildRegistrations` for every flavor; update the `OnboardingOrder` doc.
- `lib/l10n/app_en.arb` + `flutter gen-l10n` -- add, with descriptions: `backupOnboardingTitle` "Welcome to BudgetMane", `backupOnboardingBody` "Tap Next to set up a few basics, or restore a backup from your old phone to pick up where you left off."
- `test/ui/screens/restore_onboarding_test.dart` -- new; `BudgetManeApp(registrations: buildRegistrations())` over a test DB, fake SMS channels (capture off) and a `_FakeRestore` notifier like `backup_screen_test`'s whose `restore()` (for `restored`) saves `AppSettings(onboardingDone: true, readSms: false)` plus one budget through the repositories and `adopt`s them, mirroring steps 6–7:
  - registration: step id `restore` is first in both flavors and `OnboardingOrder.restore` is taken;
  - first screen: title (header semantics), body, the row, Next leads to the period step;
  - every matrix row: cancel at pick and at confirm (and back on the confirmation), newer, invalid, rolledBack (each: still on the restore step, `onboardingDone` false in provider and DB, right snackbar or none), needsRestart (restart screen stays, back consumed), restored (Restoring shown while gated, back consumed, then `AppShell` on Home showing the restored budget, `backupRestored` snackbar), restoredWithErrors snackbar; retry after a refusal reaches the confirmation;
  - capture lost: after the restored row, open Inbox → `SmsCaptureCard` with `turnOnKey` and `pasteKey`;
  - 200% text scale on a small phone: the step has no overflow.
- `test/ui/screens/onboarding_screen_test.dart`, `test/ui/screens/sms_onboarding_settings_test.dart` -- account for the new first step (an extra Next before the period step, totals +1, id lists start with `restore`); no assertion is dropped.
- `test/state/commands/restore_command_test.dart` -- add with the real host: install B not onboarded (`AppSettings()` stored) restores an onboarded backup → `settingsProvider.onboardingDone` and the stored value are true; and a step 4–6 failure from a not-onboarded B leaves both false.
- `test/ui/screens/backup_screen_test.dart` -- must pass unchanged (the refactor keeps behavior).

**Acceptance Criteria:**
- Given a fresh install, when onboarding's first screen shows, then it offers "Restore a backup" alongside Next (start setup), and the step comes from `buildRegistrations().onboarding` at `OnboardingOrder.restore`.
- Given the user chooses "Restore a backup" and confirms a valid onboarded backup, when the restore succeeds, then no further setup step shows, `onboardingDone` is the backup's value, and the app shows the shell's Home tab with the restored budget's health bar.
- Given the backup had SMS capture on and the new install has no notification access, when the restore ends, then `readSms` is false and the Inbox shows the SMS capture card with "Turn on SMS capture" and Paste SMS.
- Given the user cancels the picker or the confirmation, or the backup is refused, or the restore is rolled back, when control returns, then onboarding's first screen shows with `onboardingDone` still false, and the row and Next both work again.

## Spec Change Log

## Review Triage Log

### 2026-10-25 — Review pass
- verdicts: 19 findings — high 0, medium 0, low 15, false 4, maybe-false 0
- findings:
  - `[low]` `[reject]` (intent 1) no test runs the real restore from the onboarding UI through to the shell — the real restore is tested with the real host (`restore_command_test`, now from a not-onboarded install) and the onboarding-to-shell swap with a fake that mirrors steps 6–7; the join is one provider override, as in 6.4.
  - `[low]` `[reject]` (intent 2) level, streaks and awards on Home are not asserted after an onboarding restore — 6.4's `restore_round_trip_test` proves they equal install A's; Home renders them from `gameSnapshotProvider` exactly as after a cold start.
  - `[low]` `[patch]` (intent 3) the AC3 widget test's fake sets `readSms: false` itself, so the reconcile is not checked from onboarding — grouped with blind 2.
  - `[low]` `[patch]` (blind 1) awaiting `route.completed` delays the Backup screen's tab pop and Home switch until after the fade — `runRestoreFlow(onRestored:)` now runs right after the route closes; the Backup screen navigates there, the snackbar still waits.
  - `[low]` `[patch]` (blind 2) the new real-host onboarding restore test checks only `onboardingDone` — it now also expects `readSms` and `notificationAccessAsked` false (stored and provider).
  - `[low]` `[reject]` (blind 3) other restored settings and the ledger are not checked in the new test — the backup payload equality is 6.4's round-trip; this path adds no settings write.
  - `[low]` `[reject]` (blind 4) the rollback test rebuilds the container inline — one occurrence; no caller diverges.
  - `[false]` `[reject]` (blind 5) dead `needsRestart` arm / non-`TransitionRoute` route — Dart needs the arm for exhaustiveness after the early return; `RestoringScreen.route()` is always a `PageRouteBuilder`.
  - `[false]` `[reject]` (blind 6) `route.completed` may never resolve — `removeRoute` and navigator teardown dispose the route, which completes it; a pop completes it at the end of the reverse animation.
  - `[low]` `[reject]` (blind 7) a busy tap and a cancel both end `cancelled` — both show nothing, as in 6.4; distinguishing them adds an enum value with no user-visible use.
  - `[low]` `[reject]` (blind 8) the snackbar build is duplicated in two callers — six lines; a helper adds public surface for no named divergence.
  - `[low]` `[reject]` (blind 9) the onboarding snackbar margin is not tested against the button row — `scrollBottom` (96 + inset) exceeds the button row's height; cosmetic.
  - `[low]` `[reject]` (blind 10) some outcome tests stop short (selected tab, `onboardingDone` on needsRestart) — the restored test asserts the shell on Home; needsRestart changes no settings (6.4 tests).
  - `[low]` `[patch]` (blind 11) `backupOnboardingBody` names the "Next" button — reworded to "Set up a few basics, or restore a backup to pick up where you left off."; l10n regenerated.
  - `[false]` `[reject]` (blind 12) moved restore code may need the GymMane header — the header in `backup_screen.dart` credits its layout; the moved flow is project code with no GymMane origin.
  - `[low]` `[reject]` (edge 1) `restoredWithErrors` without adopt leaves onboarding over restored data — needs `ref.invalidate` to throw; Finish keeps the stored onboarded settings and a restart loads them (Design Notes).
  - `[low]` `[reject]` (edge 2) a tap during the Restoring route's reverse fade can start a second flow before the snackbar — 300 ms window; the guard sees an idle phase and the second flow is a normal flow.
  - `[false]` `[reject]` (edge 3) a backup with `onboardingDone` false — unreachable: export exists only on the Backup screen inside the shell.
  - `[low]` `[patch]` (edge 4) Backup screen timing differs from 6.4 — grouped with blind 1; fixed by `onRestored`.

## Design Notes

**Why a step, not a button on the period step:** `OnboardingOrder.restore = 0` was reserved for this, and a step needs no edit to `OnboardingScreen` (the shared-files rule is "via registry only"). Its Next is "start setup"; the progress label counts it like any step.

**Why no navigation on success:** Story 6.4's step 7 adopts the restored settings, and `BudgetManeApp` swaps `home` on `onboardingDone`, so Home appears under the Restoring route by itself; the flow only closes that route. Capturing before the first `await` is required because the step widget is disposed by that swap.

**Edges kept as-is:** a backup with `onboardingDone` false (not reachable: export exists only inside the shell) restores and stays on onboarding. A `restoredWithErrors` whose adopt did not run stays on onboarding; `OnboardingCommand.complete` already keeps stored onboarded settings on Finish, and a restart loads them. After the swap, the importer's post-onboarding drain is owed and runs at step 9 like any drain; its "New bank SMS…" note may follow the restore snackbar when capture stayed on.

## Verification

**Commands:**
- `flutter gen-l10n` -- expected: regenerated `lib/l10n/app_localizations*.dart`, committed.
- `flutter analyze` -- expected: No issues found.
- `flutter test` -- expected: all pass, including `architecture_test`, the new `restore_onboarding_test`, `backup_screen_test`, `restore_command_test`, and the updated onboarding and SMS onboarding tests.

## Auto Run Result

Status: done

**Summary:** Onboarding's first screen is a "Welcome to BudgetMane" step at `OnboardingOrder.restore`, registered through the onboarding registry in every flavor, with a "Restore a backup" row beside onboarding's own Next (start setup). The row runs Story 6.4's pick → validate → confirm → Restoring flow, now one shared `runRestoreFlow` that the Backup screen also uses. A successful restore adopts the backup's settings, so the app swaps onboarding for the shell on Home with "Backup restored". Cancel, refusal and rollback leave the user on the first step with `onboardingDone` false.

**Deviation from the spec:** `runRestoreFlow` waits for the Restoring route's exit transition before returning. A snackbar shown during the fade over the full shell (every tab hosts a root `Scaffold`) threw "multiple heroes that share the same tag". After review, `onRestored` runs the Backup screen's navigation right after the route closes, so only the snackbar waits.

**Files changed:**
- `lib/ui/screens/backup/restore_flow.dart` -- new: `RestoreFlowEnd`, `runRestoreFlow(context, ref, {onRestored})`, `restoreFlowMessage`.
- `lib/ui/screens/backup/backup_screen.dart` -- restore now calls the shared flow; same behavior.
- `lib/ui/screens/backup/restore_onboarding_step.dart` -- new: the welcome step with the Restore row and the outcome snackbar.
- `lib/ui/screens/backup/register_restore_onboarding.dart` -- new: registers the step (`restore`, order 0, no write).
- `lib/ui/shell/registrations.dart` -- calls the registration; `OnboardingOrder` doc.
- `lib/l10n/app_en.arb` + generated `app_localizations*.dart` -- `backupOnboardingTitle`, `backupOnboardingBody`.
- Tests: new `test/ui/screens/restore_onboarding_test.dart` (15 tests); `onboarding_screen_test` and `sms_onboarding_settings_test` updated for the new first step; `restore_command_test` gains two real-host cases from a not-onboarded install.

**Review findings:** 19 findings (high 0, medium 0, low 15, false 4). 3 entries patched, all low: the Backup screen navigation timing (`onRestored`), the reconcile assertions in the real-host onboarding test, and the body copy no longer naming the Next button. 0 deferred. Rejected, with reasons in the triage log: the unintegrated UI-to-real-restore path and Home's derived values (covered by 6.4's round trip), shallow test assertions, the busy-vs-cancel result, snackbar duplication and onboarding margin, the 300 ms re-tap window, the not-adopted `restoredWithErrors` edge; false: the dead switch arm, a never-completing route, the GymMane header, and an un-onboarded backup.

**Follow-up review recommendation:** false. Patched entries by verdict: high 0, medium 0, low 3.

**Verification:**
- `flutter gen-l10n` -- regenerated and committed.
- `flutter analyze` -- No issues found.
- `flutter test` -- 2008 passed, before and after the patches.
- Matrix audit: every row has a passing test in `restore_onboarding_test.dart`.

**Residual risks:**
- No device run: the real picker, TalkBack, and the onboarding-to-shell swap over drift_flutter's background isolate (6.4's deferred item) need the Story 6.6 device pass.
- `sprint-status.yaml` was not updated (6-5 still `backlog`).
- `bmad-build-auto-result-6-5-restore-from-onboarding.md` is the earlier blocked run's note, committed with this story so the tree is clean; it can be `git rm`'d.
