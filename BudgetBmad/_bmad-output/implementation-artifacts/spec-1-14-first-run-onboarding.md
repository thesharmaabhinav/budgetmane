---
title: 'Story 1.14: First-run onboarding'
type: 'feature'
created: '2026-10-18'
baseline_revision: 'b621b9aaa81902853e77ade6c15400ddd6772c97'
status: 'done'
review_loop_iteration: 0
followup_review_recommended: false
context:
  - '{project-root}/_bmad-output/implementation-artifacts/epic-1-context.md'
  - '{project-root}/_bmad-output/implementation-artifacts/spec-1-13-this-period-s-totals-on-home.md'
warnings: ['oversized']
deferred: []
---

<intent-contract>

## Intent

**Problem:** A new install opens straight on Home with default settings; there is no first-run setup, and Story 1.6's onboarding-step registry has no screen or command consuming it.

**Approach:** Gate `BudgetManeApp` on `onboardingDone`: while false it shows an `OnboardingScreen` that pages through the registry's steps (core: period start day, default currency, theme). The steps edit an in-memory settings draft; Finish runs one onboarding command that saves the draft with `onboardingDone = true` and runs every step's `write`, all inside one `db.transaction`, then the app shows Home.

## Boundaries & Constraints

**Always:**
- Core steps register through `registerOnboarding(r)` in `lib/ui/screens/onboarding/register_onboarding.dart`, called from `buildRegistrations()`, at `OnboardingOrder.periodStartDay` 10, `defaultCurrency` 20, `theme` 50 (constants beside `TabOrder` in `registrations.dart`; reserve `restore` 0, `sms` 30, `autoAdd` 40 as documented gaps, unregistered). Ids `periodStartDay`, `defaultCurrency`, `theme`.
- `OnboardingScreen(steps: …)` and the command know nothing about specific steps: they iterate `r.onboarding.steps` (sorted) and each step's optional `write`. Adding a step = one `register` call in a new file + one line in `buildRegistrations()`.
- Draft = `onboardingDraftProvider` (`AppSettings`, starts from `settingsProvider`'s current value, in-memory only, never persisted before Finish). Core step widgets read/edit it via its notifier.
- Command (AD-3) in `lib/state/commands/onboarding_command.dart`: one `db.transaction` that awaits each step's `write` in order, then `SettingsRepository.save(draft.copyWith(onboardingDone: true))`. Any exception → whole transaction rolls back, rethrown as `DataError` (pass `DataError` through). Only after commit does `settingsProvider` state become the saved value (new `SettingsNotifier.adopt(AppSettings)`, no write, marks loaded).
- While onboarding shows, the app theme follows the draft's theme (live preview); after it, `settingsProvider`'s.
- Screen: progress label "Step {current} of {total}", the step widget (scrolls), footer `PrimaryButton` "Next" / "Finish" on the last step, plus `SecondaryButton` "Back" on steps after the first. Finish disabled while saving; on failure an inline localized error (`onboardingFinishFailed`) shows above the footer, user stays on the last step, Finish retries. Error clears on next attempt.
- System back: step > 0 → previous step (draft kept); step 0 → `PopScope` lets the root route pop, so the app exits; nothing written. Back is ignored while saving.
- No string literals in `ui/`; new ARB keys prefixed `onboarding*`; tokens only; TalkBack: step title is `Semantics(header)`; layout holds at 200% text scale; tap targets ≥48dp.

**Never:**
- A schema change, new dependency, or persisting draft values before Finish.
- Restore, SMS, auto-add steps or a first scan (Epics 3/6); editing `lib/ui/shell/app_shell.dart` or `shell_entries.dart`; changing `OnboardingStep`/`OnboardingWrite` signatures.
- Writing settings rows one by one through `SettingsNotifier` setters during onboarding.

## I/O & Edge-Case Matrix

| Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----------|--------------|---------------------------|----------------|
| First launch | empty `settings` table | onboarding step 1/3 (period day 1), then INR, then System | N/A |
| Already done | stored `onboardingDone = true` | Home; onboarding never built | N/A |
| Finish with picks | day 15, USD, Dark, Finish | one transaction stores 15/USD/dark/`onboardingDone=true`; Home shows | N/A |
| Finish with defaults | Next, Next, Finish | stored defaults + `onboardingDone=true` | N/A |
| Write fails | a step `write` throws or settings save throws | no settings row changed, `onboardingDone` still false in DB and state, error text shown, Finish enabled | `DataError` caught in screen |
| Back mid-flow | on step 2, system back | step 1, picked day kept | N/A |
| Back on first | step 1, system back | `SystemNavigator.pop`; DB untouched | N/A |
| Extra step | test registers step at order 15 with a `write` | appears between period and currency; its write runs inside the same transaction, before settings save | rollback covers it |
| Theme preview | pick AMOLED on theme step | `MaterialApp.themeMode` dark with AMOLED theme before Finish | N/A |

</intent-contract>

## Code Map

- `lib/state/registries/onboarding_step_registry.dart` -- `OnboardingStep<W>{id, order, widget, write?}`, `OnboardingWrite = Future<void> Function()`, `OnboardingStepRegistry.steps` sorted. Read-only.
- `lib/ui/shell/shell_entries.dart:55` -- `AppRegistrations.onboarding` is `OnboardingStepRegistry<WidgetBuilder>`; register via `r.onboarding.register(OnboardingStep(...))`. Read-only.
- `lib/ui/shell/registrations.dart` -- add `OnboardingOrder` constants and `registerOnboarding(r)` call in `buildRegistrations()`.
- `lib/main.dart:54-77` -- `BudgetManeApp`: `home:` becomes `AppShell` when `settingsProvider.onboardingDone`, else `OnboardingScreen(steps: registrations.onboarding.steps)`; theme from draft while not done. `bootstrap` already loads settings before `runApp`.
- `lib/state/settings/settings_provider.dart` -- add `adopt(AppSettings)`; `settingsRepositoryProvider` for the command.
- `lib/data/repositories/settings_repository.dart:39` -- `save` already upserts all fields in its own `db.transaction` (nests as a savepoint inside the command's); `_guard` maps exceptions to `DataError`.
- `lib/state/database_provider.dart` -- `databaseProvider` for the outer `transaction`.
- `lib/state/onboarding/onboarding_draft_provider.dart` (new) -- `OnboardingDraftNotifier extends Notifier<AppSettings>`: `build()` = `ref.read(settingsProvider)`; `setPeriodStartDay`, `setDefaultCurrency`, `setTheme` (validated via `copyWith`, memory only).
- `lib/state/commands/onboarding_command.dart` (new) -- `onboardingCommandProvider`; `Future<void> complete(Iterable<OnboardingWrite> writes)`.
- `lib/ui/screens/onboarding/onboarding_screen.dart` (new) -- `OnboardingScreen` `ConsumerStatefulWidget`; keys `nextKey`, `backKey`, `finishKey`, `errorKey`.
- `lib/ui/screens/onboarding/onboarding_steps.dart` (new) -- `PeriodDayStep`, `CurrencyStep`, `ThemeStep`: title (`AppTypography.title`), one-line body (`body`, `inkSecondary`), control. Period and currency use a `PrefRow` (`lib/ui/widgets/rows/pref_row.dart`) inside `PrefGroup` that opens `showPeriodDaySheet` / `showCurrencySheet` (`lib/ui/screens/settings/period_day_sheet.dart:12`, `currency_sheet.dart:15`); theme lists `SettingsOptionRow`s inline (`settings_sheet_parts.dart:36`) with `themeChoiceIcon`/`themeChoiceLabel` (`theme_sheet.dart`). Reuse existing `settings*` labels.
- `lib/ui/screens/onboarding/register_onboarding.dart` (new) -- `registerOnboarding(r)`.
- `lib/ui/widgets/buttons/primary_button.dart`, `secondary_button.dart` -- footer buttons.
- Tests pumping `BudgetManeApp` that now need an onboarded state: `test/widget_test.dart`, `test/ui/theme/app_theme_test.dart`, `test/ui/screens/{all_transactions_screen,categories_screen,home_recent,home_totals,settings_screen,transaction_sheet}_test.dart`; `test/main_test.dart` already stores `onboardingDone: true`. Back-gesture pattern: `tester.binding.handlePopRoute()` + mocked `SystemChannels.platform` (Story 1.6's `test/ui/shell/app_shell_test.dart`).

## Tasks & Acceptance

**Execution:**
- [x] `lib/state/settings/settings_provider.dart` -- add `adopt`.
- [x] `lib/state/onboarding/onboarding_draft_provider.dart`, `lib/state/commands/onboarding_command.dart` -- draft + command.
- [x] `test/state/onboarding/onboarding_command_test.dart` (new) -- in-memory DB: commit stores draft + flag; step writes run in order inside the transaction; a throwing write or save rolls back everything (settings rows unchanged, state unchanged) and surfaces `DataError`; draft starts from loaded settings.
- [x] `lib/l10n/app_en.arb` -- `onboardingProgress` "Step {current} of {total}", `onboardingNext` "Next", `onboardingBack` "Back", `onboardingFinish` "Finish", `onboardingFinishFailed` "Couldn’t finish setup. Try again.", `onboardingPeriodTitle` "When does your month start?", `onboardingPeriodBody` "Totals and budgets reset on this day.", `onboardingCurrencyTitle` "What currency do you spend in?", `onboardingCurrencyBody` "New entries start in this currency. You can log others too.", `onboardingThemeTitle` "Pick a look", `onboardingThemeBody` "You can change this later in Settings."; run `flutter gen-l10n`.
- [x] `lib/ui/screens/onboarding/*`, `lib/ui/shell/registrations.dart`, `lib/main.dart` -- screen, steps, registration, gate, theme preview.
- [x] `test/support/onboarded.dart` (new) + listed app-level tests -- helper that stores and loads `onboardingDone: true` (container + DB) or overrides settings (DB-less `ProviderScope`); apply so existing tests keep their meaning.
- [x] `test/ui/screens/onboarding_screen_test.dart` (new) -- every UI matrix row and AC below.

**Acceptance Criteria:**
- Given an empty DB, when `BudgetManeApp` launches, then onboarding shows "Step 1 of 3" with period day "1", Next leads to currency "INR", then theme with System selected; no `AppShell` exists.
- Given the last step, when Finish succeeds, then Home (`AppShell`) shows and the DB holds the picked values and `onboardingDone = true`; relaunching a fresh container over that DB shows Home.
- Given a failing write, when Finish is tapped, then `onboardingFinishFailed` shows, the DB settings are unchanged, Finish stays enabled, and a retry after the fault clears succeeds.
- Given step 1, when system back fires, then `SystemNavigator.pop` is invoked and no settings row exists.
- Given an extra test step registered at order 15, when onboarding runs, then it shows second, and `onboarding_screen.dart`/`onboarding_command.dart` are unchanged.
- Given each step at text scale 2.0, when checked with `androidTapTargetGuideline` and `labeledTapTargetGuideline`, then they pass with no overflow.
- Given `flutter analyze` and `flutter test`, when run, then zero issues and all pass (incl. `architecture_test.dart`).

## Spec Change Log

## Review Triage Log

### 2026-10-18 — Review pass
- verdicts: 27 findings — high 0, medium 8, low 11, false 8, maybe-false 0
- findings:
  - `[medium]` `[patch]` (blind) A failed settings load sends an onboarded user back to onboarding and Finish overwrites their settings with defaults — Real: `bootstrap` swallows the load `DataError` and leaves `onboardingDone` false; the command saved the draft without checking the stored rows. Patched: the command loads stored settings inside the transaction and, when they are already onboarded, skips writes and save and adopts them; command and widget tests added.
  - `[low]` `[reject]` (blind) Finish has no re-entry guard — Two taps in one frame are not reachable by a person; the button disables on the next frame; the fix adds a guard.
  - `[low]` `[reject]` (blind) `_next` has no bounds check — Same single-frame double-tap; Next is replaced by Finish on the next frame.
  - `[false]` `[reject]` (blind) An empty step registry crashes the first frame — `buildRegistrations()` always registers the three core steps; an empty list is unreachable and failing loudly on it is correct.
  - `[low]` `[reject]` (blind) Errors (not Exceptions) give no feedback — Repo convention (`SettingsRepository._guard`): Dart `Error`s are bugs and pass through unwrapped; the transaction still rolls back.
  - `[low]` `[patch]` (blind) Scroll position carries over between steps — Real at 200% text scale. Patched: the step scroll view is keyed by step id.
  - `[low]` `[patch]` (blind) TalkBack is not told about a step change — Patched: the progress label is a live region.
  - `[medium]` `[patch]` (blind) The draft is a non-autoDispose `ref.read` snapshot stuck on defaults after a failed load — Same root cause as the first row; patched there. Holding it after onboarding is a few fields in memory.
  - `[low]` `[reject]` (blind) `adopt` is a public way to set state without saving — Notifier methods are the only mutation path by design; its doc names its sole caller; it is synchronous so no `mounted` gap.
  - `[low]` `[patch]` (blind) Draft validation test accepts any exception — Patched: expects `InvalidPeriodStartDayError` / `InvalidCurrencyError`.
  - `[low]` `[patch]` (blind) Ordering test never proves the save ran after the writes — Patched: asserts stored `onboardingDone` after.
  - `[false]` `[reject]` (blind) Generated l10n files missing from the diff — Excluded from the review diff by path filter on purpose; produced by `flutter gen-l10n`, analyze/test pass against them.
  - `[false]` `[reject]` (blind) No test for a pre-1.14 install with rows but no `onboardingDone` — Showing onboarding is the AC's behaviour for `onboardingDone` false; the draft prefill from loaded rows is covered by "the draft starts from the loaded settings".
  - `[medium]` `[patch]` (edge) Load failure for an onboarded user shows onboarding and Finish upserts defaults — Same root cause as row 1; patched there.
  - `[medium]` `[patch]` (edge) Draft seeded from defaults after a failed load resets stored values — Same root cause as row 1; patched there.
  - `[low]` `[reject]` (edge) Finish tapped twice before the rebuild — Same as the blind re-entry row.
  - `[low]` `[reject]` (edge) A step write throwing an `Error` shows no message — Same as the blind Errors row.
  - `[low]` `[reject]` (edge) The command passes `Error`s through unwrapped — Same convention; documented by `_guard`.
  - `[false]` `[reject]` (edge) Empty steps list → RangeError — Unreachable, as above.
  - `[false]` `[reject]` (edge) Widget rebuilt with a shorter steps list — Registrations are built once in `main()`; the list never changes at runtime.
  - `[medium]` `[patch]` (edge) Draft never re-syncs if built before `load()` — Same root cause as row 1 (`bootstrap` awaits `load()` before `runApp`, so only a failed load reaches it); patched there.
  - `[medium]` `[patch]` (verification-gap) No test covers a failed settings load with the app gate, and Finish can overwrite stored rows — Pre-verified gap; patched with the row-1 fix and its tests.
  - `[medium]` `[patch]` (verification-gap, other) The command has no load-first guard — Same root cause as row 1; patched there.
  - `[medium]` `[patch]` (intent) Relaunch is tested with a hand-loaded container, not `bootstrap` with a load failure — Same root cause as row 1; the new widget test covers the unloaded-container path.
  - `[false]` `[reject]` (intent) Core steps write through a shared draft, not per-step `write` — The AC's outcome holds: every step's value and the flag are written in one transaction; the reason is recorded in Design Notes.
  - `[false]` `[reject]` (intent) First-step exit is checked via a mocked `SystemNavigator.pop` — That call is what makes Android exit; mocking the platform channel is the repo's established pattern (Story 1.6).
  - `[false]` `[reject]` (intent) The extra step is injected into a built registry, not via a new register file — Both call `r.onboarding.register`; the screen and command files are untouched either way.

## Design Notes

- **Why a draft, not per-step writes:** `OnboardingWrite` takes no arguments and steps are registered at the composition root without a `ref`, so core steps can't capture their values in `write`. Every core value is an `AppSettings` field, so the draft holds them and the command saves it once. Epic 3's SMS step stores `readSms`/`autoAdd` the same way and uses `write` only for non-settings work (`SenderRepository.applyRegistry()`), which joins the command's zone-scoped transaction.
- **Gate in `BudgetManeApp`:** onboarding is the root route, so first-step back pops it and Android exits; Finish flips `onboardingDone` in state and `home:` swaps to `AppShell`.
- **Theme preview** costs one `select` and avoids a "pick Dark, see nothing" step.

## Verification

**Commands:**
- `flutter gen-l10n` -- expected: regenerates without errors.
- `flutter analyze` -- expected: "No issues found!"
- `flutter test` -- expected: all pass.

## Auto Run Result

**Summary:** A new install now opens on first-run onboarding instead of Home. `BudgetManeApp` gates on `onboardingDone`; `OnboardingScreen` pages through the registry's steps (period start day 1, default currency INR, theme System) with Back/Next/Finish and a "Step x of y" label. Picks live in an in-memory `onboardingDraftProvider` (the theme previews live). Finish runs `OnboardingCommand.complete`: in one `db.transaction` it runs every step's `write`, then saves the draft with `onboardingDone = true`; any failure rolls back, shows an inline error, and leaves Finish available. System back goes to the previous step, and on step 1 exits the app with nothing written. Later epics add steps with one `register` call; the screen and command never change.

**Files changed:**
- `lib/main.dart` -- onboarding/Home gate; theme follows the draft while onboarding.
- `lib/state/onboarding/onboarding_draft_provider.dart` (new) -- in-memory settings draft.
- `lib/state/commands/onboarding_command.dart` (new) -- one-transaction Finish; keeps already-onboarded stored settings.
- `lib/state/settings/settings_provider.dart` -- `adopt` (state from settings a command already saved).
- `lib/ui/screens/onboarding/onboarding_screen.dart`, `onboarding_steps.dart`, `register_onboarding.dart` (new) -- screen, three core steps, registration.
- `lib/ui/shell/registrations.dart` -- `OnboardingOrder` (restore 0, period 10, currency 20, sms 30, autoAdd 40, theme 50) and `registerOnboarding(r)`.
- `lib/l10n/app_en.arb` + regenerated `app_localizations*.dart` -- 11 `onboarding*` keys.
- Tests: new `test/state/onboarding/onboarding_command_test.dart`, `test/ui/screens/onboarding_screen_test.dart`, `test/support/onboarded.dart`; eight app-level tests now start onboarded.

**Review findings:** 27 findings (high 0, medium 8, low 11, false 8). Patched: one medium entry (8 rows across all four layers: a failed settings load at startup sent an onboarded user to onboarding, and Finish saved defaults over their stored settings; the command now keeps stored onboarded settings, with command and widget tests) and 4 low (scroll view keyed per step, live-region progress label, specific exception types in the validation test, save-after-writes assertion). Deferred: none. Rejected: 7 low (single-frame double-tap re-entry ×3, `Error`s pass through unwrapped per repo convention ×3, public `adopt`) and 8 false (unreachable empty/shrinking step list, generated l10n excluded from the diff on purpose, pre-1.14 rows behave per the AC, draft-based writes meet the AC, mocked `SystemNavigator.pop` is the established pattern, injected test step equals a registration), each with its reason in the Review Triage Log.

**Follow-up review recommended:** false -- patched counts: high 0, medium 1, low 4; no high and fewer than two medium.

**Verification:** `flutter gen-l10n` clean; `flutter analyze` "No issues found!"; `flutter test` 523 passed (498 at 1.13's close, 521 before review patches); `dart format` no changes in new files. Matrix audit: all nine I/O rows have passing command or widget tests.

**Residual risks:**
- A failed startup settings load still shows onboarding to an onboarded user; Finish now keeps their stored settings (picks discarded) instead of overwriting them. If the load keeps failing, Finish shows the error.
- Home swap on Finish is verified in widget tests only, not on a device.
