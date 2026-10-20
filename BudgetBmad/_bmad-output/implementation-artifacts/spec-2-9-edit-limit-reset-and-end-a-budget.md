---
title: 'Story 2.9: Edit limit, reset, and end a budget'
type: 'feature'
created: '2026-10-20'
status: 'done'
baseline_commit: 'e995db7a66448d9f4daa30c1a16545bb2942205b'
review_loop_iteration: 0
followup_review_recommended: false
context:
  - '{project-root}/_bmad-output/implementation-artifacts/epic-2-context.md'
  - '{project-root}/_bmad-output/planning-artifacts/ux-designs/ux-BudgetMane-2026-10-15/EXPERIENCE.md'
warnings: ['oversized']
deferred: []
---

<intent-contract>

## Intent

**Problem:** Budget detail is read-only. Users can't change a limit, start a fresh bar, or end a budget. Ended budgets vanish from view, and a category with an active budget can still be archived, which strands the bar.

**Approach:**
- **Actions on Budget detail:** "Edit limit" in the header opens the Budget sheet in edit mode. Reset and End budget are bottom buttons. Each confirms with the epic's copy, then runs through `BudgetsNotifier` and the existing `BudgetRepository` methods.
- **Ended budgets:** an "Ended budgets" list on the Budgets tab opens a read-only detail with past periods.
- **Archive guard:** `CategoryRepository.archive` refuses a category with an active budget, and the Category sheet shows "End its budget first."

## Boundaries & Constraints

**Always:**
- **Header action:** `BackHeader` gains an optional `trailing` widget. Active detail passes a `TextButton` labelled `budgetEditLimit` "Edit limit" (key `editLimitKey`).
- **Edit-limit sheet:** `showBudgetSheet(context, editing: BudgetCardData)` opens `BudgetSheet(editing:)`.
  - **Title:** `budgetEditLimit`.
  - **Category:** shown read-only as text (no picker).
  - **Currency:** the budget's currency, read-only: no `onTap`, no caret, and the semantics read it as not a button.
  - **Limit field:** prefilled with `moneyInputText(view.limit!)`.
  - **No carry toggle:** carry stays on detail.
  - **Save:** the save button reads `budgetLimitSave` "Save limit".
    1. Parse with `BudgetsNotifier.parseLimit(amountText, currency)`. It throws `BudgetInputError(limit:)`, and an inline error shows as in create mode.
    2. If the parsed limit equals the current limit, close with no write and no dialog.
    3. Otherwise show an `AlertDialog` with `budgetLimitConfirm` "Applies from now on. Past months keep their old limit.", Cancel and `budgetLimitApply` "Change limit". Cancel keeps the sheet open, with nothing written.
    4. Confirm calls `BudgetsNotifier.updateLimit(budgetId, Money)`, which calls `BudgetRepository.updateLimit`, then closes the sheet with `true`.
    5. Any other failure shows `budgetLimitSaveFailed` inline, and the sheet stays open.
- **Reset:** a `SecondaryButton` `budgetReset` "Reset" opens a dialog with `budgetResetConfirm` "Starts a fresh bar now. Earns no XP and breaks this budget's streak." and the confirm label `budgetReset`. Confirm calls `BudgetsNotifier.reset(id)`. There is no date picker anywhere.
- **End:** a `SecondaryButton` `budgetEnd` "End budget" opens a dialog with `budgetEndConfirm` "Removes the bar. History and XP stay." and the confirm label `budgetEnd`. Confirm calls `BudgetsNotifier.end(id)`, then pops the detail route.
- **Action failures:** Reset and End are disabled while either is in flight. A failure shows `budgetActionFailed` "Couldn't save that. Try again." in a live region under the buttons.
- **Past periods of ended budgets:** `pastPeriods` (in `lib/domain/game/rules/period_status.dart`) also handles an ended budget. Its walk starts at `budgetPeriodAt(endedAt − 1)` inclusive, and is empty when that is null. The active-budget behaviour is unchanged.
- **Ended-budget state:** `endedBudgetsProvider` (`Provider<AsyncValue<List<EndedBudgetItem>>>`) lists every ended budget with a known category, newest `endedAt` first, then id.
  - **`EndedBudgetItem`** holds the `Budget`, the `Category` and the life `LocalDates` (first local date of `startedAt`, last local date of `endedAt − 1`, with last never before first).
  - **`endedBudgetDetailProvider`** (`Provider.autoDispose.family<AsyncValue<EndedBudgetDetail?>, String>`) yields `EndedBudgetDetail{item, past: List<PastPeriodItem>}`. It is null when the budget is missing, active, or its category is unknown.
  - **Derivation:** both come from `deriveEndedBudgets` and `deriveEndedBudgetDetail` in `budget_views_provider.dart`, which share `_SnapshotIndex`.
  - **Loading and errors:** they pass through. A throwing rule becomes `AsyncError`.
- **Budgets tab:** after "New budget" (and `budgetAllBudgeted`), when the list is non-empty:
  - a `budgetEndedTitle` "Ended budgets" caps header;
  - one row per item: category icon in its color, the name, `budgetPeriodRange(first, last)` in meta and a caret. It is a single button node with key `endedRowKey(id)`.
  - A tap pushes `EndedBudgetDetailScreen.route(id)`.
- **Ended detail screen:** `EndedBudgetDetailScreen` in `lib/ui/screens/budget_detail/` shows:
  - `BackHeader(title: category name)`, with no trailing action;
  - `budgetEndedOn` "Ended {date}";
  - the same past-periods section as active detail, which moves into a shared `PastPeriodsSection` widget in the same folder.
  - It has no carry switch, no not-counted list and no buttons. Null shows `budgetDetailUnavailable`, and an error shows `budgetLoadFailed`.
- **Archive guard:**
  - **Repository:** `CategoryRepository.archive`, inside its transaction, after the already-archived early return and `checkCanRemove`, reads `budgets` (read-only SQL) and throws `DataError(CategoryHasActiveBudget(id))` when an active budget references the category. Nothing is written.
  - **Error cause:** `CategoryHasActiveBudget` goes in `lib/data/errors/category_errors.dart`.
  - **State:** `CategoriesNotifier.archive` translates that `DataError` into a state-level `CategoryHasBudgetError` exception (declared in `categories_provider.dart`), because `ui/` can't import `data/`.
  - **Category sheet:** it catches `CategoryHasBudgetError` and shows `categoriesRefusedBudget` "End its budget first." inline (`refusalKey`), and the sheet stays open.
- **Notifier:** `BudgetsNotifier` gains `parseLimit`, `updateLimit`, `reset` and `end`. Each delegates to the repository, and an `InvalidAmountError` or `TooManyDecimalsError` from `updateLimit` maps to `BudgetInputError(limit:)`.
- **UI rules:**
  - New keys have descriptions, then run `flutter gen-l10n`.
  - No string literals in `ui/`.
  - `ui/` imports only `domain/**/model/`, `state/`, Flutter and `l10n/`.
  - No `hp-*` colors on buttons.
  - Layouts hold at 200% text.
  - The dialogs use the Material `AlertDialog` like `category_sheet.dart`'s delete.

**Never:**
- No schema change. No change to `hp.dart`, `max_hp.dart`, `net_spend.dart`, `budget_period.dart` or `terms.dart`. No new repository write methods (they already exist), and no repository calling another.
- No date input for reset, no editing of currency or category, and no un-ending a budget.
- No stored derived values (AD-2), no new color tokens, and no damage animation (Story 2.11).

## I/O & Edge-Case Matrix

IST; now 2026-10-20 09:00, `periodStartDay` 1; Food INR budget started 2026-09-01, limit ₹8,000.

| Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----------|--------------|---------------------------|----------------|
| Edit limit | Edit limit → limit field shows "8000"; type 9000 → Save → confirm | a dialog with the limit copy; a new version from now; the hero shows the new max HP; Sep past row still "Limit ₹8,000" | none |
| Currency locked | the edit sheet | the currency row shows INR with no tap action; no category picker | none |
| Cancel edit | Save → Cancel | the sheet stays open; no version inserted | none |
| Unchanged limit | Save with 8000 | the sheet closes; no dialog; no version | none |
| Bad limit | "0" or "abc" | `budgetLimitInvalid` inline; no dialog | none |
| Reset | spend 5000; Reset → confirm | the hero shows ₹8,000 (full) with no carried line; a past row Oct 1 – Oct 20 appears with the Partial chip | `DataError` shows `budgetActionFailed` |
| Reset clears carry | carry on, Sep −1,200 carried | after reset, the max HP is ₹8,000 and the carried line is gone | none |
| End | End → confirm | detail pops; the card is gone from Budgets and Home; Food is offered again in New budget; "Ended budgets" lists Food "Sep 1 – Oct 20" | `DataError` shows `budgetActionFailed` and the route stays |
| Cancel End | End → Cancel | nothing changes | none |
| Ended detail | tap the ended Food row | "Ended Oct 20"; past rows Oct 1 – Oct 20 (In grace) and Sep 1 – Sep 30; no Edit limit, Reset, End, carry switch or not-counted list | none |
| No ended budgets | only active budgets | no "Ended budgets" header | none |
| Archive refused | archive Food with an active budget | "End its budget first." in the sheet; `archivedAt` stays null | repository throws `DataError(CategoryHasActiveBudget)` |
| Archive after end | Food's budget ended | archive succeeds | none |
| Text scale 2.0 | detail with actions; Budgets tab with ended rows; edit sheet | no overflow | none |

</intent-contract>

## Code Map

- `lib/data/repositories/budget_repository.dart`:
  - `updateLimit` (l.137), `reset` (l.160), `end` (l.183): already done; they throw `DataError(BudgetEnded/BudgetNotFound)`. No change.
  - `create`'s raw `customSelect` on `categories` is the read-only cross-table pattern to mirror in `CategoryRepository.archive`.
- `lib/data/repositories/category_repository.dart:118` -- `archive`: add the guard. `_guard` passes the `DataError` through.
- `lib/data/errors/category_errors.dart` -- add `CategoryHasActiveBudget`, following `CategoryInUse`'s style.
- `lib/state/categories/categories_provider.dart` -- `CategoriesNotifier.archive`: catch `DataError` whose `cause is CategoryHasActiveBudget` and rethrow `CategoryHasBudgetError`.
- `lib/state/budget/budgets_provider.dart` -- `BudgetsNotifier` (`create`'s parse/`BudgetInputError` pattern) and `budgetableCategoriesProvider`, which already frees a category once its budget ends.
- `lib/state/budget/budget_views_provider.dart` -- `deriveBudgetDetail`, `_localDates`, `_SnapshotIndex`, `_indexOf`. Add `deriveEndedBudgets` and `deriveEndedBudgetDetail` here.
- `lib/state/budget/budget_detail_provider.dart` -- `LocalDates`, `PastPeriodItem`, `budgetDetailProvider`. Add the ended types and providers here, or in a sibling `ended_budgets_provider.dart`.
- `lib/domain/game/rules/period_status.dart:79` -- `pastPeriods`: today it returns `const []` for an ended budget, and `test/domain/game/period_status_test.dart:214` asserts that. Update both.
- `lib/ui/screens/budget_detail/budget_detail_screen.dart`:
  - `_past` becomes `PastPeriodsSection`. `_SectionLabel` is shared or duplicated.
  - Add the actions. `_setCarry`'s busy/`finally` pattern is the one to copy.
- `lib/ui/screens/budget_sheet/budget_sheet.dart`:
  - `showBudgetSheet` and `BudgetSheet`: add `editing`.
  - `_limitMessage` is reused for errors.
  - The currency field is `TransactionPickerField` (`transaction_sheet_parts.dart`). Check whether `onTap` can be null; otherwise render a read-only row.
- `lib/ui/screens/transaction_sheet/transaction_sheet_parts.dart:15` -- `moneyInputText(Money)` for the prefill.
- `lib/ui/screens/categories/category_sheet.dart:97` -- `_run`'s refusal handling; add the `CategoryHasBudgetError` arm before `on Exception`. The delete `AlertDialog` (l.146) is the confirm pattern.
- `lib/ui/screens/categories/categories_screen.dart` -- `CategoryListRow` is the row pattern for ended rows (icon tint via `CategoryPalette`/`CategoryIcons`).
- `lib/ui/screens/budgets/budgets_screen.dart` -- add the ended section.
- `lib/ui/widgets/headers/back_header.dart` -- add `trailing`.
- `lib/l10n/app_en.arb` -- existing `budgetPeriodRange`, `budgetDetailUnavailable`, `budgetLoadFailed`, `budgetLimitInvalid`, `categoriesRefused*`.
- Tests:
  - `test/ui/screens/budget_detail_screen_test.dart`, `budgets_screen_test.dart` and `categories_screen_test.dart`: the harnesses (`MutableClock`, `stillClockTickOverride()`, `budget()`/`spend()`, `settle()`, `tapInSheet`).
  - `test/data/repositories/category_repository_test.dart:42`: the budget-insert helper.
  - `test/state/budget/budget_detail_provider_test.dart`.

## Tasks & Acceptance

**Execution:**
- `lib/data/errors/category_errors.dart` and `lib/data/repositories/category_repository.dart` -- the archive guard. Tests in `category_repository_test.dart`: refused while active (nothing written), allowed once ended, and an already-archived category still returns early.
- `lib/state/categories/categories_provider.dart` -- `CategoryHasBudgetError` and the translation. Test in `categories_provider_test.dart`.
- `lib/domain/game/rules/period_status.dart` -- ended-budget walk. Update `period_status_test.dart`: the ended budget lists its final partial period plus earlier ones, and a budget ended at `startedAt` is empty.
- `lib/state/budget/budget_views_provider.dart` and `lib/state/budget/ended_budgets_provider.dart` -- `EndedBudgetItem`, `EndedBudgetDetail`, `endedBudgetsProvider` and `endedBudgetDetailProvider`. Tests in `test/state/budget/ended_budgets_provider_test.dart`: order, dates, null cases and error passthrough.
- `lib/state/budget/budgets_provider.dart` -- `parseLimit`, `updateLimit`, `reset` and `end`. Tests in `budgets_provider_test.dart`.
- `lib/ui/widgets/headers/back_header.dart` -- `trailing`.
- `lib/ui/screens/budget_sheet/budget_sheet.dart` -- edit mode, with keys `editCategoryKey`, `confirmKey` (dialog confirm) and `cancelKey`.
- `lib/ui/screens/budget_detail/past_periods_section.dart`, `budget_detail_screen.dart` and `ended_budget_detail_screen.dart` -- the shared section, the actions (keys `editLimitKey`, `resetKey`, `endKey`, `actionErrorKey`) and the ended screen (keys `endedOnKey`, `unavailableKey`, `errorKey`).
- `lib/ui/screens/budgets/budgets_screen.dart` -- the ended section (keys `endedHeaderKey`, `endedRowKey(id)`).
- `lib/ui/screens/categories/category_sheet.dart` -- the refusal.
- `lib/l10n/app_en.arb` plus the regenerated `app_localizations*.dart` -- the keys named above.
- Widget tests, through `BudgetManeApp(registrations: buildRegistrations())`:
  - `test/ui/screens/budget_actions_test.dart`: every edit, reset and end matrix row, plus the failure paths (with an overridden notifier that throws).
  - `test/ui/screens/ended_budget_detail_screen_test.dart`.
  - `budgets_screen_test.dart`: the ended section.
  - `categories_screen_test.dart`: the archive refusal.
  - 200% scale for the detail with actions, the Budgets tab with ended rows, and the edit sheet.

**Acceptance Criteria:**
- Given `test/architecture_test.dart` and `test/ui/widgets/ui_scan_test.dart`, when they run, then they pass.
- Given the change, when `flutter analyze` and `flutter test` run, then there are zero issues and all tests pass.
- Given any reset path in the UI, when inspected, then no date or time picker is reachable.

## Spec Change Log

## Review Triage Log

### 2026-10-20 — Review pass
- verdicts: 19 findings — high 0, medium 0, low 13, false 6, maybe-false 0
- findings:
  - `[low]` `[patch]` blind: Edit limit stays tappable while Reset/End is in flight, so the sheet can open over a budget that is being ended, and its save fails — Patched: `onPressed` is null while `_acting`; the in-flight test also asserts Edit limit is disabled.
  - `[low]` `[reject]` blind: the Ended budgets section hides an `endedBudgetsProvider` error — It shares its sources with `budgetCardsProvider`, whose error already shows `budgetLoadFailed` on the same screen. Showing a second error needs a new branch for a rare path.
  - `[low]` `[reject]` blind: ended dates have no year — The format is `DateFormat.MMMd`, the one 2.8 accepted for past periods. A year-aware format is a product-wide decision.
  - `[low]` `[reject]` blind: `on Object` swallows Dart `Error`s in `_act` and `_saveLimit` — The spec says "any other failure" shows the message, and this matches 2.8's `_setCarry` pattern.
  - `[low]` `[reject]` blind: the `budgetLimitConfirm` copy misstates how the limit applies — The copy is the epic AC and EXPERIENCE.md verbatim. Changing it means editing planning docs.
  - `[false]` `[reject]` blind: an ended budget's final period showing "In grace" is misleading — Per AD-8 a period isn't final until grace ends, and it becomes Partial or Debt after that. The status is correct.
  - `[low]` `[reject]` blind: raw SQL in the archive guard — `BudgetRepository.create` already uses the same read-only `customSelect` pattern on `categories`, and `_unreferenced` reads `budgets` the same way. The read is covered by repository tests.
  - `[low]` `[reject]` blind: the error is mapped twice (`CategoryHasActiveBudget` → `CategoryHasBudgetError`) — The AC requires a `DataError` at the repository, and `ui/` can't import `data/` (AD-1). This is a recorded design note.
  - `[false]` `[reject]` blind: the archive refusal only shows after the tap — The AC says "when the user tries to archive it … archiving is refused with 'End its budget first.'", which is exactly this.
  - `[low]` `[reject]` blind: no success feedback for Reset, Edit and End — Not required by the epic or UX docs. The bar or card change is the feedback.
  - `[low]` `[reject]` blind: `budgetPeriodRange` is reused for an ended budget's life — It is the same "{start} – {end}" format in an English-only app. A new key adds surface for no visible change.
  - `[low]` `[reject]` blind: missing tests (recreate-then-end ordering, loading state, budget ended while the sheet is open, Edit while acting, archived category on ended detail) — The Edit-while-acting test is added with the patch. Order by `endedAt` is tested. A failed save is tested through the failing notifier. The rest are rare paths on unchanged code (`watchAll` includes archived categories).
  - `[low]` `[patch]` edge: Edit limit is reachable during an in-flight End — Same entry as the first blind row; same patch.
  - `[low]` `[reject]` edge: the ended section is silent on a provider error — Same as the blind row above.
  - `[false]` `[reject]` edge: the captured `editing.view.limit` goes stale while the sheet is open — The sheet is modal, and no other writer of limits exists while it is open. A period rollover doesn't change the latest version. The scenario can't be reached.
  - `[low]` `[reject]` intent: the Reset matrix row says "Partial", but the test asserts "In grace" — This is a spec defect: a period closed today is in grace per AD-8 (`terms.dart`, which this spec forbids changing), and the spec's own Ended-detail row says In grace for the same situation. The reset-ended part reads Partial once final, which 2.8's widget tests cover. The fix would edit this build's spec, so it is rejected and kept as a residual note.
  - `[false]` `[reject]` intent: "Earns no XP and breaks this budget's streak" is asserted only as text — Epic 2 grants no XP. A reset-ended period is never survived (`isSurvived`, tested in 2.4's terms tests), so the streak breaks by existing rules.
  - `[false]` `[reject]` intent: shared `TransactionPickerField` changed outside the epic's file list — The spec's Code Map anticipated it. Existing callers pass non-null `onTap`, and their tests pass unchanged.
  - `[false]` `[reject]` intent: sprint status is not updated — By repo convention, sprint status changes in a separate chore PR.

## Design Notes

**Edit uses the Budget sheet.** EXPERIENCE.md lists "Edit limit" as a trigger of the Budget sheet, with currency "locked after creation". Carry stays off the edit sheet, because detail already has a live carry switch, and two writers of the same flag on one screen would conflict.

**Confirm after validation.** The dialog only appears for a valid, changed limit, so the confirmation is never followed by an inline error.

**End pops the detail.** The bar is gone, so staying on a screen that shows "unavailable" would be a dead end. The ended budget is reachable from "Ended budgets".

**The guard's error crosses layers as a state exception.** AC demands `DataError` at the repository. `ui/` can't import `data/`, so the notifier maps it to `CategoryHasBudgetError`, the same way `BudgetInputError` lives in state.

## Verification

**Commands:**
- `flutter gen-l10n` -- expected: regenerates `lib/l10n/app_localizations*.dart` cleanly
- `flutter analyze` -- expected: No issues found
- `flutter test` -- expected: all tests pass

## Auto Run Result

Status: done

**Summary:**
- **Budget detail actions:**
  - **"Edit limit"** sits in the header and opens the Budget sheet in edit mode. The category is shown as text, the currency is locked and the limit is prefilled. Saving parses the limit first; an unchanged limit closes the sheet with no write. Otherwise a confirm dialog reads "Applies from now on. Past months keep their old limit.", then a new limit version is inserted.
  - **Reset and End budget** are bottom buttons, each confirmed with the epic's copy. Reset starts a full bar now with no carry, and never offers a date. End removes the bar, frees the category and pops the detail.
  - **While Reset or End runs,** all three actions are disabled. A failure shows "Couldn't save that. Try again.".
- **Ended budgets:** an "Ended budgets" section on the Budgets tab, newest first, with each budget's life dates. A row opens a read-only detail: "Ended {date}" and its past periods, including the final partial period, with no actions. `pastPeriods` now walks ended budgets from `endedAt − 1`.
- **Archive guard:** `CategoryRepository.archive` throws `DataError(CategoryHasActiveBudget)` while an active budget exists. The state layer maps it to `CategoryHasBudgetError`, and the Category sheet shows "End its budget first.".

**Files changed:**
- **Data:**
  - `lib/data/errors/category_errors.dart`: the `CategoryHasActiveBudget` cause.
  - `lib/data/repositories/category_repository.dart`: the archive guard (a read-only query on `budgets`).
- **Domain:** `lib/domain/game/rules/period_status.dart`: `pastPeriods` handles ended budgets.
- **State:**
  - `lib/state/budget/budgets_provider.dart`: `parseLimit`, `updateLimit`, `reset` and `end`.
  - `lib/state/budget/ended_budgets_provider.dart` (new): `EndedBudgetItem`, `EndedBudgetDetail` and both providers.
  - `lib/state/budget/budget_views_provider.dart`: `deriveEndedBudgets` and `deriveEndedBudgetDetail`.
  - `lib/state/categories/categories_provider.dart`: `CategoryHasBudgetError` and the mapping.
- **UI:**
  - `lib/ui/widgets/headers/back_header.dart`: optional `trailing`.
  - `lib/ui/screens/transaction_sheet/transaction_sheet_parts.dart`: `TransactionPickerField` is read-only when `onTap` is null.
  - `lib/ui/screens/budget_sheet/budget_sheet.dart`: edit mode.
  - `lib/ui/screens/budget_detail/budget_detail_screen.dart`: the actions.
  - `past_periods_section.dart` (new): the shared past-periods section and `SectionLabel`.
  - `ended_budget_detail_screen.dart` (new): the read-only detail.
  - `lib/ui/screens/budgets/budgets_screen.dart`: the ended section.
  - `lib/ui/screens/categories/category_sheet.dart`: the refusal.
- **Strings:** 13 new keys in `lib/l10n/app_en.arb`, plus the regenerated `app_localizations*.dart`.
- **Tests:**
  - new: `test/ui/screens/budget_actions_test.dart`, `ended_budget_detail_screen_test.dart` and `test/state/budget/ended_budgets_provider_test.dart`
  - extended: the category repository, categories provider, budgets provider, budgets screen, categories screen and period status tests.

**Review findings:** 19 in total: 0 high, 0 medium, 13 low and 6 false.
- **Patched (1 entry, low; one blind and one edge row):** Edit limit is now disabled while Reset or End runs, with a test.
- **Deferred:** none.
- **Rejected:** 17. Each reason is in the Review Triage Log. In short:
  - The ended-section error is already surfaced through the shared sources.
  - Dates without a year: `MMMd`, consistent with 2.8.
  - Catching `on Object`: the spec asks for it, as 2.8's carry switch does.
  - The confirm copy is the epic's verbatim.
  - In grace is correct per AD-8.
  - The raw SQL read has precedent.
  - The error mapping is required by AD-1.
  - Refusal after the tap matches the AC.
  - Success feedback is not required.
  - Reusing the range key is harmless.
  - The missing tests are rare paths.
  - The stale limit can't be reached.
  - The Reset matrix chip is a spec defect, below.
  - XP and streak follow existing rules.
  - The shared widget change was anticipated.
  - Sprint status goes in a separate PR.

**Spec defect to note:** the I/O matrix "Reset" row says the new Oct 1 – Oct 20 past row shows Partial. At the row's own "now" (the day it closed) that period is In grace per AD-8, and the spec's Ended-detail row says In grace for the same situation. The test asserts In grace. The period turns Partial once final, which 2.8's reset-ended widget tests cover.

**Follow-up review recommendation:** false. Only one low entry was patched (0 high, 0 medium).

**Verification:** `flutter gen-l10n` clean, `flutter analyze` no issues, `flutter test` all 897 passed (Flutter 3.47.7), re-run after the patch. Every matrix row has a passing test; the Reset row's chip is noted above.

**Residual risks:**
- Categories archived before this story can still hold active budgets. The "keeps the card of an active budget whose category is archived" test now seeds that state directly.
- "Ended {date}" uses the local date of `endedAt − 1`, so a budget ended at exactly local midnight shows the previous day.
- Ended-budget dates show no year, which will be ambiguous for budgets more than a year old.
- The tree had an unrelated untracked `response.md` at the repo root throughout. It was left untouched and uncommitted.
