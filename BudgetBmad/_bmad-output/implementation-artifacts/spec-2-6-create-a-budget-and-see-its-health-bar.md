---
title: 'Story 2.6: Create a budget and see its health bar'
type: 'feature'
created: '2026-10-19'
status: 'done'
baseline_commit: '81aeffb440946f1b9a27652381599472672bf272'
review_loop_iteration: 0
followup_review_recommended: false
context:
  - '{project-root}/_bmad-output/implementation-artifacts/epic-2-context.md'
  - '{project-root}/_bmad-output/planning-artifacts/ux-designs/ux-BudgetMane-2026-10-15/DESIGN.md'
warnings: ['oversized']
deferred: []
---

<intent-contract>

## Intent

**Problem:** Budgets, their rules and the live snapshot exist (2.1–2.5), but there's no way to create a budget and no screen that shows one. Users need a Budgets tab with a health bar per budget and a sheet to give a category a budget.

**Approach:**
- Register a Budgets tab that lists one Budget card per active budget, followed by a "New budget" action that opens a Budget sheet.
- Add the `HealthBar` and `BudgetCard` widgets, fed by a state provider that joins `budgetViewsProvider` with the categories and a few derived display values.
- Create budgets through a state command that calls `BudgetRepository.create`.

## Boundaries & Constraints

**Always:**
- **Budgets tab:** registered through `registerBudgets(r)` at `TabOrder.budgets` with id `budgets`, a localized label, and Phosphor `Heart` (Regular inactive, Fill active). It is added to `buildRegistrations()`. The shell itself is not edited.
- **Tab content:**
  - One `BudgetCard` for each active budget, ordered by category name.
  - Then a "New budget" `SecondaryButton`. It is disabled, with "Every category already has a budget." beneath it, when no unarchived category lacks an active budget.
  - With no active budgets: "Give a category a health bar." above the button.
  - Ended budgets are not shown (Story 2.8).
- **Budget sheet fields** (opened with `showAppSheet`):
  - **Category picker:** unarchived categories without an active budget only.
  - **Currency:** defaults to `AppSettings.defaultCurrency` and can be changed. Reuse the Settings currency list if it fits.
  - **Limit:** a text field, required and > 0, parsed exactly with `parseMoney` in the chosen currency.
  - **Carry toggle:** off by default, with "Overspending shrinks next month's bar." beneath it.
- **Budget sheet errors:** validation errors show inline under their field and keep the sheet open. A storage failure, including `BudgetAlreadyActive`, also shows inline. A successful save closes the sheet.
- **Budget command:** `BudgetsNotifier.create({categoryId, amountText, currency, carryPenalty})` in `lib/state/budget/`.
  - It throws a `BudgetInputError` listing the refused fields (category missing, limit error) and writes nothing.
  - It is the only way the UI creates a budget.
- **Display data:** a state provider (`budgetCardsProvider`) yields, per active budget, the `BudgetView`, its `Category`, `daysLeft` and an `HpBand`.
  - `daysLeft` counts the local dates from today through the period's last local date. 1 means "Last day".
  - `HpBand` is `healthy` (ratio ≥ 0.4), `low` (0 ≤ ratio < 0.4) or `debt` (< 0).
  - `daysLeft` and the band are computed by pure rules in `lib/domain/budget/rules/`. `HpBand` is an enum in `domain/budget/model/`. The UI never computes them.
- **HealthBar:**
  - A row with the category icon and name, then a 14px `rounded.full` pill on the `muted-fill` track, then the label in `moneyRow`.
  - **Normal:** the fill is `max(hpRatio, 0)` of the usable width, colored by band. The label is "₹3,200 / ₹8,000" (HP / max HP, via `formatMoney`).
  - **Debt (HP < 0):** the track is tinted `hp-debt` at low opacity, and a red segment grows from the left, `min(|hpRatio|, 1)` of the width. The label is "−₹1,200 debt".
  - **Carry (`carried > 0`):** the right `min(carried / limit, 1)` of the track is a hatched ghost segment. The usable width for the fill is the rest.
  - **Max HP 0 with no spend:** the whole track is the ghost, and "Carried debt covers this whole month." shows beneath. If HP < 0, the debt rendering wins.
- **HealthBar motion:** increases animate over `AppMotion.hpFill` with `AppMotion.hpFillCurve`. Decreases update immediately; the damage animation is Story 2.11. With `MediaQuery.disableAnimationsOf`, every change jumps.
- **HealthBar semantics:** wrapped in `Semantics`. The label is "Food budget, ₹3,200 of ₹8,000 left, 40 percent, low", or "Food budget, ₹1,200 in debt".
- **BudgetCard:** `surface-raised`, `rounded.xl`, padding `spacing.5`. It holds:
  - the HealthBar
  - the period label: the ARB plural "{n} days left", or "Last day"
  - a Phosphor `Fire` icon with the count when `periodStreak ≥ 1`
  - a carry icon (Phosphor `ArrowBendDownRight`) when carry is on, with a semantic label.
- **UI rules:**
  - No string literals in `ui/`; every new key starts with `budget`. Run `flutter gen-l10n` and commit the output.
  - `ui/` imports only `domain/**/model/`, `state/`, Flutter and `l10n/`.
  - Layouts hold at 200% text scale, with labels wrapping below the bar.
  - Contrast is ≥ 4.5:1 for text. Focus order is natural, and the sheet traps focus, as `AppSheet` already does.

**Never:**
- No Budget detail, editing, reset or end (2.8 and 2.9), no Home health card (2.7), no damage animation (2.11), and no needs-rate chip (2.8).
- No new colors or tokens outside `app_colors.dart`, `app_tokens.dart` and `app_typography.dart`. No emoji icons.
- No schema change, and no changes to the domain rules of 2.2–2.4.

## I/O & Edge-Case Matrix

| Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----------|--------------|---------------------------|----------------|
| Tab lists budgets | Food 8000 with 4800 spent, Travel 5000 with 0 spent | two cards: "₹3,200 / ₹8,000" (low band, 40%) and "₹5,000 / ₹5,000" (healthy), then "New budget" | none |
| No budgets | none | "Give a category a health bar." and an enabled "New budget" | none |
| All categories budgeted | every unarchived category has an active budget | "New budget" disabled, with "Every category already has a budget." | none |
| Create | pick Food, INR, limit "8000", carry on, Save | the sheet closes and a Food card appears at "₹8,000 / ₹8,000" with the carry icon | none |
| Limit invalid | "" / "0" / "12.345" in INR | inline error under the limit; the sheet stays open | `BudgetInputError` |
| No category | Save without picking one | inline "Pick a category." | `BudgetInputError` |
| Storage refusal | create fails with `DataError` (for example `BudgetAlreadyActive`) | inline error; the sheet stays open | `DataError` caught |
| Picker filter | Food has an active budget; Old is archived | the picker offers neither | none |
| Debt | limit 5000, spend 6200 | red segment at 24% of the width; label "−₹1,200 debt"; semantics "Food budget, ₹1,200 in debt" | none |
| Carry ghost | limit 8000, carried 1000, max HP 7000, spend 0 | the right 12.5% is hatched; the fill covers all the remaining width | none |
| Max HP 0, no spend | carried ≥ limit, spend 0 | empty track, all ghost, plus "Carried debt covers this whole month." | none |
| Max HP 0 with spend | max HP 0, spend 300 | the debt rendering; label "−₹300 debt" | none |
| Period label | 12 local dates left / last date | "12 days left" / "Last day" | none |
| Streak | `periodStreak` 3 / 0 | a Fire icon with "3" / no flame | none |
| Live update | add a debit in the category | the bar updates without a restart (snapshot) | none |
| Increase animation | a credit raises HP | animates over 600 ms; jumps when animations are disabled | none |
| Text scale 2.0 | Budgets tab and sheet | no overflow; labels wrap | none |

</intent-contract>

## Code Map

- `lib/ui/shell/registrations.dart` -- `buildRegistrations()`, `TabOrder.budgets = 10` and `TabId`. Add `registerBudgets(r)` here and `TabId.budgets`, following `registerHome` and `registerYou`.
- `lib/ui/screens/categories/register_categories.dart`, `categories_screen.dart` and `category_sheet.dart` -- the pattern for a registered screen and an `AppSheet` form with inline errors (`showCategorySheet`, a `ConsumerStatefulWidget`, keys for tests).
- `lib/ui/widgets/sheets/app_sheet.dart` -- `showAppSheet`, which already honours disabled animations.
- `lib/ui/widgets/transaction_row.dart` -- `formatMoney(Money, locale)`. Reuse it for every amount.
- `lib/ui/widgets/buttons/primary_button.dart` and `secondary_button.dart`; `lib/ui/widgets/app_icon.dart`.
- `lib/ui/theme/`:
  - `app_colors.dart` (`context.colors.hpHealthy`, `hpLow`, `hpDebt`, `mutedFill`, `surfaceRaised`)
  - `app_tokens.dart` (`AppSpacing`, `AppRadius.xl` and `full`, `AppMotion.hpFill` and `hpFillCurve`)
  - `app_typography.dart` (`moneyRow`)
  - `category_icons.dart` (`CategoryIcons.resolve(iconKey)`) and `category_palette.dart`
- `lib/ui/screens/settings/currency_sheet.dart` -- the existing currency list, to reuse for the sheet's currency field.
- `lib/state/budget/budget_views_provider.dart` -- `budgetViewsProvider` (`AsyncValue<List<BudgetView>>`). `BudgetView{budget, period?, limit?, maxHp?, netSpend?, hp?, hpRatio?, carried?, periodStreak}`. Period fields are null for ended budgets or ones with no limit yet.
- `lib/state/budget/budget_repository_provider.dart` -- `budgetRepositoryProvider`. `BudgetRepository.create({categoryId, Money limit, carryPenalty})` throws a `DataError` (`BudgetAlreadyActive`, `CategoryArchived`, `CategoryNotFound`), plus `InvalidAmountError` from the model.
- `lib/state/categories/categories_provider.dart` -- `activeCategoriesProvider`.
- `lib/state/transactions/transactions_provider.dart` -- the `TransactionInputError` pattern and the parse error mapping (`parseMoney`, `TooManyDecimalsError`, `InvalidAmountError`) to mirror for `BudgetInputError`.
- `lib/state/game_snapshot_provider.dart` -- the snapshot's `nowUtcMs` and `clock`, for `daysLeft`.
- `lib/domain/time/rules/local_time.dart` -- `localWallClock`, for counting local dates.
- `lib/l10n/app_en.arb` -- add `budget*` keys, then run `flutter gen-l10n` (output goes to `lib/l10n/`).
- `test/ui/shell/shell_harness.dart`, `test/ui/screens/categories_screen_test.dart` and `test/support/onboarded.dart` -- the harness for widget tests.

## Tasks & Acceptance

**Execution:**
- `lib/domain/budget/model/hp_band.dart` -- `enum HpBand { healthy, low, debt }`.
- `lib/domain/budget/rules/display.dart` -- `HpBand hpBandOf(double ratio)` and `int daysLeftInPeriod(TimeRange period, int nowUtcMs, Clock clock)`, plus unit tests in `test/domain/budget/display_test.dart`.
- `lib/state/budget/budgets_provider.dart` -- `BudgetInputError`, `BudgetsNotifier.create`, and `budgetCardsProvider` (the `BudgetCardData` list), plus `budgetableCategoriesProvider` (unarchived categories without an active budget). `BudgetCardData` goes in `lib/domain/budget/model/budget_card_data.dart` so the UI can import it.
- `lib/ui/widgets/health_bar.dart` -- `HealthBar`: a CustomPainter or a Stack, with the ghost hatch, debt rendering, implicit animation of increases and semantics.
- `lib/ui/widgets/budget_card.dart` -- `BudgetCard`.
- `lib/ui/screens/budgets/budgets_screen.dart` and `register_budgets.dart` -- the tab content and its registration.
- `lib/ui/screens/budget_sheet/budget_sheet.dart` -- `showBudgetSheet` and `BudgetSheet`.
- `lib/ui/shell/registrations.dart` -- add `TabId.budgets` and the `registerBudgets(r)` call.
- `lib/l10n/app_en.arb`, plus the regenerated `lib/l10n/app_localizations*.dart` -- the new `budget*` strings with descriptions. The plural is `budgetDaysLeft`.
- Tests:
  - `test/state/budget/budgets_provider_test.dart` -- create, input errors, the picker filter and card data.
  - `test/ui/widgets/health_bar_test.dart` -- the matrix's bar rows, semantics, animation and disabled animation.
  - `test/ui/widgets/budget_card_test.dart`
  - `test/ui/screens/budgets_screen_test.dart` -- the tab, empty and disabled states, the sheet flows and 200% text scale.

**Acceptance Criteria:**
- Given the app shell, when it renders, then the nav pill shows a Budgets tab between Home and You, and opening it shows the Budgets screen.
- Given `test/ui/widgets/ui_scan_test.dart` and `test/architecture_test.dart`, when they run, then they pass: no string literals or forbidden imports in `ui/`.
- Given the change, when `flutter analyze` and `flutter test` run, then there are zero issues and all tests pass.

## Spec Change Log

## Review Triage Log

### 2026-10-19 — Review pass
- verdicts: 32 findings — high 0, medium 2, low 27, false 3, maybe-false 0
- findings:
  - `[low]` `[patch]` blind: the 0.4 band boundary against the "40 percent, low" example; the doc example is wrong and the spoken percent is rounded — Patched: the spoken percent is now floored, and the doc example corrected. The band rule (≥ 0.4 is healthy) follows DESIGN.md and the epic's thresholds.
  - `[low]` `[reject]` blind: the fill color follows the target band while the width animates up — Cosmetic, for the 600 ms of an increase only. The comment on the dead branch is harmless.
  - `[medium]` `[patch]` blind: carry information never reaches TalkBack (`excludeSemantics` hides the covers-all note) — Patched: the semantic label now includes the covers-all note, or the carried amount for a partial ghost. Tests were added.
  - `[low]` `[reject]` blind: visual constants live in the widget, and the hatch's contrast is untested — The 14px height is in the spec. The alpha and hatch values are drawing parameters, not new color tokens. The hatch is decorative, and the label and semantics carry the meaning.
  - `[low]` `[reject]` blind: budgets dropped when they have no period or no category leave the screen in a contradictory state — This needs a deleted category (impossible while a budget references it) or the clock set back before `startedAt`. Both are rare and transient.
  - `[low]` `[patch]` blind: BudgetsScreen's error and loading states — Patched the error state with a test (see the verification-gap finding). Loading only shows briefly at first frame.
  - `[low]` `[patch]` blind: the sheet locks itself after an Error that isn't an Exception — Patched: `_busy` is now reset in a `finally`.
  - `[low]` `[reject]` blind: sheet edge states (an empty picker while open, a Done key that does nothing, the message for an unknown currency) — Each is rare or unreachable. The currency comes from the ISO list.
  - `[low]` `[patch]` blind: text built in ui/ outside AppLocalizations (the currency pair, and a raw streak number) — Patched: the pair is now an ARB placeholder message, and the streak is formatted for the locale.
  - `[low]` `[reject]` blind: untested behaviours (repository error mapping, CategoryArchived, daysLeft at midnight, increases end to end) — The error mapping is unreachable after `parseMoney`. The tick is tested in Story 2.5. The widget-level animation test covers increases.
  - `[low]` `[patch]` blind: the test fixture re-implements the game maths — Patched: a provider test now runs real carry data through `budgetCardsProvider`.
  - `[low]` `[reject]` blind: daysLeft == 0 shows "Last day" — This only happens before the boundary tick arrives, and "Last day" is acceptable there.
  - `[medium]` `[patch]` edge: the covers-all note is hidden from TalkBack — Same patch as the blind finding.
  - `[low]` `[patch]` edge: an Error escapes `_save` and leaves `_busy` true — Same patch as the blind finding.
  - `[false]` `[reject]` edge: InvalidCurrencyError makes a valid limit read as "above 0" — The currency is only ever picked from the ISO-4217 list, so `parseMoney` can't get an unknown code.
  - `[low]` `[reject]` edge: the picker provider is still loading when Save is tapped — The sheet opens after categories have loaded, so this can't happen in practice.
  - `[low]` `[patch]` edge: rounding to 40 percent while the band is low — Patched: the spoken percent is floored, with a test that 0.396 reads "39 percent, low".
  - `[low]` `[patch]` verification-gap: the load-failure state is untested — Patched: errors at provider level and on screen (`errorKey`).
  - `[low]` `[patch]` verification-gap: no test of a card for a budget on an archived category — Patched.
  - `[low]` `[patch]` verification-gap: case-insensitive card order is untested — Patched: "coffee" now sorts before "Travel".
  - `[low]` `[reject]` verification-gap: changing currency should clear the limit error — Cosmetic, and the error clears on the next save.
  - `[low]` `[reject]` verification-gap (other): the spec contradicts itself at 40 percent — The fix would be editing this build's spec. The code follows the normative band rule, and the deviation is recorded here.
  - `[low]` `[reject]` verification-gap (other): the repository's InvalidAmountError and TooManyDecimalsError handlers are unreachable — They are defensive and harmless.
  - `[low]` `[reject]` intent: the epic's "40 percent, low" string is never produced — Same as the spec-contradiction finding: DESIGN.md's thresholds are normative.
  - `[low]` `[patch]` intent: carry and streak reach the UI only through a fixture — Patched together with the blind fixture finding (a real carry provider test).
  - `[low]` `[reject]` intent: only adding a transaction is exercised, not editing or deleting — The snapshot re-emits on any change to the transactions table (Story 2.5 tests). Add, edit and delete share that path.
  - `[low]` `[reject]` intent: increases animate only at widget level — The animation lives in the widget, and the data path is covered by the live-update test.
  - `[false]` `[reject]` intent: "Remove animations" is the OS setting — It is the Android accessibility setting, read through `MediaQuery.disableAnimationsOf`, as the existing widgets do. There is no in-app setting.
  - `[low]` `[reject]` intent: the category icon isn't asserted — It is rendered through `CategoryIcons.resolve`, which has its own tests.
  - `[low]` `[reject]` intent: collateral overrides of clockTickProvider in existing tests — These are needed so tests don't leave a pending midnight timer. Story 2.5's tick tests still run the real tick.
  - `[low]` `[reject]` intent: 0 days shows "Last day" — Same as the blind daysLeft finding.
  - `[false]` `[reject]` intent: the command lives in state/budget, not state/commands — It is a single-repository write. AD-3 reserves `state/commands` for writes that span tables.

## Design Notes

**Ghost width.** The bar's full track represents the period's limit. Carried debt takes the right `carried / limit` share as a hatched ghost, and HP fills the remaining share by `hpRatio`, because `hpRatio` is already relative to max HP (`limit − carried`). This shows "HP lost to carry" directly.

**Choices the UX docs leave open.**
- **Tab icon:** Phosphor `Heart`, which fits the health metaphor.
- **Carry icon:** `ArrowBendDownRight`, which reads as "carried into next period".
- **Decreases:** they snap instead of animating, because Story 2.11 owns the damage look and will replace this path.
- **No visible band word on the card:** the HP / max HP numbers and the semantic label carry the information, so color is never the only signal.

## Verification

**Commands:**
- `flutter gen-l10n` -- expected: regenerates `lib/l10n/app_localizations*.dart` with no errors
- `flutter analyze` -- expected: No issues found
- `flutter test` -- expected: all tests pass. Put Flutter's `bin` first on PATH.

## Auto Run Result

Status: done

**Summary:**
- **Budgets tab:** registered as a tab with the Phosphor Heart icon. It shows a `BudgetCard` for each active budget, ordered by category name ignoring case, then "New budget". With no budgets it shows an empty prompt. When every category has a budget, "New budget" is disabled with a note.
- **Budget sheet:** a category picker (unarchived categories without a budget), a currency field (defaults to the default currency), the limit (parsed exactly), and a carry toggle. Errors show inline.
- **`HealthBar`:**
  - bands at 0.4 and 0
  - debt rendering
  - a hatched carry ghost, with the "covers the whole month" state
  - increases animate over 600 ms and decreases snap; everything jumps when the system turns animations off
  - full TalkBack labels, including carry
- **`BudgetCard`:** the period label ("N days left" or "Last day"), the Fire streak icon, and the carry icon.
- **Data:** state `BudgetsNotifier.create`, `budgetCardsProvider` and `budgetableCategoriesProvider`, plus pure rules `hpBandOf` and `daysLeftInPeriod`.

**Files changed:**
- **Domain:**
  - `lib/domain/budget/model/hp_band.dart` and `budget_card_data.dart`
  - `lib/domain/budget/rules/display.dart`
- **State:** `lib/state/budget/budgets_provider.dart`
- **UI:**
  - `lib/ui/widgets/health_bar.dart` and `budget_card.dart`
  - `lib/ui/screens/budgets/` and `lib/ui/screens/budget_sheet/`
  - `lib/ui/shell/registrations.dart`
- **Strings:** `lib/l10n/app_en.arb` and the regenerated `app_localizations*.dart`.
- **Tests:**
  - new tests for display, the providers, the health bar, the card and the screen
  - `test/support/still_clock_tick.dart` and `budget_card_fixtures.dart`
  - existing screen tests now override the clock tick, and the shell test expects three tabs

**Decision recorded:** at exactly 40%, the band is **healthy**. This follows the band rule (≥ 0.4) in DESIGN.md and the epic. The epic's TalkBack example "40 percent, low" and this spec's matrix row contradict it. TalkBack now floors the spoken percent, so "40 percent" is always healthy.

**Review findings:**
- 32 findings in total: 2 medium (one entry: carry hidden from TalkBack), 27 low and 3 false.
- 15 findings (1 medium, 14 low) were patched in 8 changes: carry semantics, the floored percent and doc fix, the sheet's `finally`, localized text formatting, a load-error test, an archived-category card test, a case-insensitive order test, and a real carry provider test.
- 17 were rejected (14 low and 3 false). The reasons are in the Review Triage Log.

**Follow-up review recommendation:** false. One medium entry and 7 low entries were patched, with no high.

**Verification:** `flutter analyze` found no issues. `flutter test` passed all 771 tests, with Flutter's `bin` first on PATH.

**Residual risks:**
- The 0.4 band boundary needs a product confirmation (see the decision above).
- The bar's colour follows the target band during the 600 ms increase animation.
- An untracked `.claude/settings.json` (tool permissions approved during the implementation run) was left alone and is not committed.
