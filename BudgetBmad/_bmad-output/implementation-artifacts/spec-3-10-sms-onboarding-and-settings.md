---
title: 'Story 3.10: SMS onboarding and settings'
type: 'feature'
created: '2026-10-22'
status: 'done'
baseline_commit: 'b33962276d587cd88c17ac182ebee48d1d5d3ee1'
baseline_revision: 'b33962276d587cd88c17ac182ebee48d1d5d3ee1'
review_loop_iteration: 0
followup_review_recommended: false
context:
  - '{project-root}/_bmad-output/implementation-artifacts/epic-3-context.md'
  - '{project-root}/_bmad-output/planning-artifacts/architecture/architecture-BudgetMane-2026-10-15/ARCHITECTURE-SPINE.md'
warnings: ['oversized']
deferred: []
---

<intent-contract>

## Intent

**Problem:** Story 3.9's capture pipeline is inert: `readSms` can't be turned on anywhere, onboarding has no SMS step, nothing tells the user when capture is off, restricted or unavailable, and Story 3.8's debug trigger is still registered.

**Approach:**
- Add an SMS onboarding step, registered only on notify flavors. It turns on capture through the draft and has an auto-add toggle.
- Extend the mirror for the onboarding window.
- Make the onboarding command apply the registry and trigger a drain after commit (through the importer, not the channel).
- Add Settings toggles for auto-add and SMS capture, with a `clearPending` command.
- Add a shared `SmsCaptureCard` (off, restricted and unavailable states, with a paste fallback) on Inbox and Settings, and a "Turn on SMS capture" action in Home's empty state.

Build Story 3.10 as written in `epic-3-import-from-bank-sms.md` (its ACs are the contract); the spine (AD-3, AD-9) wins on conflict.

## Boundaries & Constraints

**Always:**
- **Domain (pure):**
  - `SmsCaptureOff` gains `final int apiLevel` (default `0`, included in equality), and `classifySmsCapture` passes `status.apiLevel`.
  - `bool needsRestrictedGuidance(SmsCaptureState state, {required bool notificationAccessAsked})` in `lib/domain/parsing/rules/restricted_guidance.dart` returns `state is SmsCaptureOff && state.apiLevel >= 33 && notificationAccessAsked`.
  - `Set<String> registrySenderKeys(List<Bank> registry)` (every bank's `senderKeys`) lives in `lib/domain/parsing/rules/registry_sender_keys.dart`.
- **Draft:** `OnboardingDraftNotifier` gains `setReadSms(bool)` and `setAutoAdd(bool)`.
- **Mirror** (`smsSenderMirrorProvider`): before `onboardingDone`, when `onboardingDraftProvider.readSms` is true, it pushes `registrySenderKeys(banks)` (the registry-derived keys); otherwise the existing rules apply. The draft holds `readSms` only in memory, so a killed process (abandoned onboarding) pushes `{}` on the next start. After commit, the next emission pushes the active rules.
- **Registration:**
  - `buildRegistrations({bool smsCapture = false})` calls `registerSmsOnboarding(r)` only when `smsCapture` is true.
  - `bootstrap` resolves `flavorHasNotifyProvider.future` (an error counts as `false`) and returns it with the container. `main` passes it to `buildRegistrations(smsCapture: …)`.
  - The `registerSmsDebug(r)` call and its import are removed from `buildRegistrations`. The agent cannot delete files, so `lib/ui/screens/sms/register_sms_debug.dart`, `YouOrder.smsDebug` and the `smsDebugOpenCaptureSettings` key stay until a human `git rm`s them (listed in the Auto Run Result).
- **SMS step:** `registerSmsOnboarding` (`lib/ui/screens/onboarding/register_sms_onboarding.dart`) registers the step with id `sms`, at `OnboardingOrder.sms`, with no `write`.
  - The step is `SmsStep` (`lib/ui/screens/onboarding/sms_step.dart`) in `OnboardingStepLayout`.
  - **Intro:** one short paragraph saying BudgetMane reads only bank SMS notifications from known senders and nothing leaves the phone.
  - **By capture state:**
    - `available` with draft `readSms`: a status row "SMS capture is on" (an icon plus text).
    - Otherwise (unless unavailable): a "Turn on SMS capture" `SecondaryButton`. It calls `draft.setReadSms(true)` and then `smsImportNotifier.openSmsCaptureSettings()`.
    - Restricted (`needsRestrictedGuidance`): the restricted-settings guidance.
    - `unavailable(lowRamLegacy | noDefaultSmsApp)`: one sentence explaining that reason, and no Turn-on button.
  - **Auto-add:** a toggle bound to `draft.autoAdd`, default on.
  - **Paste fallback:** a line explaining that paste is the alternative.
  - Next is never blocked.
- **Onboarding command (AD-3: settings + `sender_rules`):** inside its one `db.transaction`, after the step writes and before saving the settings, it calls `SenderRepository.applyRegistry()`, on every flavor and only when it isn't adopting already-onboarded settings. When it saves the draft it keeps `notificationAccessAsked` as `stored.notificationAccessAsked || draft.notificationAccessAsked`, because `openSmsCaptureSettings` writes it to storage mid-onboarding. It never calls the SMS channel.
- **Post-onboarding drain:**
  - **Trigger:** `SmsImportNotifier` listens to `settingsProvider`. When `onboardingDone` goes from `false` to `true`, it calls `drain(afterOnboarding: true)`.
  - **Report:** `DrainReport` gains `afterOnboarding`.
  - **Feedback:** `SmsImportFeedback` shows the result snackbar ("3 added · 1 to review") when the drain imported something. When an `afterOnboarding` drain that called the channel imported nothing, it shows "New bank SMS will land here as they arrive." (`smsImportReady`). Both appear as Home opens.
- **Capture settings command:** `SmsCaptureSettingsCommand` (`lib/state/sms/sms_capture_settings_command.dart`, a `Notifier<void>`).
  - **`turnOn()`:** writes `readSms = true` through `SettingsNotifier`. If the capture state is not `available`, it calls `openSmsCaptureSettings()`. The return-from-Settings drain is the existing resume trigger.
  - **`turnOff()`:** writes `readSms = false`, then calls `smsChannelClient.clearPending()`. A `SmsChannelError` is swallowed after the write; this is the only caller of `clearPending`. The mirror then pushes `{}`.
  - `SettingsNotifier` gains `setReadSms(bool)` and `setAutoAdd(bool)`.
- **Settings screen:** a new `PrefGroup` "SMS".
  - **Auto-add:** an "Auto-add confident matches" switch row bound to `autoAdd`, persisted through `setAutoAdd`.
  - **SMS capture:** an "SMS capture" switch row (only when the capture state is not `unavailable(noNotifyFlavor)`) bound to `readSms`, calling `turnOn`/`turnOff`. Under it, the hint "To fully stop it, turn off BudgetMane's notification access in Android Settings."
  - **Card:** `SmsCaptureCard` when the state is `off` or `unavailable`.
  - **Rows:** switch rows are at least 48dp, read by TalkBack as switches with their label and state, and colour is never the only signal.
- **`SmsCaptureCard`** (`lib/ui/widgets/sms_capture_card.dart`) is a `surface-raised` card that renders nothing when the state is `available`, loading or an error. Every variant has a "Paste SMS" `SecondaryButton` that opens `showPasteSmsSheet`. By state:
  - **`off`:** "SMS capture is off." with a "Turn on SMS capture" button (`turnOn`), plus the restricted guidance when `needsRestrictedGuidance`.
  - **`unavailable(noNotifyFlavor)`:** "This build imports by paste only."
  - **`unavailable(lowRamLegacy)` / `unavailable(noDefaultSmsApp)`:** one sentence each giving the reason.
- **`RestrictedSettingsGuidance`** (`lib/ui/widgets/restricted_settings_guidance.dart`): a heading "If Android said this setting is restricted", three numbered localized steps (open app settings, open the ⋮ menu and tap "Allow restricted settings", then come back and turn on SMS capture), and an "Open app settings" button calling `openAppDetails()`. It is used by the SMS step and the card.
- **Inbox:** `SmsCaptureCard` sits above the review list.
- **Home:** when the recent list is empty and the capture state is `off`, a "Turn on SMS capture" `SecondaryButton` (`turnOn`) sits next to Add, in a `Wrap`.
- **l10n:** new `sms*` keys with descriptions (plain text, numbered steps as separate keys); `flutter gen-l10n`. There are no string literals in `ui/`.
- **UI definition of done:** UX-DR36/38/40/42/43/44/46/47; 2.0 text scale.

**Never:**
- Kotlin changes;
- any `clearPending` caller other than `turnOff`;
- the onboarding command calling the channel;
- de-duplicating mirror pushes;
- a schema change;
- blocking onboarding on capture state;
- a separate auto-add onboarding step (`OnboardingOrder.autoAdd` stays unused);
- deleting files (the policy blocks it).

## I/O & Edge-Case Matrix

| Scenario | Input / State | Expected |
|---|---|---|
| Step registered | `smsCapture: true` | steps: period, currency, sms, theme (sms between currency and theme) |
| Paste-only flavor | `smsCapture: false` | no sms step; the Inbox card reads "This build imports by paste only." with Paste SMS |
| Debug trigger | any build | no `smsDebug` You section |
| Turn on in onboarding | tap "Turn on SMS capture" | draft `readSms = true`; `openSmsCaptureSettings` called; the mirror pushes the registry keys while `onboardingDone` is false |
| Draft off | not tapped | the mirror pushes `{}` during onboarding |
| Back from Settings, available | resume with access | the step shows "SMS capture is on"; Next works |
| Restricted | `off`, apiLevel 33, `notificationAccessAsked` true | guidance and "Open app settings" (calls `openAppDetails`) on the step, the Inbox card and the Settings card |
| Not restricted | `off`, apiLevel 31, or `notificationAccessAsked` false | no guidance |
| Unavailable reasons | `lowRamLegacy` / `noDefaultSmsApp` | one-sentence reason on the step and the card, plus Paste SMS; no Turn-on button |
| Commit | Finish with draft `readSms` and `autoAdd` | one transaction stores `readSms`, `autoAdd`, `onboardingDone` and the applied registry rules; no channel call from the command; `notificationAccessAsked` kept true; the mirror pushes the active rules |
| Commit rollback | `applyRegistry` throws | nothing is saved; the onboarding error shows |
| Post-commit drain, imported | 3 auto + 1 review buffered | snackbar "3 added · 1 to review" on Home |
| Post-commit drain, empty | nothing buffered | "New bank SMS will land here as they arrive." |
| Post-commit, not available | capture `off` | no drain, no message |
| Settings auto-add | toggle off | `autoAdd` persisted false |
| Settings capture on, access off | toggle on | `readSms` true; `openAccessSettings` called; on resume with access, a drain runs |
| Settings capture off | toggle off | `readSms` false; `clearPending` called once; the mirror pushes `{}`; the revoke hint shows |
| Back on after off | toggle on again | cleared messages are not imported (none pending) |
| Home empty, off | no transactions, capture `off` | "Turn on SMS capture" next to Add |
| Home empty, available | — | only Add |

</intent-contract>

## Code Map

- `lib/state/onboarding/onboarding_draft_provider.dart` -- the draft setters to extend.
- `lib/state/commands/onboarding_command.dart` -- `complete(writes)`: one transaction, it loads the stored settings and saves the draft, then `adopt`s. Add the `notificationAccessAsked` merge.
- `lib/state/registries/onboarding_step_registry.dart` -- `OnboardingStep(id, order, widget, write)`. `lib/ui/screens/onboarding/register_onboarding.dart` -- the core steps pattern. `onboarding_steps.dart` -- `OnboardingStepLayout` and the step widgets to copy. `onboarding_screen.dart` -- paging and Finish (no changes expected).
- `lib/ui/shell/registrations.dart` -- `buildRegistrations()` (many tests call it with no args, so keep the default `false`), `OnboardingOrder.sms = 30`, and `registerSmsDebug(r)` to remove.
- `lib/main.dart` -- `bootstrap(db)` returns the container (change it to return the flag too, or add a second step); `main` builds the registrations. `test/main_test.dart` calls `bootstrap`; keep it compiling.
- `lib/state/sms/sms_sender_mirror_provider.dart` -- `SmsSenderMirror.build` (the push rules).
- `lib/state/sms/sms_import_notifier.dart` -- `drain()`, `DrainReport`, `openSmsCaptureSettings`, `openAppDetails`; `lib/ui/screens/sms/sms_import_feedback.dart` -- the report handling (seq, post-frame).
- `lib/state/sms/sms_capture_available_provider.dart` -- `smsCaptureAvailableProvider`, `smsChannelClientProvider`; `lib/domain/parsing/model/sms_capture_state.dart`, `sms_capture_unavailable_reason.dart`; `lib/domain/parsing/rules/classify_sms_capture.dart` (+ tests in `test/domain/parsing/`).
- `lib/state/settings/settings_provider.dart` -- `SettingsNotifier._commit`, `markNotificationAccessAsked` (the setter pattern).
- `lib/data/repositories/sender_repository.dart` -- `applyRegistry()`; `lib/state/sms/sender_repository_provider.dart`; `lib/domain/parsing/model/banks.dart` (`banks`, `Bank.senderKeys`).
- `lib/ui/screens/settings/settings_screen.dart` -- the `PrefGroup`/`PrefRow` layout (add a switch row widget alongside `pref_row.dart` if none exists); `lib/ui/widgets/rows/pref_row.dart`.
- `lib/ui/screens/inbox/inbox_screen.dart` (the list's top), `lib/ui/screens/home/recent_slot.dart` (the empty state: `ledgerRecentEmpty` with the Add `SecondaryButton`), `lib/ui/screens/paste_sms_sheet/paste_sms_sheet.dart` (`showPasteSmsSheet`).
- Tests:
  - `test/support/fake_sms_channels.dart` (`FakeSmsChannel`: `clearPending`, `pushes`, `order`, status);
  - `test/ui/screens/onboarding_screen_test.dart` (the onboarding flow) and `test/state/commands/onboarding_command_test.dart`;
  - `test/ui/screens/settings_screen_test.dart`;
  - `test/state/sms/sms_sender_mirror_provider_test.dart`, `sms_drain_test.dart`;
  - `test/ui/screens/sms_import_feedback_test.dart`.

## Tasks & Acceptance

**Execution:**
- [x] Domain: `SmsCaptureOff.apiLevel` plus `classifySmsCapture`; `restricted_guidance.dart`; `registry_sender_keys.dart`; with tests.
- [x] State:
  - the draft setters and the `SettingsNotifier` setters;
  - the mirror's onboarding rule;
  - the onboarding command merge;
  - `SmsImportNotifier`'s onboarding-done trigger, plus `DrainReport.afterOnboarding`;
  - `sms_capture_settings_command.dart`;
  - with tests: the mirror, the command, `turnOn`/`turnOff` (the only `clearPending`), and the post-onboarding drain.
- [x] `lib/main.dart` and `lib/ui/shell/registrations.dart` -- the `smsCapture` flag, the debug call removed, `registerSmsOnboarding`.
- [x] UI:
  - `register_sms_onboarding.dart`, `sms_step.dart`;
  - `lib/ui/widgets/sms_capture_card.dart`, `restricted_settings_guidance.dart`;
  - the Settings rows;
  - the Inbox card;
  - the Home empty-state action;
  - the `SmsImportFeedback` ready message.
- [x] `lib/l10n/app_en.arb` and the regenerated `lib/l10n/app_localizations*.dart`.
- [x] Widget tests covering every UI matrix row, the onboarding flow end to end (turn on → Finish → snackbar on Home), and 2.0 text scale for the step, the card and the Settings rows.

**Acceptance Criteria:**
- Given the full test suite, when it runs, then every matrix row is covered and passes.
- Given `flutter analyze`, when it runs, then it reports no issues.

## Spec Change Log

## Review Triage Log

### 2026-10-22 — Review pass
- verdicts: 37 findings — high 0, medium 2, low 30, false 5, maybe-false 0
- findings:
  - `low` `patch` (verification-gap 1) `bootstrap`'s `smsCapture` flag is never asserted. Fixed: `main_test` covers true, false and a throwing flag.
  - `low` `patch` (verification-gap 2) A failed post-onboarding drain suppressing the ready message is untested. Fixed: a test with a `fetchPending` channel error.
  - `low` `patch` (verification-gap 3) The `turnOn` and `turnOff` failure paths are untested. Fixed: a `turnOff` write-failure test (no `clearPending`), and a card/Home Turn-on `settingsSaveFailed` widget test.
  - `low` `reject` (verification-gap other a) The `_afterOnboardingOwed` merge is untested. It needs the lock held as onboarding commits, which only a restore (Epic 6) can do.
  - `low` `reject` (verification-gap other b) The draft's forced `readSms: false` is untested. The stored default is already false before onboarding, so the case is unreachable.
  - `medium` `patch` (blind 1) The Settings switch opens access settings on `lowRamLegacy`/`noDefaultSmsApp`. Fixed: `turnOn` opens settings only from `SmsCaptureOff`, and the switch shows only for `off`/`available`.
  - `low` `reject` (blind 2) The switch (`readSms`) and the card (access) can disagree. The AC ties the switch to the persisted setting and the card to the capture state; the card's Turn-on re-opens access, which is the helpful action.
  - `low` `reject` (blind 3) An SMS arriving between `clearPending` and the `{}` mirror push survives `turnOff`. The window is one local channel round trip, and closing it needs a mirror ack API.
  - `low` `patch` (blind 4) The onboarding Turn-on ignores errors and the current state. Fixed: no settings when already available, no button while loading, and a `settingsSaveFailed` snackbar on error.
  - `low` `reject` (blind 5) `bootstrap` has no timeout on the flavor call. The platform channel always answers or throws `MissingPluginException`, which is handled.
  - `low` `patch` (blind 6) The `bootstrap` return value is untested. Same as verification-gap 1.
  - `low` `reject` (blind 7) An owed `afterOnboarding` flag can linger. Same reachability as verification-gap other a.
  - `low` `reject` (blind 8) The draft overwrites other stored fields. `notificationAccessAsked` is the only field written mid-onboarding.
  - `false` `reject` (blind 9) The registry-key mirror path is redundant. AD-9 specifies registry-derived keys during onboarding, independent of `sender_rules`.
  - `low` `reject` (blind 10) There's no in-flight guard on the switches and Turn-on buttons. A second tap only repeats an idempotent write and settings open.
  - `low` `patch` (blind 11) Failure paths are untested. Covered by verification-gap 3; the commit-rollback UI goes through the existing onboarding finish-failure path.
  - `low` `reject` (blind 12) The spec bookkeeping and the leftover debug files. Tracking is handled at finalize, and the leftovers are listed for a human `git rm` (deletions are blocked).
  - `low` `patch` (blind 13) The step shows Turn-on while loading, and the `noNotifyFlavor` arm is dead. Fixed with blind 4 (no button while loading); the dead arm is kept as defensive.
  - `low` `reject` (edge 1) `turnOn` saves `readSms` and then fails to mark access asked. The setting is correct; the failure snackbar only reports the second write.
  - `medium` `patch` (edge 2) The Settings switch on unavailable devices. Same as blind 1.
  - `low` `patch` (edge 3) Turn-on is shown when already available. Same as blind 4.
  - `low` `patch` (edge 4) The step swallows a `DataError`. Same as blind 4.
  - `low` `reject` (edge 5) The owed flag outlives a dropped rerun. Same as verification-gap other a.
  - `low` `reject` (edge 6) `afterOnboarding` is lost under a restore. A restore can't run during onboarding.
  - `low` `reject` (edge 7) Adopting already-onboarded settings shows the ready message. That only happens after a failed settings load at startup; it's harmless copy.
  - `low` `patch` (edge 8) "Nothing new" beats the ready message. Fixed: `afterOnboarding` is checked first.
  - `low` `reject` (edge 9) An abandoned onboarding leaves buffered messages pending. They import once capture is turned on, which matches the epic's "SMS arriving during onboarding are buffered".
  - `low` `reject` (edge 10) A flavor flag that fails at `bootstrap` drops the step. `HAS_NOTIFY` is a local `BuildConfig` read.
  - `false` `reject` (edge 11) The card ignores `available` with `readSms` off. The AC shows the card only for capture `off`/`unavailable`; the Settings switch covers `readSms`.
  - `low` `reject` (edge claim 12) The rollback "error shows" is tested at the state layer only. The onboarding screen shows its error for any thrown exception from `complete` (covered by the existing onboarding tests).
  - `low` `reject` (intent 1) The result shows "as Home opens", not before Home. This is a documented reading (Design Notes); UX-DR18 says "then … shows the result".
  - `low` `patch` (intent 2) The flavor gate isn't tested through `bootstrap`. Same as verification-gap 1.
  - `low` `reject` (intent 3) The debug trigger is unregistered, not removed. The deletion policy blocks the agent; listed for a human `git rm`.
  - `low` `reject` (intent 4) Device behaviour is faked. This is a device story; the on-device check is a manual follow-up.
  - `false` `reject` (intent 5) "Abandoned" is narrowed to process death. The draft is in-memory by design (AD-9 Mirror).
  - `false` `reject` (intent 6) The drain condition moved to the importer. The observable behaviour is identical, and it is tested.
  - `false` `reject` (intent 7) Surface notes. These are descriptive and consistent with the epic.

## Design Notes

- **Where the post-onboarding result shows:** the root switches to Home the moment the commit adopts `onboardingDone`, so the drain's result appears as Home opens, through the existing feedback listener. UX-DR18 ("then imports bank SMS still on screen and shows the result") and the AC's "otherwise Home opens with …" both hold.
- **The commit drain lives in the importer:** it is triggered by `onboardingDone` turning true, so the command stays channel-free (AD-3).
- **Gating the step at bootstrap:** the step is gated at bootstrap from `HAS_NOTIFY`, so a paste-only build never registers it. Tests opt in with `buildRegistrations(smsCapture: true)`.

## Verification

**Commands:**
- `flutter --version` -- expected: 3.47.7 (put `C:\Users\abhin\flutter\bin\cache\dart-sdk\bin` first on PATH)
- `flutter gen-l10n` -- expected: no errors
- `flutter analyze` -- expected: No issues found
- `flutter test` -- expected: all pass

**Manual checks (if no CLI):**
- Device (optional for this build; on an Android 13+ device or emulator): onboard with "Turn on SMS capture", grant access, finish, then `adb emu sms send` a bank SMS → it lands; turn capture off in Settings → nothing new is buffered.

## Auto Run Result

Status: done

**Summary:** SMS capture can now be turned on.
- **Onboarding step:** notify flavors get an SMS step between currency and theme, gated at `bootstrap` from `HAS_NOTIFY`. It has:
  - a short explanation;
  - "Turn on SMS capture" (sets the draft's `readSms` and opens access settings unless already available);
  - an auto-add toggle;
  - restricted-settings guidance on API 33+ after a visit left access off;
  - one-sentence reasons for the unavailable states;
  - a paste fallback.
- **Mirror during onboarding:** pushes the registry keys while the draft's `readSms` is on, so SMS that arrive are buffered.
- **Commit:** the onboarding command applies the registry and saves the settings in one transaction, keeps `notificationAccessAsked`, and never calls the channel.
- **First import:** the importer drains when `onboardingDone` turns true. Home opens with the result snackbar, or "New bank SMS will land here as they arrive."
- **Settings:** auto-add and SMS capture switches. Turning capture off is the only `clearPending` caller.
- **`SmsCaptureCard`:** on Inbox and Settings, for the `off` and `unavailable` states, with Paste SMS.
- **Home:** the empty state gets "Turn on SMS capture" when capture is off.
- **Debug trigger:** Story 3.8's is unregistered.

**Files changed:**
- Domain: `SmsCaptureOff.apiLevel`, `classify_sms_capture.dart`, `restricted_guidance.dart` and `registry_sender_keys.dart` (both new).
- State:
  - `onboarding_draft_provider.dart`, `settings_provider.dart` (the setters);
  - `onboarding_command.dart` (`applyRegistry` and the flag merge);
  - `sms_sender_mirror_provider.dart` (the onboarding rule);
  - `sms_import_notifier.dart` (the post-onboarding drain and `DrainReport.afterOnboarding`);
  - `sms_capture_settings_command.dart` and `restricted_guidance_provider.dart` (both new).
- App: `lib/main.dart` (`bootstrap` returns `smsCapture`); `lib/ui/shell/registrations.dart` (`buildRegistrations(smsCapture:)`, the debug call removed).
- UI:
  - `register_sms_onboarding.dart`, `sms_step.dart`;
  - `widgets/sms_capture_card.dart`, `restricted_settings_guidance.dart`, `rows/pref_switch_row.dart` (all new);
  - `settings_screen.dart`, `inbox_screen.dart`, `recent_slot.dart`, `sms_import_feedback.dart`.
- l10n: the new `sms*` keys and the regenerated files.
- Tests:
  - new: `restricted_guidance_test.dart`, `sms_onboarding_and_settings_test.dart`, `sms_onboarding_settings_test.dart`;
  - updated: `main_test`, the capture-state tests, `settings_screen_test`, `sms_drain_test`, `sms_import_feedback_test`.

**Needs a human `git rm`:** the agent's policy blocks deletions. Nothing references these and they still compile.
- `lib/ui/screens/sms/register_sms_debug.dart`;
- `YouOrder.smsDebug` in `lib/ui/shell/registrations.dart`;
- the `smsDebugOpenCaptureSettings` key (and its `@` entry) in `lib/l10n/app_en.arb`, then rerun `flutter gen-l10n`.

**Review findings:** 37 findings, 1 pass (high 0, medium 2, low 30, false 5).
- **Patched:** 15 rows. The medium entry was the Settings switch and `turnOn` opening access settings on devices that can't capture. The low fixes:
  - the onboarding Turn-on (already available, loading, a save failure);
  - the ready message winning over "Nothing new";
  - tests for the `bootstrap` flag, the failed post-onboarding drain, and the `turnOff`/`turnOn` failures.
- **Deferred:** none.
- **Rejected:** 22, each with its reason in the triage log. The main ones:
  - the `clearPending` versus mirror-push race window;
  - the merges of the owed `afterOnboarding` flag (unreachable before Epic 6);
  - the switch and the card reflecting different things (as spec'd);
  - device behaviour faked in tests;
  - the debug files left for a human.

**Follow-up review recommended:** false. Patched by verdict: high 0, medium 2 rows (1 entry), low 13.

**Verification:**
- Flutter 3.47.7.
- `flutter gen-l10n`: clean.
- `flutter analyze`: no issues.
- `flutter test`: 1411 pass.
- Every matrix row is covered by a passing test.
- No device run.

**Residual risks:**
- **Untested on a device:** the device story is unverified on Android 13+. That covers the restricted-settings path, notification access, and SMS still on screen at grant time. Run the manual check in Verification.
- **`turnOff` race:** an SMS arriving in the brief window between `clearPending` and the empty mirror push can stay buffered and import once capture is turned back on.
- **Switch and card can disagree:** the Settings switch reflects `readSms` and the card reflects access, so they can disagree, for example switch on with the card saying capture is off.
- **Sprint status:** `sprint-status.yaml` still lists `3-10-sms-onboarding-and-settings: backlog`.
