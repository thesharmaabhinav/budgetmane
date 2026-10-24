---
title: 'Story 5.3: Overall health on Insights'
type: 'feature'
created: '2026-10-24'
status: 'done'
baseline_revision: '5cce0bc0ff15fe1a915bfa171b3b2312d647bec3'
review_loop_iteration: 0
followup_review_recommended: false
context:
  - '{project-root}/_bmad-output/implementation-artifacts/epic-5-context.md'
warnings: []
deferred: []
---

<intent-contract>

## Intent

**Problem:** Insights shows spending (Stories 5.1–5.2) but not budget health, so the user cannot see both side by side (FR32 overall health on Insights, FR33, UX-DR27).

**Approach:** Show an overall-health block near the top of Insights, rendered by the same widget as Home's health card header, and driven by the same `homeHealthProvider` value. That value is `overallHealth` via `gameSnapshotProvider`, with `hpBandOf` and `healthPercent`. Because Home and Insights share one source and one renderer, they always agree.

## Boundaries & Constraints

**Always:**
- **Shared header widget.** Extract the overall-health header that `HealthCard._budgets` builds in `lib/ui/screens/home/health_card.dart` into a new public widget, `OverallHealthHeader`, in `lib/ui/widgets/overall_health_header.dart`.
  - **What it keeps:** the label in `labelCaps` (`budgetOverallTitle`, uppercased), then the percent in `AppTypography.display` coloured by band (`hpHealthy`, `hpLow` or `hpDebt`), with the text band label (`budgetBandLabel`) in `headline` `inkSecondary` beside it in a `Wrap`.
  - **TalkBack:** one header node labelled `budgetOverallSemantics(percent, budgetBand(band))`.
  - **Parameters:** `percent`, `band`, and optional `percentKey` and `bandKey`.
  - **Home:** `HealthCard` uses it and passes `HealthCard.percentKey` and `HealthCard.bandKey`, so Home looks and reads exactly as before.
- **Insights data source.** Insights reads `homeHealthProvider` and uses only its `overall`, `band` and `percent`. It computes no ratio, percent or band itself (AD-2, AD-5).
  - A negative `overall` shows "0%" with the "Debt" band label, exactly like Home, because the values are the same.
- **Placement.** The block sits in a `surface-raised` card (`AppRadius.xl`, padding `s5`) directly under the Insights title and above the Week / Month / Year switch. It does not depend on the selected range. It shows whether the range has totals, is empty, or failed to load.
- **When it is hidden.** With no active budgets (`overall == null`) the block is hidden entirely: no card, no label, no space. It is also hidden while loading and when `homeHealthProvider` has an error; Home already shows that error.
- **Live updates.** When a budget or a counted row changes, the snapshot re-derives and the figure updates on the next render. No extra caching.
- **Accessibility.** At 200% text scale on a 360dp phone, nothing overflows and the tap-target guidelines pass. The colour is never the only signal, because the band text is always shown.

**Never:**
- No new l10n keys: reuse the `budgetOverall*` and `budgetBand*` keys.
- No health bars on Insights, and no tap action on the block.
- No change to Story 5.1/5.2 totals, charts or drill-down.
- No new provider that recomputes health.
- No change to Home's behaviour or test expectations.

## I/O & Edge-Case Matrix

| Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----------|--------------|---------------------------|----------------|
| Healthy | one active budget, `overall` 0.62 | Insights card: "62%" in `hpHealthy`, band label "Healthy"; TalkBack "Overall health, 62 percent, healthy" | — |
| Low | `overall` 0.25 | "25%" in `hpLow`, "Low" | — |
| Debt | `overall` < 0 (overspent) | "0%" in `hpDebt`, "Debt"; same text as Home's card | — |
| No active budgets | no budgets, or all ended | no health card on Insights | — |
| Update | a new counted debit in a budgeted category | the percent on Insights changes to match Home's new value | — |
| Empty range | active budget, nothing counted in the range | health card shown above the switch, plus the 5.1 empty state | — |
| Error | `homeHealthProvider` errors | no health card; the rest of Insights renders | — |

</intent-contract>

## Code Map

- `lib/ui/screens/home/health_card.dart:94-140` -- `_budgets` builds the header (`Semantics` header node → `labelCaps` title, `Wrap` with the `display` percent and the `headline` band label). Extract it into the shared widget; `percentKey` and `bandKey` are static keys on `HealthCard` that Home tests use.
- `lib/state/budget/home_health_provider.dart` -- `homeHealthProvider`: `AsyncValue<HomeHealthData>` with `overall`, `band` and `percent` (null when there are no active budgets). It is built from `overallHealthProvider` (`lib/state/budget/budget_views_provider.dart:39`, via `gameSnapshotProvider`) and `budgetCardsProvider`.
- `lib/domain/budget/model/home_health_data.dart`, `lib/domain/budget/model/hp_band.dart` -- the models that `ui/` may import. `lib/domain/budget/rules/display.dart` -- `hpBandOf` and `healthPercent` (clamp to 0–100); rules are not imported by `ui/`.
- `lib/ui/screens/insights/insights_screen.dart` -- the 5.1/5.2 screen: a `ListView` with the title, then the switch. Insert the card between them.
- Tests:
  - `test/ui/screens/home_health_test.dart` -- the harness for budgets: budget `create`, `spend(tester, slug, rupees)`, `settle`, still clock tick.
  - `test/ui/screens/insights_screen_test.dart` -- the Insights harness (`boot`, `put`, `openInsights`).

## Tasks & Acceptance

**Execution:**
- `lib/ui/widgets/overall_health_header.dart` -- `OverallHealthHeader` as specified.
- `lib/ui/screens/home/health_card.dart` -- use `OverallHealthHeader`. Home's rendering and semantics stay the same.
- `lib/ui/screens/insights/insights_screen.dart` -- add the health card (public key `InsightsScreen.healthKey`) under the title. Watch `homeHealthProvider`; render only on data with a non-null `overall`.
- `test/ui/widgets/overall_health_header_test.dart` -- each band's colour and text, a negative value showing 0% Debt (built from a `HomeHealthData`-style percent and band), and the semantics label.
- `test/ui/screens/insights_screen_test.dart` -- each matrix row through the real shell:
  - the percent, band text and colour match Home's `HealthCard` for the same state;
  - the card is hidden with no budgets;
  - it updates after a spend;
  - it shows alongside the empty state;
  - it is hidden on error;
  - at 200% text scale.
- `test/ui/screens/home_health_test.dart` -- must pass unchanged. No edits, unless an import path moves.

**Acceptance Criteria:**
- Given at least one active budget, when the user opens Insights, then an overall-health card shows the percent in `display` coloured by band, with the band word beside it. Its value and text equal Home's health card for the same data.
- Given overall health below zero, when Insights renders, then it reads "0%" with "Debt", the same as Home.
- Given no active budgets, when Insights renders, then no overall-health card or label is present.
- Given Insights is open with an active budget, when a counted debit in that budget's category is added, then the percent changes on the next render to Home's new value.
- Given Home's health card, when it renders after the extraction, then every existing Home health test passes unchanged.

## Spec Change Log

## Review Triage Log

### 2026-10-24 — Review pass
- verdicts: 15 findings — high 0, medium 2, low 11, false 2, maybe-false 0
- (verification-gap and edge-case layers reported no findings)
- findings:
  - `[low]` `[reject]` (intent) `homeHealthProvider` also waits on `budgetCardsProvider`, so the card hides if the cards fail — both derive from the same game snapshot, so one failing without the other is not a realistic state; reading Home's exact value is the spec's parity guarantee.
  - `[medium]` `[patch]` (intent) The epic's "a budget changes" update is untested; only a debit is added — added a live test that creates the first budget (card appears, matches Home) and ends it (card disappears) with Insights open.
  - `[false]` `[reject]` (intent) Home's `health_card.dart` was modified — a pure extraction; `home_health_test.dart` passes unchanged and parity with Home is the story's requirement.
  - `[false]` `[reject]` (intent) "Side by side" placement — the card is on the same screen as the spending figures; placing it above the switch avoids implying it is range-scoped (Design Notes).
  - `[low]` `[reject]` (intent) No direct equality check against `overallHealthProvider` — the tests compare with Home, which reads that provider; same value by construction.
  - `[low]` `[patch]` (blind) No test that the card ignores the selected range — added Week/Year switching with unchanged percent and band.
  - `[low]` `[patch]` (blind) No test of the card next to a failed totals load — added an `insightsTotalsProvider` error test asserting both the health card and `errorKey`.
  - `[low]` `[reject]` (blind) Loading state untested — same non-`AsyncData` branch as the tested error case.
  - `[medium]` `[patch]` (blind) Budget changes while Insights is open untested — same root as the intent row; same fix.
  - `[low]` `[reject]` (blind) Ended-budget test has no counted row and no Home comparison — the hidden state does not depend on rows; Home's empty state is covered by Home tests.
  - `[low]` `[patch]` (blind) `@budgetOverallSemantics` description still says "on Home" — description updated; l10n regenerated.
  - `[low]` `[reject]` (blind) Band → colour switch duplicated with `health_bar.dart` — pre-existing duplication outside this story; a shared helper is a refactor of Epic 2 code.
  - `[low]` `[patch]` (blind) `HealthCard._budgets` keeps an unused `context` parameter — parameter removed.
  - `[low]` `[reject]` (blind) `Material` used only as a coloured box; key excludes the top gap — mirrors Home's `HealthCard` container; cosmetic.
  - `[low]` `[reject]` (blind) 200% test uses only the Healthy case; whole file moved to `MutableClock` — the header is a wrapping `Wrap` shared with Home's 200% tests; `MutableClock` behaves like `FixedClock` until moved and every earlier test still passes.

## Design Notes

- Reading `homeHealthProvider`, not a parallel provider, is deliberate: Story 2.7 requires Insights to match Home, and one source plus one widget makes divergence impossible. Its `bars` field is simply unused on Insights.
- The card goes above the range switch because health is "now", not range-scoped; placing it among range-scoped totals would suggest it changes with Week / Month / Year.

## Verification

**Commands:**
- `flutter analyze` -- expected: No issues found
- `flutter test` -- expected: all pass, except the known environment-only `test/tool/release_tag_test.dart` CLI cases (deferred in Story 5.1)

## Auto Run Result

Status: done

**Summary:** Insights shows the overall-health card under its title, above the Week / Month / Year switch. It displays the percent in `display`, coloured by band, with the band word beside it. It is drawn by the new shared `OverallHealthHeader` (also used by Home's health card) from the same `homeHealthProvider` value, so it always matches Home, including 0% "Debt". It is hidden with no active budgets, while loading, and on error. It updates live when a budget or a counted row changes, and does not change with the selected range.

**Files changed:**
- `lib/ui/widgets/overall_health_header.dart` (new): the shared header widget.
- `lib/ui/screens/home/health_card.dart`: uses the shared header, and the unused `context` parameter is dropped.
- `lib/ui/screens/insights/insights_screen.dart`: the health card (`healthKey`).
- `lib/l10n/app_en.arb` and the regenerated `app_localizations.dart`: the `@budgetOverallSemantics` description now names Home and Insights. No new keys.
- `test/ui/widgets/overall_health_header_test.dart` (new): one test per band, Debt from a negative ratio, and the semantics.
- `test/ui/screens/insights_screen_test.dart`: the overall-health group covers:
  - each band compared with Home's card;
  - no budgets, and an ended budget;
  - a live debit, and a live budget create and end;
  - range switching;
  - the empty state, and a totals load error;
  - a health load error;
  - 200% text scale.

**Review findings:** 15 findings: high 0, medium 2, low 11, false 2.
- **Patched, 5 entries:**
  - live budget-change test (medium; the intent and blind findings share one root);
  - range-independence test;
  - test of the card next to a totals load error;
  - ARB description;
  - unused parameter.
- **Deferred:** none.
- **Rejected:** 9, each with its reason in the Review Triage Log.

**Follow-up review recommended: false.** This pass patched 1 medium entry and 4 low, with no high.

**Verification:**
- `flutter gen-l10n`: clean.
- `flutter analyze`: no issues.
- `flutter test`: 1854 passed, 4 failed. All 4 are the known environment-only `test/tool/release_tag_test.dart` CLI cases, deferred in Story 5.1.
- `home_health_test.dart` is unchanged and passes.
- The matrix audit is complete.

**Residual risks:**
- The live budget-change test compares against `homeHealthProvider`, not Home's rendered card. Home's widget is not mounted while Insights shows.
- The band-to-colour mapping still exists twice: in `OverallHealthHeader` and in `HealthBar`. This predates the story.
