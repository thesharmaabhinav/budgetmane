---
title: 'Story 4.2: XP and level rules'
type: 'feature'
created: '2026-10-22'
status: 'done'
baseline_revision: '8b9725e23fc23c0ae7551d5370dcd67ebd48ef07'
review_loop_iteration: 1
followup_review_recommended: false
context:
  - '{project-root}/_bmad-output/implementation-artifacts/epic-4-context.md'
  - '{project-root}/_bmad-output/specs/spec-budgetmane/game-catalog.md'
warnings: ['oversized']
deferred:
  - summary: >-
      totalXp repeats work: each isDayUnderBudget call re-filters the category ledger into a cut ledger and recomputes window, period and graceEnd, and each window's isSurvived walks the carry chain without a memo.
    evidence: |-
      The 3-year, 10-budget, 10,000-row test runs in about 1 s on desktop, but it has one limit version, no resets and no late rows.
      To settle it: profile totalXp on a device-class build when Story 4.3 wires it to the Home header. If it is slow, pass a pre-cut ledger per window and a per-window memo to isSurvived.
    location: >-
      lib/domain/game/rules/xp.dart (totalXp), lib/domain/game/rules/terms.dart (isDayUnderBudget)
    severity: medium (unverified)
---

<intent-contract>

## Intent

**Problem:** Epic 4 needs total XP and a level, derived purely from the ledger, before the XP header (4.3) and the `level-*` awards (4.4) can exist. The numbers must follow `game-catalog.md` exactly and must not be farmable.

**Approach:** Add a versioned `catalog.dart` that holds every catalog id and number, `xp.dart` with `totalXp(snapshot, nowUtcMs)` built only on Story 4.1's terms, and `level.dart` with the level curve. Two small XP-dating terms go into `terms.dart`. Tests cover the catalog, the XP sources, finality, corrections, anti-farming and a no-`Money` source scan.

## Boundaries & Constraints

**Always:**

- **Catalog (`lib/domain/game/model/catalog.dart`):** an `abstract final class GameCatalog` of `static const` values.
  - **Metadata:** `version = 1`.
  - **XP sources:** `dayLoggedXp = 10`, `dayUnderBudgetXp = 10`, `periodCloseXp = 100`, `cleanSweepXp = 50`, `cleanSweepMinEligible = 2`.
  - **Level curve:** `levelXpFactor = 50`.
  - **Award ids:** `awardIds`, all 18 in `game-catalog.md` order: `first-log`, `first-budget`, `first-sms`, `log-streak-7`, `log-streak-30`, `log-streak-100`, `log-streak-365`, `survivor`, `period-streak-3`, `period-streak-6`, `period-streak-12`, `untouched`, `comeback`, `full-house`, `level-5`, `level-10`, `level-20`, `level-30`.
  - **Award thresholds:**
    - `logStreakAwards` maps `log-streak-*` ids to 7, 30, 100 and 365.
    - `periodStreakAwards` maps `period-streak-*` ids to 3, 6 and 12.
    - `levelAwards` maps `level-*` ids to 5, 10, 20 and 30.
    - `untouchedMinHpRatio = 0.5` and `fullHouseMinEligible = 3`.
  - **Imports:** none from `rules/`.
- **XP-dating terms (`terms.dart`):** add these and update the header comment, which says XP dating comes in 4.2.
  - `isDayOver(dayUtcMs, nowUtcMs, clock)` is true iff the local midnight after the local date of `dayUtcMs` is ≤ `nowUtcMs`.
  - `loggedDayCount(ledger, nowUtcMs, clock)` is the number of distinct local dates logged by `_loggedDate`, up to and including the local date of `nowUtcMs`.
  - Period-close XP is dated to the first local day of the new window (`window.end`) and counted only once `isFinal(window)`. Write this in dartdoc.
- **Window cut (user decision 2026-10-22, closes back-date farming):** a window's XP reads only rows whose game time (`gameTime`, i.e. `capturedAt ?? createdAt`) is before `graceEnd(window)`. Survival already uses this cut.
  - **Where it applies:** inside the 4.1 terms in `terms.dart`, so Story 4.4 inherits it.
    - `isEligible(budget, span, …)` counts only debits with `gameTime(t) < graceEnd(span)`.
    - `isDayUnderBudget(budget, dayUtcMs, …)` computes both `netSpend` and `dayMaxHp` (its carry) over the rows with `gameTime(t) < graceEnd(w)`, where w is the window containing d.
  - **Effect over time:** while a window is open or in grace, every row created so far is before its `graceEnd`, so nothing changes until the window is final. After that, rows added later never change that window's eligibility, day-under-budget XP or close. Edits to rows already counted still apply.
  - **Dartdoc:** update both terms' dartdoc and the header comment.
  - **Memo validity:** the cut ledger differs per window, so a `MaxHpMemo` passed to `isDayUnderBudget` is valid only for calls on the same window. Say so in its dartdoc.
- **`totalXp(GameSnapshot snapshot, int nowUtcMs)` in `lib/domain/game/rules/xp.dart`:** the sum of four sources. It uses `snapshot.settings.periodStartDay` and `snapshot.clock`. Its dartdoc says callers normally pass `snapshot.nowUtcMs`, and that the parameter is the instant used throughout.
  - **Day logged:** `dayLoggedXp × loggedDayCount`.
  - **Windows:** enumerate windows (`window`) from the one containing the earliest `budget.startedAt` up to the one containing `nowUtcMs`. With no budgets, only day logged applies. In each window, the eligible set E is the budgets with `isEligible`. Skip the window when E is empty.
  - **Day under budget:** for each local date d in the window with `isDayOver(d)`, add `(dayUnderBudgetXp × u) ~/ |E|`, where u is the number of budgets in E with `isDayUnderBudget(d)`.
  - **Period close:** only when `isFinal(window, nowUtcMs)`. Let s be the number of budgets in E with `isSurvived(b, budgetPeriodAt(b, resets, window.start)!)`. Add `(periodCloseXp × s) ~/ |E|`.
  - **Clean sweep:** also only when `isFinal(window, nowUtcMs)`. If `|E| ≥ cleanSweepMinEligible` and `s == |E|`, add `cleanSweepXp`.
  - **Arithmetic:** everything is integer, and floors use `~/`.
- **Performance:** pass each budget only the snapshot rows in its category (same results, because every term filters by category) and one `MaxHpMemo` per budget per window. A test computes `totalXp` for 3 years, 10 budgets and 10,000 rows and expects it to finish in under 5 s.
- **Level (`lib/domain/game/rules/level.dart`):**
  - `xpForLevel(n) = levelXpFactor × n × (n − 1)` for n ≥ 1.
  - `level(totalXp)` is the largest n with `xpForLevel(n) ≤ totalXp`. Level 1 starts at 0, and there is no cap.
  - `xpIntoLevel(totalXp) = totalXp − xpForLevel(level)`.
  - `xpForNextLevel(totalXp) = xpForLevel(level + 1) − xpForLevel(level)`, which equals `100 × level`.
  - Each function throws `ArgumentError` for negative XP.
- **Rules (AD-1, AD-2, AD-8, NFR8):** pure `domain/` code with no Flutter, drift or Riverpod. Nothing is persisted. `xp.dart` and `level.dart` never mention `Money`, `amountMinor`, `netSpend`, `maxHp` or `hp(`; all money stays inside the terms.

**Never:**

- Don't change the behaviour of any existing term in `terms.dart`, except the window cut in `isEligible` and `isDayUnderBudget`. The Story 2.4 period terms stay untouched.
- Don't add providers, UI, l10n, schema, award evaluation (Story 4.4) or award conditions; 4.2 holds only the award ids and thresholds.
- Don't count a budget's count instead of its share, and don't cache XP anywhere.

## I/O & Edge-Case Matrix

The boundary is the 1st, the clock is IST, and budgets are INR with a limit of 3000, carry off, started Mar 1 00:00, unless stated.

| Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----------|--------------|---------------------------|----------------|
| Empty | no rows, no budgets | 0 | none |
| Day logged | rows created Apr 3 (×2) and Apr 5, no budgets; now Apr 10 | 20 | none |
| Back-dated | created Apr 5, occurredAt Feb 1 | logs Apr 5 only | none |
| Delete last of a date | delete the only row created Apr 5 | XP drops by 10 (plus any day-under change) | none |
| Day under, today | one eligible budget, on pace all April; now Apr 10 12:00 | Apr 1–9 earn 10 each; Apr 10 earns nothing yet | none |
| Share floor | 3 eligible, 2 under budget on d | ⌊20/3⌋ = 6 for d | none |
| No eligible | only an unused budget | no day-under or close XP | none |
| Close pending | April survived; now May 3 23:59 | no close XP; at May 4 00:00 it adds +100 | none |
| Close share | 3 eligible in April; 2 survived; final | +66, no sweep | none |
| Clean sweep | 2 eligible, both survived, final | +100 + 50 | none |
| Single sweep | 1 eligible, survived, final | +100, no sweep | none |
| Mid-window reset | 1 of 2 eligible reset Apr 12 | that budget is not under budget from Apr 12 and not survived; share uses 2 | none |
| Mid-window end | 1 of 2 eligible, over budget, ended Apr 12; now May 4 | it stays in E: day and close shares divide by 2 | none |
| Back-dated debit, final window | budget with no February debit; on Apr 10 add a 1-unit debit with occurredAt Feb 10 | February stays ineligible; XP rises only by the Apr 10 day-logged 10 (if Apr 10 was not yet logged) | none |
| Back-dated credit, final window | February eligible, over pace from Feb 5; on Apr 10 add a credit with occurredAt Feb 6 that would bring it on pace | February's day-under and close XP are unchanged | none |
| Late row inside grace | April eligible; a row created May 2 with occurredAt Apr 20 | it counts for April (May 2 < May 4) | none |
| Level | XP 0, 99, 100, 299, 300, 1000, 2800, 3599, 4500, 19000, 43500 | level 1, 1, 2, 2, 3, 5, 8, 8, 10, 20, 30; at 3200: into 400, next 800 | none |
| Negative | `level(-1)` | throws `ArgumentError` | none |

</intent-contract>

## Code Map

- `lib/domain/game/rules/terms.dart` -- Story 4.1's terms. The functions xp.dart builds on:
  - `window` (~line 261);
  - `isEligible(budget, span, resets:, ledger:, periodStartDay:, clock:)` (~282);
  - `isDayUnderBudget(budget, dayUtcMs, limits:, resets:, ledger:, periodStartDay:, clock:, memo:)` (~343);
  - `isSurvived(budget, period, limits:, resets:, ledger:, periodStartDay:, clock:, nowUtcMs:)` (~157);
  - `isFinal` (~54) and `graceEnd` (~39).

  It also has private date helpers (`_localDate`, `_loggedDate`, `_previousDate`, `_daysBetween`) that `isDayOver` and `loggedDayCount` should reuse. Its header comment (lines 1–14) promises XP dating.
- `lib/domain/game/model/game_snapshot.dart` -- the snapshot's fields:
  - `transactions`: counted rows only;
  - `budgets`: ordered by `startedAt`;
  - `limits` and `resets`, in order;
  - `settings.periodStartDay`, `nowUtcMs` and `clock`.
- `lib/domain/budget/rules/budget_period.dart` -- `budgetPeriodAt`, which gives the period at `window.start` that is judged at close.
- `lib/domain/budget/rules/max_hp.dart` -- `MaxHpMemo` (`Map<(String, int), Money>`). Its type is named in xp.dart only as `MaxHpMemo`, never as `Money`.
- `lib/domain/time/rules/local_time.dart` -- `localWallClock` and `localMidnightUtcMs`, for stepping local dates DST-safely.
- `test/domain/game/terms_test.dart` -- fixture style: `istMs`, `FixedClock(…, offsetAt: fixedZone(ist))`, `Budget`, `BudgetLimit`, `Transaction` and `GameSnapshot` builders.
- `test/architecture_test.dart` -- enforces AD-1 (models never import rules). No change is expected.
- `BudgetBmad/_bmad-output/specs/spec-budgetmane/game-catalog.md` -- read-only authority for `catalog_test.dart`.

## Tasks & Acceptance

**Execution:**

- `lib/domain/game/model/catalog.dart` -- create `GameCatalog` as specified. It is the one versioned home of every catalog number (AD-8).
- `lib/domain/game/rules/terms.dart` -- add `isDayOver` and `loggedDayCount` with dartdoc. Document period-close dating, and update the header comment. XP dating is an AD-8 term, so it lives with the other terms.
- `lib/domain/game/rules/xp.dart` -- add `totalXp` as specified, with private per-source helpers and the per-budget category ledger and memo. This is the FR26 derivation.
- `lib/domain/game/rules/level.dart` -- add `xpForLevel`, `level`, `xpIntoLevel` and `xpForNextLevel`, for FR27 and the XP bar.
- `test/domain/game/catalog_test.dart` -- assert every id (in order and unique) and every number in `game-catalog.md`. This includes the derived daily maximum, `dayLoggedXp + dayUnderBudgetXp == 20`, and the per-boundary maximum, `periodCloseXp + cleanSweepXp == 150`. This is the catalog authority test.
- `test/domain/game/level_test.dart` -- cover the level table rows of the matrix plus negative input.
- `test/domain/game/xp_test.dart` -- cover every XP matrix row, plus:
  - **Anti-farming property test:**
    - Use a seeded `Random` and at least 200 cases.
    - Build a random base state from budgets, debits and credits in their categories, and only-raising limit versions. Every `occurredAt` and `createdAt` must be ≤ the op time, and at least one row must be created on the op's local date.
    - Apply a random op at the op time t:
      - `reset`;
      - end budget;
      - create budget;
      - raise a limit (a new version with `effectiveFrom = t` and a higher amount);
      - add a debit created at t with `occurredAt` back-dated into a window that is already final at t.
    - Compare `totalXp(after) ≤ totalXp(before)` both at t and at `graceEnd(window(t))`, with the ledger unchanged between those two instants.
    - Drop the add-then-delete op: `totalXp` is pure, so that op can't fail.
  - **Corrections:** build the corrected snapshot two ways: by editing the original rows (copy with the changed field), and independently from literal corrected rows. Assert both give the same `totalXp`. Cover edits of `occurredAt`, category and amount; a carry toggle; and a `periodStartDay` change. Include one case where XP drops and one where the level drops.
  - **DST:** add `steppedZone` cases for `isDayOver` and `loggedDayCount` on a 23-hour and a 25-hour day.
  - **Dating dartdoc:** move the period-close dating paragraph from `loggedDayCount` to `totalXp` and the close helper. Fix the `terms.dart` header to match.
  - **Performance:** the 3-year, 10-budget, 10,000-row case.
  - **No-money scan:** read the source of `xp.dart` and `level.dart` and assert neither contains `Money`, `amountMinor`, `netSpend`, `maxHp(` or `hp(`.

**Acceptance Criteria:**

- Given the existing tests, when the story is done, then they pass unchanged.
- Given `flutter analyze` and `flutter test test/domain/ test/architecture_test.dart`, when run, then there are zero issues and every test passes.

## Spec Change Log

### 2026-10-22 — Intent gap resolved by the user
- **Trigger:** review finding (high, intent_gap). A back-dated 1-unit debit made a final window eligible and survived, worth about 280–310 day-under-budget XP plus 100 close XP. A back-dated credit could also raise past day-under-budget XP. The user approved the recommendation that a window's XP reads only rows whose game time is before its `graceEnd`.
- **Amended:**
  - the window-cut rule, in `isEligible` and `isDayUnderBudget`, with per-window memo validity;
  - four new matrix rows;
  - the anti-farming test: compare at t and at `graceEnd(window(t))`, add a back-dated-debit op, drop the vacuous add-then-delete op;
  - the corrections test, built two ways;
  - DST cases;
  - the dating dartdoc's placement and `totalXp`'s `nowUtcMs` doc.
- **Known-bad state avoided:** adding rows dated into closed months creates XP for them; tests that pass by construction.
- **KEEP:**
  - `GameCatalog` and `catalog_test.dart`;
  - `level.dart` and `level_test.dart`;
  - `totalXp`'s structure (window walk, `_BudgetInputs` slicing by category, limits and resets, integer `~/` shares, the `isFinal` gate on close);
  - `isDayOver` and `loggedDayCount`;
  - the existing matrix, performance and no-money tests.

  Re-derive only what the amendment touches, on top of [spec-4-2-attempt-1.patch](spec-4-2-attempt-1.patch), which is still applied in the working tree.

## Review Triage Log

### 2026-10-22 — Review pass
- verdicts: 27 findings — high 1, medium 5, low 20, false 1, maybe-false 0
- Because the intent gap is routed first, every lower entry is moot for this pass. Each row records the route it would take.
- The attempted change is saved as [spec-4-2-attempt-1.patch](spec-4-2-attempt-1.patch).
- findings:
  - `[medium]` `[patch]` (verification) The anti-farming test compares XP only at the moment of the op, so it misses effects that appear once days end or the window closes. Fix: also compare at `graceEnd(window(now))` on the same ledger, with every `occurredAt` ≤ the op time. Moot.
  - `[low]` `[reject]` (verification) The add-then-delete branch compares a snapshot with itself. `totalXp` is pure, so adding and then deleting a row is inherently a no-op. Restructuring the branch adds nothing. Moot.
  - `[medium]` `[patch]` (verification) `isDayOver` and `loggedDayCount` have no DST test. Fix: add `steppedZone` cases for a 23-hour and a 25-hour day. Moot.
  - `[low]` `[patch]` (verification) `expectRecomputed` compares a value with itself. Fix: compare the snapshot built by editing the original rows with one built independently from the corrected values. Moot.
  - `[low]` `[reject]` (verification) The performance test checks wall-clock time. It took about 1 s against a 5 s limit locally, and no CI runs it. Moot.
  - `[medium]` `[patch]` (intent) Anti-farming should be judged over time, not only at the op instant. Same root cause and fix as the first verification-gap finding. Moot.
  - `[low]` `[patch]` (intent) The recompute-equality test is a tautology. Same fix as the `expectRecomputed` finding. Moot.
  - `[low]` `[reject]` (intent) Not every number in `game-catalog.md` is asserted. The missing ones are the trivial "≥ 1" thresholds and the approximate pacing prose ("about 750 a month"), not catalog constants.
  - `[low]` `[reject]` (intent) Currency independence has no test. It follows structurally: the share design plus the no-money scan, and money stays inside the terms.
  - `[low]` `[reject]` (intent) The no-money check is a text scan of the source. That matches AD-8's reading that "money stays inside the terms".
  - `[low]` `[reject]` (intent) Period-close dating appears only in docs. `totalXp` returns a single number, so dating is not observable; the `isFinal` gate is tested.
  - `[false]` `[reject]` (intent) Story bookkeeping (commit, status) is missing. The workflow does that at finalize, not in the diff.
  - `[high]` `[intent_gap]` (edge) A back-dated debit retroactively makes a past window eligible.
    - The path: `isEligible` counts any counted debit whose `occurredAt` falls in the window, whenever the row was created. In a final window where a budget had no debit, adding a 1-unit debit back-dated into it makes the budget eligible. Its days are under budget, and `isSurvived` excludes the late row (game time ≥ `graceEnd`), so the budget survives.
    - The payoff is about 280–310 day-under-budget XP plus 100 period-close XP per window. A back-dated credit can likewise turn past days into under-budget days.
    - AD-8 forbids back-date farming, but no planning doc says which rows a final window's eligibility and day-under-budget XP read.
  - `[low]` `[reject]` (edge) `xpForLevel` overflows for n above about 4×10⁸, and `level()` loops for a huge XP. Unreachable: the maximum XP rate is about 9,000 a year.
  - `[low]` `[patch]` (edge) `expectRecomputed` is a tautology. Same as above. Moot.
  - `[low]` `[reject]` (edge) The add-then-delete branch can't fail. Same as above.
  - `[medium]` `[patch]` (blind) The anti-farming test mostly can't fail. Same root cause as the first verification-gap finding. Moot.
  - `[low]` `[reject]` (blind) The add-then-delete branch checks nothing. Same as above.
  - `[low]` `[patch]` (blind) `expectRecomputed` compares a value with itself. Same as above. Moot.
  - `[low]` `[patch]` (blind) The period-close dating dartdoc sits on `loggedDayCount`. Fix: move it to `totalXp` and `_closeXp`, and correct the header. Moot.
  - `[low]` `[patch]` (blind) `totalXp`'s `nowUtcMs` and `snapshot.nowUtcMs` have no documented relationship. Fix: dartdoc saying callers pass `snapshot.nowUtcMs` and that the parameter wins. Moot.
  - `[medium]` `[patch]` (blind) No test runs in a time zone with DST. Same as the DST verification-gap finding. Moot.
  - `[low]` `[patch]` (blind) Some matrix variants are missing: an `endedAt` mid-window, a credit-only logged day, a delete with budgets present, a failing clean sweep. Fix: add an "ended mid-window" row next to the reset row. Moot.
  - `[low]` `[reject]` (blind) No test enforces bumping `GameCatalog.version`. A fingerprint test adds machinery for a manual convention.
  - `[low]` `[reject]` (blind) `catalog_test` repeats literals and its parsing is fragile. The literals pin the catalog on purpose (spec: "assert every id and every number").
  - `[low]` `[reject]` (blind) The performance test is flaky and covers one branch. The cost model is now days × category rows, as intended. A tagged benchmark can come later.
  - `[low]` `[reject]` (blind) The no-money scan is lexical. Same as the intent-audit no-money finding.

### 2026-10-22 — Review pass (loop 1, after the window-cut amendment)
- verdicts: 23 findings — high 0, medium 3, low 13, false 6, maybe-false 1
- findings:
  - `[low]` `[patch]` (intent) The window cut changes the shared 4.1 terms but is tested only through `totalXp`. Fix: direct `isEligible` and `isDayUnderBudget` cut tests in `terms_test.dart`, including the `graceEnd` boundary. Grouped with the blind-hunter finding on direct tests.
  - `[low]` `[reject]` (intent) The anti-farming test applies a single op instead of a sequence. The amended spec defines one op per case, compared at t and at `graceEnd(window(t))`. Chaining ops adds nothing, because each op is judged against its own before-state.
  - `[false]` `[reject]` (intent) The share uses the eligible set per window, not per date. The catalog says an eligible budget "stays in the share's denominator for the whole window".
  - `[low]` `[reject]` (intent) The no-money scan is lexical. That matches AD-8's "money stays inside the terms".
  - `[low]` `[reject]` (intent) Currency independence and close dating are not directly tested. Both are structural: the shares, and a `totalXp` that returns a single number. The `isFinal` gate is tested.
  - `[low]` `[reject]` (intent) `catalog_test` reads `game-catalog.md` from the repo root. `flutter test` always runs from the package root, and the spec names that document as the authority.
  - `[low]` `[patch]` (intent) The spec's Auto Run Result still says blocked. Fix: the finalize step appends the new result.
  - `[false]` `[reject]` (intent) Question 3 (game time or `createdAt`) is unanswered. The user approved the recommendation, which uses game time, matching survival and the spine.
  - `[medium]` `[patch]` (verification) The window cut on `dayMaxHp` (carry) is untested. Fix: a carry-on case where a credit created Apr 10 and back-dated into February leaves March's XP unchanged. Grouped with the blind-hunter carry-wording finding.
  - `[medium]` `[patch]` (verification) Test budgets all use `categoryId == id`, so filtering on the wrong field would pass. Fix: one exact-value case with a budget whose category differs from its id.
  - `[low]` `[patch]` (verification) The `terms_test` title "dayMaxHp carries over the full ledger" contradicts the new contract. Fix: rename the title and comment only; the assertions are unchanged.
  - `[false]` `[reject]` (edge) An edit to `occurredAt` or category can move a row into a final window and raise XP. The epic AC says corrections re-derive XP "and may move in either direction by design", and the user's decision keeps edits applying. The wording now says so.
  - `[false]` `[reject]` (edge) A `periodStartDay` outside 1–31 throws an error `totalXp` doesn't document. Unreachable: the `AppSettings` codec only accepts a valid day.
  - `[false]` `[reject]` (edge) Ending a failing budget raises the share in later windows. Eligibility is per window by definition: an ended budget is not active at the next window's start, just as if it had never been created. Within its window it stays in the denominator.
  - `[medium]` `[patch]` (blind) A credit back-dated into a final window can still raise an open window's XP through carry, which contradicts the docs. This is consistent with the approved rule (only final windows freeze), so the dartdoc is qualified and the carry test was added.
  - `[low]` `[patch]` (blind) No direct tests of the cut in `terms_test.dart`. Same fix as the first intent finding.
  - `[low]` `[patch]` (blind) A `terms_test` test is misnamed. Same as the verification-gap rename.
  - `[false]` `[reject]` (blind) Edits can move a row into a final window. Same as the edge-case finding on edits.
  - `[low]` `[patch]` (blind) `totalXp` at a past `nowUtcMs` still reads later rows. Fix: dartdoc saying `nowUtcMs` must be at or after every row's game time.
  - `[low]` `[reject]` (blind) `untouchedMinHpRatio` is a double. `hpRatio` is the double API that AD-7 defines; how to compare against it belongs to Story 4.4.
  - `[maybe-false]` `[defer]` (blind) Repeated work in `totalXp`: a cut ledger per call, and `isSurvived` with no memo. The 10,000-row test runs in about 1 s, but on-device cost with resets and carry is unmeasured. Deferred (medium, unverified).
  - `[low]` `[patch]` (blind) The threshold maps are checked only one way. Fix: a reverse check that every prefixed id has a threshold.
  - `[low]` `[patch]` (blind) The anti-farming test never proves the cut mattered. Fix: count effective back-dated cases and assert there is at least one.

## Design Notes

- **Per-category ledgers are safe:** `netSpend`, carry, survival and eligibility all filter by `budget.categoryId`. So giving each budget only its category's counted rows gives identical results while cutting the cost from about days × budgets × ledger to days × category rows. This settles the cost item Story 4.1 deferred.
- **Anti-farming scope:** limits only ever rise in the generated states. With `min(at-start, resolved)`, a raise can't lift a past day or a close. Lowering a limit and then raising it again in the same window can restore XP up to its pre-lowering value. That is a correction, so it is allowed and is not in the property test's op set.
- **Today and pending periods:** day-under XP needs `isDayOver`, and close XP needs `isFinal`. So XP for today and for the grace window appears later without ever being granted early. Day-logged XP counts today at once, as the catalog has no delay for it.

## Verification

**Commands:**
- `flutter analyze` -- expected: No issues found.
- `flutter test test/domain/ test/architecture_test.dart` -- expected: all pass.
- `flutter test` -- expected: all pass except the 4 known `test/tool/release_tag_test.dart` CLI failures, which also fail on the baseline (`dart run` build hooks in this environment).

## Auto Run Result

Status: blocked

Blocking condition: intent gap. Back-dated rows can farm XP from final windows, and the planning docs don't say which rows a final window's XP may read.

**Unresolved questions:**
1. **Eligibility:** should a window's eligibility ignore debits whose game time is at or after `graceEnd(window)`? That would stop a back-dated 1-unit debit from making a past window eligible.
2. **Day-under-budget XP:** should a final window's day-under-budget XP also read only rows with game time before `graceEnd(window)`? That would stop back-dated credits from lifting past days. The alternative is to keep the full ledger, so that rows added later move XP either way, as edits do.
3. **Cut-off timestamp:** which timestamp sets the cut-off? The spine says game time (`capturedAt ?? createdAt`); Story 2.4's acceptance criteria say `createdAt`.

**Recommendation:** once a window is final, read its XP (eligibility, day under budget, close) only from rows with game time before its `graceEnd`, matching survival. Edits to those rows still apply. In code, either `isEligible` and `isDayUnderBudget` in `terms.dart` take the cut, or `totalXp` passes them a cut ledger for final windows.

**Attempted change:** [spec-4-2-attempt-1.patch](spec-4-2-attempt-1.patch), against baseline `8b9725e23fc23c0ae7551d5370dcd67ebd48ef07`. Before the halt, `flutter analyze` was clean, and `flutter test` passed except for the 4 known `release_tag_test.dart` failures.

**Working tree:** the code was not reverted. The agent policy blocks file deletion, and reverting only `terms.dart` would break the build while the new files remain. To revert, run `git checkout -- lib/domain/game/rules/terms.dart`, then `git rm -f` (or delete) these files:
- `lib/domain/game/model/catalog.dart`
- `lib/domain/game/rules/xp.dart`
- `lib/domain/game/rules/level.dart`
- `test/domain/game/catalog_test.dart`
- `test/domain/game/level_test.dart`
- `test/domain/game/xp_test.dart`

### Resumed run (2026-10-22): done

Status: done. The block above was resolved when the user approved the window-cut recommendation; see the Spec Change Log.

**Summary:**
- **XP and level:** `totalXp(snapshot, nowUtcMs)` is derived from the four catalog sources.
  - Day logged: `createdAt`-based.
  - Day under budget: share-based, counted only once the day is over.
  - Period close and clean sweep: counted only once the window is final.
- **Level curve:** `level`, `xpIntoLevel`, `xpForNextLevel` and `xpForLevel`.
- **Catalog:** a versioned `GameCatalog` holds every catalog id, number and threshold.
- **Window cut:** a window's eligibility and day-under-budget XP read only rows whose game time is before its `graceEnd`. That closes back-date farming.

**Files changed:**
- `lib/domain/game/model/catalog.dart` -- `GameCatalog` v1: the XP values, level factor, 18 award ids and thresholds.
- `lib/domain/game/rules/terms.dart` -- the window cut in `isEligible` and `isDayUnderBudget`, the new `isDayOver` and `loggedDayCount`, and updated dartdoc and header.
- `lib/domain/game/rules/xp.dart` -- `totalXp`, with per-budget category, limit and reset slices and a memo per budget per window.
- `lib/domain/game/rules/level.dart` -- the level curve.
- `test/domain/game/catalog_test.dart` -- every id and number checked against `game-catalog.md`, with threshold maps checked both ways.
- `test/domain/game/level_test.dart` -- the level table and negative input.
- `test/domain/game/xp_test.dart` -- covers:
  - every matrix row and a carry window-cut case;
  - two-way corrections;
  - DST;
  - the anti-farming property test (seed 42, 200 cases; compared at t and at the grace end; asserts at least one effective back-dated case);
  - performance and the no-money scan.
- `test/domain/game/terms_test.dart` -- direct window-cut tests at the `graceEnd` boundary. One test title and comment were renamed; no assertions changed.
- `spec-4-2-attempt-1.patch` -- the first attempt, kept as the record the blocked pass refers to.

**Review findings:**
- **Pass 1:** the window-cut intent gap was resolved by the user. Its other findings were applied through the amendment or rejected as logged.
- **Loop 1 (23 findings):**
  - **Patched (10 findings in 8 entries):**
    - 2 medium entries (one is two findings grouped): the carry window-cut test with qualified dartdoc, and the category-vs-id test fixture.
    - 6 low entries (two of them grouped findings):
      - direct terms tests;
      - the test rename;
      - the `nowUtcMs` doc;
      - the reverse threshold check;
      - the effective-case counter;
      - the spec status write-back.
  - **Deferred (1):** performance, to be measured on a device when Story 4.3 wires the header.
  - **Rejected as low (6):**
    - the single-op property design;
    - the lexical no-money scan;
    - currency independence and dating being structural;
    - `catalog_test` reading the doc from the repo root;
    - the `untouchedMinHpRatio` double;
  - **Rejected as false (6):**
    - the per-window denominator;
    - game time vs `createdAt` (decided);
    - edits raising XP (intended);
    - an invalid `periodStartDay` (unreachable);
    - an ended budget in later windows (by definition);
    - the duplicate of the edits finding.

**Follow-up review recommended:** false. 2 medium entries and 6 low were patched, and none was high. The patches only add tests and fix wording. A mutant check (removing the cut) confirms the new tests fail without the cut, so no specific risk remains unverified.

**Verification:**
- `flutter analyze`: no issues.
- `flutter test`: everything passes except the 4 known `test/tool/release_tag_test.dart` CLI failures, which also fail on the baseline (`dart run` build hooks in this environment).

**Residual risks:**
- On-device cost of `totalXp` is unmeasured (deferred).
- Corrections to existing rows can still raise a final window's XP. The epic allows this by design.
- A credit back-dated into an old period can change an open window's XP through carry.
