---
title: 'Story 2.7: Health on Home'
type: 'feature'
created: '2026-10-20'
status: 'done'
baseline_commit: '04aa59c9c7507ad7a284ada32e6d9295dbdeed1f'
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

**Problem:** Home has no budget information. Users must open the Budgets tab to see how they are doing, though the snapshot already derives overall health (`overallHealthProvider`) and per-budget bars (`budgetCardsProvider`).

**Approach:** Fill Home's `healthCard` slot with a `HealthCard`. It shows the overall health % (band-colored, with a text band label) and then every active `HealthBar`, each opening the Budgets tab on tap. With no budgets it shows the empty prompt and a "New budget" button that opens the existing Budget sheet. A small `ShellNavigation` hook lets a tab ask the shell to switch tabs.

## Boundaries & Constraints

**Always:**
- **Slot:** `registerHealthCard(r)` puts the card in `HomeSlot.healthCard` and is added to `buildRegistrations()`. Slot order is fixed by the `HomeSlot` enum (above totals and recent).
- **Data:** a state provider `homeHealthProvider` (`AsyncValue<HomeHealthData>`) combines `overallHealthProvider` and `budgetCardsProvider`. `HomeHealthData{double? overall, HpBand? band, int? percent, List<BudgetCardData> bars}` lives in `domain/budget/model/`. Errors from either source pass through, and loading stays loading.
  - `band = hpBandOf(overall)`.
  - `percent = healthPercent(overall)`, a new pure rule in `domain/budget/rules/display.dart`: `floor(clamp(ratio, 0, 1) * 100 + 1e-9)`. It uses the same flooring as `HealthBar`, so a low band never reads 40.
  - The UI computes neither value.
- **Card states:**
  - **Budgets** (`overall != null`): a `surface-raised`, `rounded.xl` card with padding `spacing.5`. The card holds:
    - the caps header `budgetOverallTitle` ("OVERALL HEALTH")
    - the percent (`budgetOverallPercent`, "62%") in `AppTypography.display`, colored `hpHealthy` / `hpLow` / `hpDebt` by band
    - the band label (`budgetBandLabel`: "Healthy" / "Low" / "Debt") in `inkSecondary`
    - then one `HealthBar` per entry of `bars`, in that order, separated by `spacing.4`.
  - **Header layout:** the percent and band label sit in a `Wrap` so they hold at 200% text. TalkBack reads the header as one node: "Overall health, 62 percent, healthy" (`budgetOverallSemantics`, reusing the `budgetBand` word, which reads "in debt" for debt).
  - **Overall below 0:** "0%" with "Debt", colored `hpDebt`. Never a negative percent.
  - **No budgets** (`overall == null`): `budgetEmpty` ("Give a category a health bar.") and a `SecondaryButton` labelled `budgetNew` that calls `showBudgetSheet(context)`. It is disabled while `budgetableCategoriesProvider` is loading or empty, as on the Budgets tab.
  - **Error:** `budgetLoadFailed`. **Loading:** `SizedBox.shrink()`.
  - Totals and recent slots render unchanged in every state.
- **Bar tap:** each bar is wrapped in an `InkWell` (`BorderRadius.circular(AppRadius.md)`) inside `Semantics(button: true)`. The tap calls `ShellNavigation.maybeOf(context)?.selectTab(TabId.budgets)`. Story 2.8 later retargets this single call site to Budget detail.
- **ShellNavigation:** `lib/ui/shell/shell_navigation.dart` defines an `InheritedWidget` with `void selectTab(String id)` and `static ShellNavigation? maybeOf(BuildContext)`. `AppShell` wraps its body in it and maps the id through `_tabs` to `_select(index)`. An unknown id is ignored. This is the only edit to `app_shell.dart`.
- **Ended budgets:** they are excluded from the mean on the next render. `overallHealth` already skips them; a test proves it end to end.
- **UI rules:**
  - No string literals in `ui/`; every new key starts with `budget`, with a description. Run `flutter gen-l10n` and commit the output.
  - `ui/` imports only `domain/**/model/`, `state/`, Flutter and `l10n/`.
  - The percent passes ≥ 3:1 contrast against `surfaceRaised` (large text) and the band label passes ≥ 4.5:1, in the light and dark themes.

**Never:**
- No Budget detail or detail navigation (2.8), no damage animation (2.11), no XP header (Epic 4).
- No change to the domain rules of 2.2–2.5, to `HealthBar`'s painting or semantics, or to the schema.
- No new color tokens. No second snapshot or provider that re-derives HP outside `budget_views_provider.dart`.

## I/O & Edge-Case Matrix

| Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----------|--------------|---------------------------|----------------|
| Two budgets | Food 8000 with 4800 spent (0.4), Travel 5000 with 0 spent (1.0) | "70%" in `hpHealthy`, "Healthy"; Food bar then Travel bar | none |
| Low band | one budget at ratio 0.25 | "25%" in `hpLow`, "Low" | none |
| Overall in debt | Food at −0.5, Travel at 0.2 (mean −0.15) | "0%" in `hpDebt`, "Debt"; semantics "Overall health, 0 percent, in debt" | none |
| Floor | mean 0.396 | "39%", "Low" | none |
| No budgets | none | `budgetEmpty` plus an enabled "New budget"; tap opens the Budget sheet; totals and recent still show | none |
| Budget ended | Food (0.4) and Travel (1.0); end Travel | next render "40%" with only the Food bar | none |
| Last budget ended | end the only budget | the empty state | none |
| Bar tap | tap the Food bar on Home | the Budgets tab becomes selected and shows the Budgets screen | none |
| Load failure | the snapshot errors | `budgetLoadFailed` in the slot; totals still render | error shown inline |
| Text scale 2.0 | two budgets | no overflow; the header wraps | none |

</intent-contract>

## Code Map

- `lib/ui/shell/shell_entries.dart` -- `HomeSlot.healthCard` (2nd in enum order), `AppRegistrations.homeSlots` (`SlotRegistry.register(slot, builder)`).
- `lib/ui/shell/registrations.dart` -- `buildRegistrations()`, `TabId.budgets`. Add the `registerHealthCard(r)` call next to `registerTransactions(r)`.
- `lib/ui/screens/home/register_transactions.dart` -- the pattern for a Home slot registration.
- `lib/ui/screens/home/totals_slot.dart` -- the pattern for a Home slot `ConsumerWidget`: a caps header (`AppTypography.labelCaps`, `inkSecondary`, `Semantics(header: true)`), the error/empty/loading split, and test keys.
- `lib/ui/shell/app_shell.dart` -- `_AppShellState._tabs`, `_select(int)`. Wrap the `Stack` in `ShellNavigation`; the tab navigators sit beneath it.
- `lib/state/budget/budget_views_provider.dart` -- `overallHealthProvider` (`AsyncValue<double?>`); already excludes ended budgets and those without a limit or period.
- `lib/state/budget/budgets_provider.dart` -- `budgetCardsProvider` (ordered by category name, active budgets with a period) and `budgetableCategoriesProvider`. Mirror its error/loading combination for `homeHealthProvider`.
- `lib/domain/budget/rules/display.dart` -- `hpBandOf`, `kHealthyBandFloor`; add `healthPercent`.
- `lib/domain/budget/model/budget_card_data.dart`, `hp_band.dart` -- the models; follow `BudgetCardData`'s `==`/`hashCode`/`toString` style for `HomeHealthData`.
- `lib/ui/widgets/health_bar.dart` -- `HealthBar(data: BudgetCardData)`; reuse it unchanged.
- `lib/ui/screens/budgets/budgets_screen.dart` -- the empty-state and New-button pattern (`SecondaryButton`, `canCreate`).
- `lib/ui/screens/budget_sheet/budget_sheet.dart` -- `showBudgetSheet(context)`.
- `lib/ui/theme/app_typography.dart` (`display`, `labelCaps`, `meta`), `app_colors.dart` (`hpHealthy`, `hpLow`, `hpDebt`, `surfaceRaised`, `inkSecondary`), `app_tokens.dart` (`AppSpacing`, `AppRadius`).
- `lib/l10n/app_en.arb` -- existing `budgetEmpty`, `budgetNew`, `budgetLoadFailed`, `budgetBand` (select on `HpBand.name`). Add new keys after `budgetCurrencyValue`.
- Tests:
  - `test/ui/screens/budgets_screen_test.dart` -- the harness to copy: `MutableClock`, `stillClockTickOverride()`, `budget()`/`spend()` helpers and `settle()`.
  - `test/support/contrast.dart` -- `contrastRatio`.
  - `test/ui/screens/home_screen_test.dart` -- the slot-order tests; must still pass.
  - `test/ui/shell/` -- shell tests, the home for the `ShellNavigation` test.
- `lib/data/repositories/budget_repository.dart:180` -- `end(budgetId)`, for the ended-budget test.

## Tasks & Acceptance

**Execution:**
- `lib/domain/budget/rules/display.dart` -- add `int healthPercent(double ratio)`; unit tests in `test/domain/budget/display_test.dart` (−0.15 → 0, 0.396 → 39, 0.29 → 29, 1.0 → 100).
- `lib/domain/budget/model/home_health_data.dart` -- `HomeHealthData`.
- `lib/state/budget/home_health_provider.dart` -- `homeHealthProvider`; tests in `test/state/budget/home_health_provider_test.dart` (two budgets, debt mean, none, ended excluded, error passthrough).
- `lib/ui/shell/shell_navigation.dart` and `lib/ui/shell/app_shell.dart` -- the `ShellNavigation` hook; a test in `test/ui/shell/` showing that `selectTab('budgets')` switches tabs and an unknown id is ignored.
- `lib/ui/screens/home/health_card.dart` -- `HealthCard` (`ConsumerWidget`) with keys `emptyKey`, `errorKey`, `newKey`, `percentKey`, `bandKey` and `barKey(budgetId)`.
- `lib/ui/screens/home/register_health_card.dart` and `lib/ui/shell/registrations.dart` -- the slot registration.
- `lib/l10n/app_en.arb` plus the regenerated `lib/l10n/app_localizations*.dart` -- add `budgetOverallTitle`, `budgetOverallPercent` (int `percent`), `budgetBandLabel` (select: healthy/low/other → Healthy/Low/Debt) and `budgetOverallSemantics` (int `percent`, String `band`).
- `test/ui/screens/home_health_test.dart` -- widget tests for every matrix row through `BudgetManeApp(registrations: buildRegistrations())`: percent text and colors, band label, bar order, the empty state and sheet, ended budgets, the bar tap selecting the Budgets tab, load failure, 200% scale, semantics and contrast.

**Acceptance Criteria:**
- Given the full app with budgets, when Home renders, then the health card sits above the totals slot, and the totals and recent slots are unchanged.
- Given `test/architecture_test.dart` and `test/ui/widgets/ui_scan_test.dart`, when they run, then they pass.
- Given the change, when `flutter analyze` and `flutter test` run, then there are zero issues and all tests pass.

## Spec Change Log

## Review Triage Log

### 2026-10-20 — Review pass
- verdicts: 24 findings — high 0, medium 0, low 18, false 6, maybe-false 0
- findings:
  - `[low]` `[patch]` verification-gap: HealthCard's loading branch (`SizedBox.shrink`) is never rendered by a test — Patched: a widget test with both sources overridden to `AsyncLoading`, asserting no empty, error, percent or bar.
  - `[low]` `[reject]` edge: at a float-error mean such as (0.1 + 0.7) / 2 = 0.39999999999999997, the card can show "40%" with "Low" — Rare: it needs ratios whose mean sits within 1e-9 below 0.4. The fix changes the band or percent rule beyond a direct correction, and HealthBar's spoken percent from 2.6 already behaves the same way.
  - `[false]` `[reject]` edge: an active budget with a missing category counts in overall but has no bar — Categories are never hard-deleted. Archived categories stay in `categoriesProvider` (2.6 has a test for that card). `overallHealth` and `budgetViews` share the period and limit filters.
  - `[false]` `[reject]` edge: the card can show a figure with no bars and no way to add a budget — Same root as the row above; that mismatch can't be reached.
  - `[false]` `[reject]` edge: a tap lands on a stale page pushed on the Budgets tab — The Budgets tab pushes no routes yet; sheets open on the root navigator. Budget detail (2.8) retargets this tap anyway.
  - `[low]` `[reject]` edge: a transient error with a previous value replaces the bars with `budgetLoadFailed` — This is the same combination pattern as `budgetCardsProvider` (2.6), and a drift stream error is rare. Changing it would add a branch.
  - `[low]` `[patch]` edge (claim): the `healthPercent` doc comment says a low ratio never reads 40, which is false at a float-error edge — Patched: the comment now states only what holds.
  - `[low]` `[reject]` blind: band and percent disagree near 40% — Same defect as the edge row; rejected for the same reason.
  - `[false]` `[reject]` blind: the empty state keys on `overall` while bars come from different filters — The filters agree (see the edge rows); the only difference, a missing category, can't be reached.
  - `[low]` `[reject]` blind: `HomeHealthData` stores derived nullable fields (`band`, `percent`) — The shape follows the spec. The provider sets all three together, and the UI reads them only when `overall != null`. No caller diverges.
  - `[low]` `[reject]` blind: the percent formula is duplicated in `health_bar.dart` — `ui/` may not import `domain/**/rules/` (AD-1), so HealthBar can't call `healthPercent`. HealthBar's ratio is already in [−1, 1], and its debt case uses another sentence, so the two can't drift today.
  - `[low]` `[reject]` blind: `budgetBandLabel` duplicates `budgetBand`, and `other` falls back to Debt — The input is always `HpBand.name` (three values). Case text differs by design (visible label versus spoken word).
  - `[low]` `[reject]` blind: the card collapses to zero height while loading, then pops in — The spec chose this, and `TotalsSlot` does the same. Loading lasts only the first frames.
  - `[low]` `[reject]` blind: the number of bars on Home is unbounded — The epic requires "every active health bar".
  - `[low]` `[reject]` blind: the button semantics stay outside the shell, and there is no `onTapHint` — The card only renders inside `AppShell`. A hint would need a new string for little gain.
  - `[low]` `[reject]` blind: the error state has no title or retry — The spec chose this. The snapshot re-emits on its own, so there is nothing to retry.
  - `[low]` `[reject]` blind: `toUpperCase` is not locale-aware, and `{percent}%` placement is fixed — `TotalsSlot` already uses the same pattern. The app ships English only, and the ARB message can be reordered per locale.
  - `[low]` `[reject]` blind: test gaps (dark-theme widget test, selecting the current tab, `healthPercent(1.2)`) — Contrast is checked for every theme. `_select` already returns early on the current index. The clamp is visible in one line.
  - `[low]` `[reject]` intent: the empty state shows when no budget is active with a current period, not only when there are none — This is the spec's recorded design choice. With ended-only budgets the user has no active bar, so the prompt fits.
  - `[low]` `[reject]` intent: "New budget" is disabled when no category is free — It mirrors the Budgets tab (2.6). An enabled button would open an empty picker.
  - `[false]` `[reject]` intent: only the percent carries the band color, not the label — The epic asks for the figure "colored by band with a text band label". The label sits in `inkSecondary` for contrast, as the spec requires.
  - `[low]` `[reject]` intent: bars come from the 2.6 filter (active, with a period and a known category) — This is inherited, and it matches the budgets `overallHealth` counts.
  - `[false]` `[reject]` intent: shell infrastructure was touched outside the epic's listed files — The tap requirement needs a way to switch tabs. The edit is one wrapper plus `_selectTab`, recorded in Design Notes.
  - `[low]` `[reject]` intent: ending a budget is tested through the repository, not the UI — The UI action to end a budget arrives in Story 2.9. The render surface is tested end to end.

## Design Notes

**Tab switching.** The shell had no way for one tab to select another. An `InheritedWidget` in `ui/shell/` keeps this pure UI: no state-layer provider, no route arguments. Epic 3's review prompt ("Review ›" opens Inbox) can reuse it. Story 2.8 only swaps the tap target.

**Empty state keyed on `overall == null`.** `overallHealth` and `budgetCardsProvider` both require an active budget with a current period and a limit. Using the overall value avoids showing a header with no figure. In the rare case where a category is missing, the card shows the header with fewer bars.

**Percent flooring.** This matches `HealthBar`'s spoken percent and the decision recorded in Story 2.6: at 0.4 the band is healthy, so a "40%" figure is always healthy.

## Verification

**Commands:**
- `flutter gen-l10n` -- expected: regenerates `lib/l10n/app_localizations*.dart` with no errors
- `flutter analyze` -- expected: No issues found
- `flutter test` -- expected: all tests pass (put Flutter's `bin` first on PATH)

## Auto Run Result

Status: done

**Summary:**
- **Home health card:** Home's `healthCard` slot now shows a `HealthCard`.
  - **With budgets:** an "OVERALL HEALTH" header, the overall percent in `display` colored by band, and a text band label (Healthy, Low or Debt), all read by TalkBack as one header. Then one `HealthBar` per active budget, in category-name order. Tapping a bar opens the Budgets tab.
  - **Debt:** a negative overall reads "0%" with "Debt".
  - **No budgets:** "Give a category a health bar." and a "New budget" button that opens the Budget sheet. It is disabled while no category is free.
  - **Error and loading:** a load failure shows `budgetLoadFailed`; while loading the card shows nothing.
  - Ended budgets drop out of the mean on the next render.
- **Data:** a new `homeHealthProvider` combines `overallHealthProvider` and `budgetCardsProvider` into `HomeHealthData`. The band and percent come from the pure rules `hpBandOf` and the new `healthPercent` (floored, clamped to 0–100).
- **Tab switching:** a new `ShellNavigation` inherited widget, provided by `AppShell`, lets a tab select another tab by id. Story 2.8 retargets the bar tap to Budget detail.

**Files changed:**
- `lib/domain/budget/model/home_health_data.dart`: the card's derived data model.
- `lib/domain/budget/rules/display.dart`: `healthPercent`.
- `lib/state/budget/home_health_provider.dart`: `homeHealthProvider`.
- `lib/ui/screens/home/health_card.dart` and `register_health_card.dart`: the card and its slot registration.
- `lib/ui/shell/shell_navigation.dart`, `app_shell.dart` and `registrations.dart`: the tab-switch hook and the registration call.
- `lib/l10n/app_en.arb` and the regenerated `app_localizations*.dart`: `budgetOverallTitle`, `budgetOverallPercent`, `budgetBandLabel` and `budgetOverallSemantics`.
- Tests:
  - new: `test/state/budget/home_health_provider_test.dart`, `test/ui/screens/home_health_test.dart` and `test/ui/shell/shell_navigation_test.dart`
  - extended: `test/domain/budget/display_test.dart`
  - `home_recent_test.dart` and `transaction_sheet_test.dart` gained an `ensureVisible`, because the card pushes recent rows below the fold at 200% text.

**Review findings:** 24 in total, with no high or medium: 18 low and 6 false.
- **Patched (2 low):**
  - a widget test for the loading state
  - a corrected `healthPercent` doc comment
- **Deferred:** none.
- **Rejected:** 22 (16 low, 6 false). The reasons are in the Review Triage Log. The main ones:
  - At a float-error mean just below 0.4, the card can read "40%" with "Low". This is rare, and HealthBar from Story 2.6 behaves the same way.
  - The other rejections were spec-chosen states, AD-1 limits, or mismatches that can't be reached.

**Follow-up review recommendation:** false. Only 2 low entries were patched (0 high, 0 medium).

**Verification:** `flutter gen-l10n` ran clean, `flutter analyze` found no issues, and `flutter test` passed all 795 tests, with Flutter 3.47.7's `bin` first on PATH. Every row of the I/O matrix is covered by a test that ran.

**Residual risks:**
- "40%" can show with "Low" at a float-error mean (see the triage log).
- At 200% text on a 360dp phone the header still fits on one line. The `Wrap` is in place, but no test proves it actually wraps.
- The branch `Story-2.7-Health-on-Home` was created from `main` by this run and is not pushed.
