---
title: 'Story 1.8: Settings and the You tab'
type: 'feature'
created: '2026-10-18'
status: 'done'
route: 'dispatch'
baseline_commit: '25853f82008e2ef68631b8be3d34f700acbfae50'
review_loop_iteration: 0
context:
  - '{project-root}/_bmad-output/implementation-artifacts/epic-1-context.md'
  - '{project-root}/_bmad-output/planning-artifacts/ux-designs/ux-BudgetMane-2026-10-15/DESIGN.md'
---

<frozen-after-approval reason="human-owned intent — do not modify unless human renegotiates">

## Intent

**Problem:** Nothing stores user settings yet. The You tab is empty, and the theme is fixed to the system setting. Stories 1.10, 1.13 and 1.14 need a persisted `AppSettings` (default currency, period start day, onboarding flag) behind one provider.

**Approach:**
- Add the `AppSettings` value object with every spine field, `SettingsRepository` as the only mapper of the `settings` table, and `settingsProvider`, which is loaded once in `main()` before `runApp`.
- Register a Settings link as a You section. It pushes a Settings screen with three rows: period start day, default currency and theme.
- `BudgetManeApp` watches the theme setting.

**Decisions (human, 2026-10-18):**
1. Keep the full spec (about 2,500 tokens). It is one goal, and splitting it would leave stored settings with no screen.
2. The currency notice "Existing budgets and transactions keep their currency." stays visible at the top of the currency picker sheet. Tapping a different code saves it at once, with no confirmation dialog.

## Boundaries & Constraints

**Always:**
- `AppSettings` carries all twelve fields from the spine's Settings row, each with its default and a JSON codec. The AC's eight fields are a subset of these.
- The constructor validates `periodStartDay` (1–31, `InvalidPeriodStartDayError`) and `defaultCurrency` (`Iso4217.isValid`, `InvalidCurrencyError`).
- Storage keys are the field names. A missing, malformed or invalid stored value decodes to that field's default.
- UI text uses ARB keys prefixed `settings*` (the screen) or `app*` (the You link).
- The UI uses Phosphor icons and the theme tokens, with 48dp targets and `Semantics` on custom rows.

**Never:**
- Rewriting transactions or budgets when the currency changes.
- Auto-add, SMS reading, Categories, Backup or About rows (later epics).
- A schema change, `shared_preferences`, or editing the shell files beyond one line in `registrations.dart`.

## I/O & Edge-Case Matrix

| Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----------|--------------|---------------------------|----------------|
| Fresh DB | no rows | `load()` returns defaults: 1, `INR`, `system` and the other spine defaults | N/A |
| Round trip | every field non-default | `save` then `load` on the same DB is equal | N/A |
| Corrupt row | `periodStartDay` = `"x"` or `40`, `theme` = `"neon"` | that field takes its default, and the others load | no throw |
| Invalid model | `AppSettings(periodStartDay: 0)` / `defaultCurrency: 'inr'` | N/A | throws the typed `DomainError` |
| Drift failure | the write throws | `DataError` from the repository; the screen shows `settingsSaveFailed`; the state is unchanged | snackbar |
| Same currency | the user picks the current code | the sheet closes, with no confirmation and no write | N/A |
| Theme | pick AMOLED | `themeMode: dark`, `darkTheme: AppTheme.amoled`, with no restart | N/A |

</frozen-after-approval>

## Code Map

- `lib/data/db/tables/settings.dart` -- The existing `settings(key, valueJson)` table. No change.
- `lib/domain/errors/model/invalid_period_start_day_error.dart`, `invalid_currency_error.dart` -- Reuse both.
- `lib/domain/money/model/iso4217.dart` -- Has `isValid` only. Add `static Iterable<String> get codes` (sorted) for the picker.
- `lib/main.dart` -- `BudgetManeApp` is a `StatelessWidget` with `themeMode: system`. It becomes a `ConsumerWidget`. `main()` turns async:
  - opens `AppDatabase.open()`
  - builds a `ProviderContainer` with an override for `databaseProvider`
  - awaits `settingsProvider.notifier.load()`
  - runs `UncontrolledProviderScope`
- `lib/ui/shell/registrations.dart` -- Add the `YouOrder` constants (progress 0, awards 10, categories 20, senders 30, settings 40, backup 50, about 60) and the single call `registerSettings(r)`.
- `lib/ui/shell/shell_entries.dart` -- `AppRegistrations.addYouSection(order, YouSection)`. Don't edit this file.
- `lib/ui/widgets/sheets/app_sheet.dart` -- `showAppSheet` opens the pickers.
- `../GymMane/lib/screens/settings_screen.dart` L423-592 -- Reference for the layout: `_group` (a `label-caps` header with a rounded card), `_prefRow` (icon, label, value text, `caretRight`, 52 high) and `_choiceSheet`. Re-style it with BudgetMane tokens and credit it in `CREDITS.md`.
- `test/support/test_database.dart` -- `openTestDatabase()` for the repository and widget tests.
- `test/ui/shell/shell_harness.dart`, `test/widget_test.dart`, `test/ui/theme/app_theme_test.dart` -- These pump the app without a DB. `settingsProvider.build()` returns defaults without touching the DB, so they keep passing.

## Tasks & Acceptance

**Execution:**
- [x] `lib/domain/settings/model/app_settings.dart` -- Add `enum ThemeChoice {system, light, dark, amoled}` and `AppSettings`:
  - fields: `periodStartDay`, `defaultCurrency`, `autoAdd`, `readSms`, `lastScanAt` (`int?`, UTC epoch ms), `rescanAfterRestore`, `smsPermissionAsked`, `smsRationaleSeen`, `onboardingDone`, `theme`, `swipeHintSeen`, `awardsShelfOpenedAt` (`int?`)
  - `copyWith`, `==`/`hashCode`, `toJson()` → `Map<String, Object?>`, and `AppSettings.fromJson(Map)` with a per-field fallback
- [x] `lib/data/errors/data_error.dart`, `lib/data/repositories/settings_repository.dart` -- Add `DataError(cause)`. `SettingsRepository(db)`:
  - `load()` reads every row and `jsonDecode`s each value; a value that fails to decode is skipped
  - `save(AppSettings)` upserts every key in one `db.transaction`
  - drift exceptions are wrapped in `DataError`
- [x] `lib/state/database_provider.dart`, `lib/state/settings/settings_provider.dart`:
  - `databaseProvider` throws until it is overridden
  - `settingsRepositoryProvider`
  - `settingsProvider` (`NotifierProvider<SettingsNotifier, AppSettings>`, which builds defaults) with `load()`, `setPeriodStartDay`, `setDefaultCurrency` and `setTheme`. Each setter validates through the constructor, awaits `save`, and only then assigns the state.
- [x] `lib/ui/widgets/rows/pref_row.dart` -- A tappable row: icon, label, optional value, `caretRight`, at least 52 high, wrapped in `Semantics(button, label: "label, value")`. Later You links reuse it.
- [x] `lib/ui/screens/settings/settings_screen.dart`, `period_day_sheet.dart`, `currency_sheet.dart`, `theme_sheet.dart`, `register_settings.dart`:
  - The screen has a back header and a "General" group with three rows.
  - The day sheet is a 7-column grid of 1–31 with a hint that short months use their last day.
  - The currency sheet has a search field that matches code or name, a list sorted by code with the current one marked, and the always-visible notice from Decision 2.
  - The theme sheet offers four options: `circleHalf`, `sun`, `moon` and `moonStars`.
  - `registerSettings` adds the "Settings" (`gear`) You section, which pushes the screen onto the tab navigator.
- [x] `lib/l10n/app_en.arb` -- Add:
  - `appYouSettings`
  - `settingsTitle`, `settingsGroupGeneral`, `settingsPeriodStartDay`, `settingsPeriodStartDayHint`, `settingsDefaultCurrency`, `settingsCurrencySearch`, `settingsCurrencyKeepNotice` ("Existing budgets and transactions keep their currency."), `settingsTheme`, `settingsThemeSystem`, `settingsThemeLight`, `settingsThemeDark`, `settingsThemeAmoled`, `settingsSaveFailed`
  - `settingsCurrencyName`: a `select` over every `Iso4217` code with its English name, falling back to the code itself
  
  Then run `flutter gen-l10n`.
- [x] `lib/main.dart`, `lib/ui/shell/registrations.dart`, `CREDITS.md` -- Make the changes in the Code Map.
- [x] Tests:
  - `test/domain/settings/app_settings_test.dart`, `test/data/repositories/settings_repository_test.dart` and `test/state/settings/settings_provider_test.dart` cover every matrix row and the persistence after a fresh container on the same DB.
  - `test/ui/screens/settings_screen_test.dart` covers the ACs below.
  - A unit test checks that every `Iso4217.codes` entry has a name in `settingsCurrencyName` other than the code itself.

**Acceptance Criteria:**
- Given the default registrations, when the user opens You, then a Settings row shows, and tapping it pushes the Settings screen. Back returns to You.
- Given the day sheet, when the user taps 15, then the row reads 15 and a reloaded notifier on the same DB returns 15. No value outside 1–31 is offered.
- Given the currency sheet, when the user searches "euro" and picks EUR, then the notice was visible in the sheet and the default is EUR. The ledger tables are untouched.
- Given the theme sheet, when the user picks Dark, then `MaterialApp.themeMode` is dark at once. When the user picks System, it is `ThemeMode.system`.
- Given the new rows and sheets, when they are checked against `androidTapTargetGuideline` and `labeledTapTargetGuideline` and pumped at a text scale of 2.0, then both guidelines pass and nothing overflows.
- Given `flutter analyze` and `flutter test`, when they run, then they report zero issues and all tests pass.

## Implementation Notes

- **Implemented by a subagent** and verified here against the diff:
  - `flutter analyze` reports no issues.
  - `flutter test` passes 240 tests.
  - `flutter gen-l10n` leaves the committed output unchanged.
- **Choices the spec left open:**
  - `ThemeChoice` lives in `theme_choice.dart`, one public type per file, and `app_settings.dart` re-exports it.
  - `PrefGroup`, the card that holds rows, sits in `pref_row.dart`, and the You link reuses it.
  - `settings_sheet_parts.dart` holds the sheet title and option row that the sheets share.
- **Save failures:** `ui/` cannot import `DataError` (AD-1), so the screen catches any `Exception` from a save and shows `settingsSaveFailed`.
- **Startup:** if `load()` fails in `main()`, the app starts with the defaults and logs the error in debug builds only.
- **Day grid:** cells are exactly 48dp on a 360dp-wide phone; narrower screens shrink them below 48.
- **Outside the spec's file list:** `test/ui/shell/app_shell_test.dart` registered a You section with the id `settings`, which now collides with the real link. Its id is now `probe`.
- **Review patches (triage #1–4):**
  - `SettingsNotifier` loads before its first commit, so a failed startup load can't overwrite stored rows with the defaults.
  - `_guard` wraps only `Exception`s in `DataError`.
  - The startup sequence moved to `bootstrap(db)`, which `test/main_test.dart` covers: the stored theme on the first frame, and the fallback when the load fails.
  - `CREDITS.md` now lists only the three files derived from GymMane.
  - After the patches, `flutter analyze` is clean and `flutter test` passes 244 tests.
- **Matrix coverage:**
  - Fresh DB, round trip, corrupt row and drift failure: `settings_repository_test`.
  - Invalid model: `app_settings_test` and `settings_provider_test`.
  - Drift failure in the UI, same currency and theme: `settings_screen_test`.

## Spec Change Log

## Review Triage Log

| # | Layer | Finding | Verdict | Route | Evidence |
|---|---|---|---|---|---|
| 1 | blind, edge | After a failed startup `load()`, the first setter saves all 12 defaults over the stored rows | medium | patch | `main()` swallows `DataError` and keeps the defaults. `save` upserts every key from `state`, so it overwrites `onboardingDone` and the other fields. Fix: the notifier loads before its first commit. |
| 2 | verification-gap, blind | The startup sequence in `main()` (load before `runApp`, fall back on `DataError`) has no test | medium | patch | Filed evidence: nothing calls `main()`, and every widget test builds a container without loading, so deleting the `load()` call fails nothing. Fix: extract `bootstrap(db)` and test it. |
| 3 | blind | `_guard` turns Dart `Error`s into `DataError`, so bugs show as "Couldn't save" | low | patch | The bare `catch` wraps `TypeError` and `StateError`. Direct correction: `on Exception`. |
| 4 | blind | `CREDITS.md` credits all of `screens/settings/` to GymMane, but the currency, day, theme and register files carry no header and aren't ported | low | patch | Direct correction: list the three derived files. |
| 5 | blind, edge | Overlapping setters lose an update, because each builds `next` from the state before its await | low | reject | It needs a second commit while a millisecond save is in flight, and only modal sheets call setters today. The fix adds a lock. |
| 6 | blind | The screen's `on Exception` also catches a `DomainError` and shows it as a save failure | false | reject | Every value comes from a picker limited to valid values (1–31, `Iso4217.codes`, `ThemeChoice.values`), so a `DomainError` can't reach `commit`. |
| 7 | blind | The picker offers fund codes (USN, UYI and others) | false | reject | The AC says to list valid ISO-4217 codes, and the table keeps these on purpose (`iso4217.dart` doc). |
| 8 | blind, edge | Search ignores accents ("bolivar") | low | reject | It affects two codes, and diacritic folding adds complexity. Searching by code still works. |
| 9 | blind | The list doesn't scroll to the current code | low | reject | Search finds it, and an initial-offset calculation adds layout logic. |
| 10 | blind | Day cells fall below 48dp under 360dp width | low | reject | Phones with minSdk 24 are rarely narrower than 360dp, and the fix adds a layout branch. |
| 11 | blind | The spec contradicts itself on `registrations.dart` (`YouOrder` versus "one line") | low | reject | The fix edits this build's spec. |
| 12 | blind | The spec status and `sprint-status.yaml` disagree | false | reject | The workflow's sprint sync moves the story to `review` at presentation. |
| 13 | blind | Shared test helpers live in test files and are imported with `show` | low | reject | Dart allows it, and nothing breaks. It's cosmetic. |
| 14 | blind | The test never checks ARB select keys against `Iso4217.codes` | low | reject | A stale extra key is never shown, and the fix needs ARB parsing in a test. |
| 15 | blind | The day hint ("short months use their last day") has no rule behind it | false | reject | Story 1.3's `calendar_boundaries.dart` clamps the start day to the month length (spine AD time rules). |
| 16 | edge | The `onTap` closures compare the sheet result with the snapshot taken at build | false | reject | Nothing else writes settings while a modal sheet is open, so the snapshot can't go stale. |
| 17 | edge | An empty search result shows a blank list with no message | low | reject | It does no harm, and the fix adds a branch and an ARB key. |

## Design Notes

- **Loading before `runApp`:** this avoids a theme flash on start. Tests that never call `load()` get the defaults, so the existing shell tests need no database.
- **Currency names:** one ARB `select` keeps the names localizable without ~160 getters or string literals in `ui/`.

## Verification

**Commands:**
- `flutter gen-l10n` -- expected: regenerates without errors.
- `flutter analyze` -- expected: "No issues found!"
- `flutter test` -- expected: all pass, including `test/architecture_test.dart`.
