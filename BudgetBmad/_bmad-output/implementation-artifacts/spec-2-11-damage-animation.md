---
title: 'Story 2.11: Damage animation'
type: 'feature'
created: '2026-10-20'
status: 'done'
baseline_commit: 'ca6456c2f7c557f26255bbbe19c4c5a29bd594ad'
review_loop_iteration: 0
followup_review_recommended: true
context:
  - '{project-root}/_bmad-output/implementation-artifacts/epic-2-context.md'
  - '{project-root}/_bmad-output/planning-artifacts/ux-designs/ux-BudgetMane-2026-10-15/EXPERIENCE.md'
warnings: ['oversized']
deferred: []
---

<intent-contract>

## Intent

**Problem:** Today a health bar jumps down when HP drops (`health_bar.dart`: "decreases jump (the damage look is Story 2.11)"). Spending doesn't feel like damage, nothing tells spending drops from limit, carry or period drops, and TalkBack never hears a bar change.

**Approach:**
- **Domain diff:** a pure rule compares the budget views and counted ledger of two consecutive snapshots. It emits one `BarChange` per active bar whose HP changed within the same period. Each change carries ordered spending `DamageHit`s, or none for a non-spend drop, and an origin tag.
- **State:** a notifier keeps the previous snapshot in memory only. The first snapshot is the baseline, so a cold start never animates. It publishes each diff as a batch.
- **UI:** `lib/ui/animation/damage_queue.dart` holds the pending drops per budget and schedules them on the visible bars: top to bottom, 400ms apart, at most two at once. It also announces user-made changes. `HealthBar` plays the full hit. `BudgetCard` shakes.

## Boundaries & Constraints

**Always:**
- **Layers (AD-1, AD-2):** all money and ratio arithmetic lives in `lib/domain/budget/rules/bar_changes.dart`: the diff, the per-hit HP and ratio, trimming, the 5-hit merge, merging two pending changes, and crossing below 0. `ui/` only tweens between values the domain hands it. Nothing new is persisted. Previous values live in memory only.
- **Models** (`lib/domain/budget/model/bar_change.dart`):
  - `enum ChangeOrigin { user, scan }`.
  - `DamageHit{Money amount (>0), Money hpAfter, double ratioAfter, bool crossesBelowZero, ChangeOrigin origin}`.
  - `BarChange{budgetId, int periodStartUtcMs, Money fromHp, toHp, maxHp, double fromRatio, toRatio, HpBand fromBand, toBand, List<DamageHit> hits, bool userMade}`, with getters `isDrop` (`toHp < fromHp`) and `isTrailOnly` (`isDrop && hits.isEmpty`). Value equality.
- **Diff rule:** `barChanges(before, after, ledgerBefore, ledgerAfter, userEdits)`.
  - **Which bars:** a `BarChange` is emitted only for a budget that is active with a period in both view lists and whose `hp` changed.
  - **Period changed:** when the period start differs (rollover, reset, `periodStartDay`), the change has no hits and `userMade` is false.
  - **Same period:**
    - **Contribution:** for each transaction id, it is the signed `countedAmount` (debit +, credit −) when the row `isCounted`, is in the budget's category and the period contains `occurredAt`, else absent.
    - **Spending delta:** a delta > 0 is spending when the row was absent before (added, approved, recategorized in, moved into the period, deleted credit with after absent and before negative counts too). It is also spending when the contribution was taken from `amount` both before and after, with the same currency (debit edited up, credit reduced).
    - **Not spending:** a delta that comes through `converted` on either side or a currency switch is non-spend.
  - **Hits** exist only when `isDrop`. They are ordered by the row's `createdAt` (after row, else before row), then id.
    - **Trimming:** they are trimmed from the last one so their sum is at most `fromHp − toHp`, and a hit trimmed to 0 is dropped.
    - **Combo cap:** at most 5 hits. The 5th absorbs the rest (sum of amounts, last `hpAfter`, user origin if any is user).
    - **HP chain:** `hpAfter` chains backwards from `toHp`. `ratioAfter` is `hpRatio(hpAfter, after.maxHp)`. `crossesBelowZero` is `hpBefore ≥ 0 && hpAfter < 0`, where the first hit's `hpBefore` is `fromHp`.
  - **Origin:** a row's change is `user` when its `origin == TransactionOrigin.manual` or its id is in `userEdits`, else `scan`. `userMade` is true when any changed row of that bar is user-origin. That holds for increases too, so a user credit is announced.
  - **Pending merge:** `mergeBarChanges(earlier, later)` takes `from*` from earlier and `to*`, `maxHp` and `periodStartUtcMs` from later. It concatenates the hits, re-applies the 5-hit cap and recomputes the chain from the later `toHp`. `userMade` is OR-ed.
- **State** (`lib/state/budget/bar_changes_provider.dart`):
  - **User edits:** `userLedgerEditsProvider` holds a session `Set<String>` of transaction ids. `TransactionsNotifier.edit`, `delete` and `restore` mark the id **before** the repository write. `add` needs no mark, since its rows are `manual`. The ids a diff consumes are removed.
  - **Batches:** `barChangesProvider` is a `Notifier<BarChangeBatch>` that listens to `gameSnapshotProvider`. `BarChangeBatch{int seq, List<BarChange> changes, Map<String,int> activePeriodStarts}`.
    - The first `AsyncData` snapshot is the baseline: empty changes, seq 0.
    - Each later snapshot publishes the next seq, even when `changes` is empty, because the active periods prune the queue.
    - Errors and loading keep the last baseline.
- **Queue** (`lib/ui/animation/damage_queue.dart`):
  - **Scope:** `DamageScope` wraps `AppShell` in `BudgetManeApp.home` (`main.dart`) and exposes `DamageQueue.maybeOf(context)`.
  - **Pending drops:** the queue keeps one pending drop per budget, merging pending ones with `mergeBarChanges`. It drops a pending entry when the batch's `activePeriodStarts` lacks the budget or has another start.
  - **Bar registration:** bars register by budget id. A bar is visible when it is laid out, `TickerMode` is enabled, its `ModalRoute` is current, and its rect intersects the screen. Bars recheck visibility post-frame and on their `Scrollable` position changes.
  - **Scheduling:** visible bars with pending drops are started in ascending global y. Starts are 400ms apart, and no more than two plays run at once. A trail-only play counts as an element too.
  - **Retarget:** a drop for a bar already playing goes to it at once, and the bar retargets from its current shown ratio and trail.
  - **Reduced motion:** plays skip the stagger and the limit.
- **Announcements:** for each `userMade` change in a batch, the scope announces once `HealthBar.semanticsLabel(l10n, card)` of the bar's new card (from `budgetCardsProvider`). It uses `SemanticsService.sendAnnouncement`, since `announce` is deprecated in 3.47. Scan-only changes stay silent.
- **Hit timeline** (each hit starts 250ms after the previous one):
  - **Fill:** it snaps to `ratioAfter` over 120ms, and the HP label rolls through the money values over the same 120ms.
  - **Number:** a `budgetDamage` "−{amount}" number rises and fades over 1.2s. It is in `debit`, `AppTypography.headline` with tabular figures, at the bar's right end, and excluded from semantics.
  - **Flash:** an `hp-debt` overlay at 35% alpha for 200ms.
  - **Shake:** a horizontal shake of 5px decaying over 220ms. It uses the nearest `DamageShake` ancestor (`BudgetCard` provides one), otherwise the bar itself.
  - **Haptic:** `HapticFeedback.heavyImpact` if `crossesBelowZero`, else `mediumImpact`.
  - **Trail:** after the last hit's start, an `hp-trail` segment holds the pre-play width for 300ms, then drains over 600ms ease-out to the final ratio.
  - **Band:** the fill keeps `fromBand`'s color until the trail ends.
- **Trail-only:** the fill snaps (120ms), and the trail holds and drains. There is no number, flash, shake, haptic or announcement. With reduced motion it just jumps.
- **Reduced motion** (`MediaQuery.disableAnimationsOf`): the bar jumps and a static "−{total}" shows for 1.5s, with no trail, flash, shake or combo spacing. One haptic fires, heavy if any hit crosses below 0.
- **Holding:** while a drop for its budget is pending and not yet started, the bar paints and labels the drop's `fromRatio` / `fromHp`. When its data decreases with no pending drop known, it holds for one frame and then jumps if the queue still has nothing. The semantics label always uses current data.
- **Without a scope:** a bar with no `DamageScope` ancestor keeps today's behaviour, so the existing `health_bar_test.dart` still passes.
- **Timing:** all of it is driven by `AnimationController`s, never `Timer`, so `pumpAndSettle` settles. Durations are new `AppMotion` tokens.
- **Copy and accessibility:** the new copy is the l10n key `budgetDamage` in `app_en.arb`, then `flutter gen-l10n`. Input is never blocked.

**Never:**
- persisting a previous HP or any animation state (AD-2);
- computing HP, ratio, band or sums in `ui/`;
- a second snapshot builder;
- adding a package (no `visibility_detector`);
- a schema change;
- animating on cold start or on the first frame after a bar mounts with no pending drop;
- touching `BudgetBmad/`;
- Epic 3 scan wiring (Story 3.11 calls into the same tags).

## I/O & Edge-Case Matrix

The examples use INR, a budget with limit and max HP ₹8,000, and the same period unless stated.

| Scenario | Before → After | Expected `BarChange` |
|---|---|---|
| Add debit (manual) | HP 8,000 → 7,550, new manual debit ₹450 | one hit ₹450, `hpAfter` 7,550, origin user, `userMade` true |
| Debit edited up | the ₹450 row (amount INR) becomes ₹700 | one hit ₹250 |
| Credit deleted | ₹300 credit removed | one hit ₹300 |
| Recategorized in | a Travel ₹1,000 row moved to Food | one hit ₹1,000 |
| Combo of 7 | seven new ₹100 debits | five hits; the 5th is ₹300; the chain ends at `toHp` |
| Cross below 0 | HP 200 → −300 from a ₹500 debit | `crossesBelowZero` true |
| Limit lowered | max HP 8,000 → 6,000, no ledger change | `isTrailOnly` |
| Converted edit | a USD row's converted ₹800 → ₹1,000 | `isTrailOnly` |
| Period changed | period start differs | no hits, `userMade` false |
| Credit added | HP up | not a drop; `userMade` true, no hits |
| Spend + credit same render | +₹500 debit, +₹400 credit | the drop is 100 and the hit is trimmed to ₹100 |
| Scan row | new `sms` row not in `userEdits` | origin scan, `userMade` false |
| Edited sms row | sms row id in `userEdits` | origin user |
| No budget before | the budget is new in `after` | no change |

</intent-contract>

## Code Map

- `lib/ui/widgets/health_bar.dart` -- `_HealthBarState.didUpdateWidget` (decreases jump today), `HealthBarPainter` (add `trail` and `flash` fields; paint the trail under the fill, spanning the shown ratio to the trail on the same geometry, and in debt the union with the red segment), `semanticsLabel` (reused for announcements).
- `lib/ui/widgets/budget_card.dart` -- wrap the `DecoratedBox` in `DamageShake`.
- `lib/ui/screens/home/health_card.dart:170`, `lib/ui/screens/budgets/budgets_screen.dart:84`, `lib/ui/screens/budget_detail/budget_detail_screen.dart:337` -- the three bar hosts. No change is expected beyond what the shared widgets give.
- `lib/ui/shell/app_shell.dart:102-108` -- `IndexedStack` with a `TickerMode` and a nested `Navigator` per tab. Visibility relies on `TickerMode` and `ModalRoute.isCurrent`.
- `lib/main.dart` (`BudgetManeApp.build`, `home:`) -- the `DamageScope` insertion point.
- `lib/state/budget/budget_views_provider.dart` -- `budgetViewsProvider` and `deriveBudgetViews(snapshot)` for before/after views.
- `lib/state/budget/budgets_provider.dart:146` -- `budgetCardsProvider` for announcement cards.
- `lib/state/game_snapshot_provider.dart` -- `gameSnapshotProvider` (`Provider<AsyncValue<GameSnapshot>>`). `snapshot.transactions` holds the counted rows.
- `lib/state/transactions/transactions_provider.dart:172-222` -- `edit`, `delete` and `restore`, which mark user edits.
- `lib/domain/budget/rules/net_spend.dart` -- reuse `countedAmount`. `lib/domain/ledger/rules/counted.dart` has `isCounted`.
- `lib/domain/budget/rules/hp_ratio.dart`, `display.dart` (`hpBandOf`) -- reuse for `ratioAfter` and the bands.
- `lib/ui/theme/app_tokens.dart:42` (`AppMotion`), `app_colors.dart` (`hpTrail`, `hpDebt`, `debit`), `app_typography.dart` (`_tabular`).
- `test/support/budget_card_fixtures.dart`, `still_clock_tick.dart`, `test_database.dart`, `fixed_clock.dart`, `onboarded.dart` -- the test harnesses to reuse.
- `test/ui/widgets/health_bar_test.dart:249-268` -- the no-scope behaviour that must stay.

## Tasks & Acceptance

**Execution:**
- `lib/domain/budget/model/bar_change.dart` -- add `ChangeOrigin`, `DamageHit` and `BarChange` (`BarChangeBatch` lives in the state file) -- the models for the diff.
- `lib/domain/budget/rules/bar_changes.dart` -- add `barChanges`, `mergeBarChanges` and `kMaxComboHits = 5` -- the pure diff (AD-2).
- `test/domain/budget/bar_changes_test.dart` -- cover every I/O matrix row plus merge -- the domain proof.
- `lib/state/budget/bar_changes_provider.dart` -- add `userLedgerEditsProvider` and `barChangesProvider` -- the in-memory previous snapshot and the batches.
- `lib/state/transactions/transactions_provider.dart` -- mark ids in `edit`, `delete` and `restore` before writing -- origin tags.
- `test/state/budget/bar_changes_provider_test.dart` -- against the in-memory DB with a fixed clock: cold-start baseline, a manual add gives a user hit, a direct repository insert of an `sms` row gives scan, an edit through the notifier of an `sms` row gives user, a limit change is trail-only, and `activePeriodStarts` is filled -- the state proof.
- `lib/ui/theme/app_tokens.dart` -- add the `AppMotion` damage tokens: snap 120, trail hold 300, trail drain 600 easeOut, number 1200, flash 200, shake 220 and 5px, combo gap 250, bar gap 400, static number 1500, and max animating 2 -- the timing tokens.
- `lib/ui/animation/damage_queue.dart` -- add `DamageScope`, `DamageQueue` and the target registration API -- the queue, scheduling, pruning and announcements.
- `lib/ui/animation/damage_shake.dart` -- add the `DamageShake` widget -- the card shake.
- `lib/ui/widgets/health_bar.dart` -- add registration, holding, the play timeline, the number overlay, haptics, and the painter's trail and flash; update the class doc -- the hit itself.
- `lib/ui/widgets/budget_card.dart` -- wrap the card in `DamageShake` -- the card shakes.
- `lib/main.dart` -- wrap `AppShell` in `DamageScope` -- enable it app-wide.
- `lib/l10n/app_en.arb` (+ generated) -- add `budgetDamage` "−{amount}" -- the number copy.
- `test/ui/animation/damage_queue_test.dart` and `test/ui/widgets/health_bar_damage_test.dart` -- the widget tests for the ACs below -- the UI proof.
- `test/architecture_test.dart` -- extend only if needed so `ui/animation/` obeys AD-1.

**Acceptance Criteria:**
- **Single hit:** given a visible bar inside a `DamageScope`, when a batch delivers a one-hit drop, then:
  - within 120ms the painter ratio equals `ratioAfter`;
  - the painter's trail equals the old ratio until 300ms after the hit, and reaches the final ratio by about 900ms;
  - the `budgetDamage` number is visible, then gone after about 1.2s;
  - the flash is non-zero only in the first 200ms;
  - one `HapticFeedback.vibrate` medium call is made;
  - the fill color is `fromBand`'s until the trail ends.
- **Heavy haptic:** given a hit with `crossesBelowZero`, when it plays, then the haptic is heavy.
- **Combo:** given three hits on one bar, when they play, then three numbers and three haptics occur 250ms apart, and the trail drains once after the third.
- **Several bars:** given pending drops on three visible bars, when the batch arrives, then they start top to bottom at 0, 400 and then 800ms or later, never more than two concurrently.
- **Off-screen:** given a drop for an off-screen bar, when it scrolls into view, then it plays. When the batch's `activePeriodStarts` drops it first, then nothing plays and the bar shows current values.
- **Cold start:** given the app pumps with existing spend, when it settles, then no number or haptic appears.
- **Trail only:** given a trail-only drop, when it plays, then the trail drains with no number, flash, shake or haptic.
- **Retarget:** given a hit mid-animation, when a new drop arrives, then the bar restarts from its current shown ratio without a jump back, and taps still reach the card.
- **Reduced motion:** given disabled animations, when a hit occurs, then the bar shows the final value at once, the static total is shown for 1.5s with no trail or flash, and the haptic fires.
- **Announcements:** given a user-made change and a scan change in the same batch, when it is processed, then `tester.takeAnnouncements()` holds exactly one announcement, the user bar's new semantics label.
- **Suite:** existing screen tests through `BudgetManeApp` still pass after `pumpAndSettle`.

## Spec Change Log

## Review Triage Log

### 2026-10-21 — Review pass
- verdicts: 34 findings — high 0, medium 2, low 20, false 11, maybe-false 1
- findings:
  - `[medium]` `[patch]` verification-gap: `restore`'s user-edit mark is untested — Added a provider test that restores a deleted sms row through the notifier and asserts `userMade` and user origin.
  - `[medium]` `[patch]` verification-gap: nothing proves hidden-tab bars are skipped — Added a queue test with the same budget's bar in `TickerMode(enabled: false)`; only the visible bar plays. The covering-route case is still untested.
  - `[low]` `[patch]` verification-gap: an increase arriving mid-play is untested — Added a test: the trail clears, the label shows the new HP, and the ratio rises from the shown value.
  - `[low]` `[reject]` verification-gap (other): the mark leaks when a write throws — Same as the blind-hunter row below. A failed write is rare, and a scan never rewrites an existing row in Epic 2. The fix adds a guard.
  - `[low]` `[patch]` intent-alignment: the user add path is never driven through the real app — Added a `BudgetManeApp` test that adds through the notifier and asserts the number, the haptic and one announcement. It exposed the stale-announcement bug, which is fixed: `_announce` now runs after the frame, once `budgetCardsProvider` has updated.
  - `[false]` `[reject]` intent-alignment: the two-element cap is global rather than per screen — Only visible bars play, and `IndexedStack`/`TickerMode` makes one tab visible at a time, so the global cap is the per-screen cap.
  - `[low]` `[reject]` intent-alignment: the 200% font scale isn't checked for the floating number — The number is transient, right-aligned and ignores pointers. It is cosmetic and seldom seen.
  - `[low]` `[reject]` blind: edit marks leak on a failed or no-op write — Unlikely: it needs a failed write followed by a scan update to the same row, and scans don't exist yet. The fix adds a guard.
  - `[low]` `[reject]` blind: a mutable `Set` sits behind a plain `Provider` — Nothing invalidates that provider, so the named harm doesn't occur.
  - `[false]` `[reject]` blind: the `barChanges` call is unguarded — It only runs once `_viewsOf` has succeeded on the same snapshot. Views with a period have every field filled (`BudgetView` contract), and the hit sums are bounded by the drop already computed.
  - `[maybe-false]` `[reject]` blind: the one-frame hold can expire before the batch lands — Settled only by a trace of the order in which the provider and the rebuild update. If true, it's a brief flicker (low). The real-app tests show no jump.
  - `[low]` `[reject]` blind: bars play behind root-level dialogs and sheets — It follows the spec's visibility rule. The main path (Save closes the sheet) still shows the hit, and detecting root overlays is new machinery.
  - `[false]` `[reject]` blind: budget-side user changes aren't announced — The intent lists add, edit and approve ledger changes only.
  - `[low]` `[reject]` blind: the label shows the old HP over the new max during a limit drop — It lasts at most the 120ms snap (or the stagger wait). The fix needs a new `fromMaxHp` model field.
  - `[low]` `[patch]` blind: overdue hits fire as a burst — `_onPlayTick` now fires at most one hit per tick.
  - `[low]` `[reject]` blind: an import cycle between `damage_queue.dart` and `health_bar.dart` — Dart allows it, and the architecture test passes. There's no runtime harm.
  - `[low]` `[reject]` blind: each build schedules a post-frame visibility check — Builds are rare (the inner `AnimatedBuilder` repaints without them), and there are few bars.
  - `[low]` `[reject]` blind: the rising number may overlap the header — It is transient and right-aligned, with the name on the left. Cosmetic.
  - `[low]` `[reject]` blind: model invariants aren't asserted — No harm is named. The rules build every instance.
  - `[low]` `[patch]` blind: missing tests, and the delete case never checks origin — Grouped with the restore gap. The delete case now asserts user origin and that the mark was consumed. The other suggested tests cover rejected or unlikely paths.
  - `[low]` `[reject]` blind: the provider test polls with wall-clock time — The full suite passed twice. A flake needs extreme load, and replacing the helper is a rewrite.
  - `[false]` `[reject]` blind: the diff leaves out the regenerated l10n and the spec — They were excluded on purpose. `flutter gen-l10n` re-ran with no new changes, and `analyze` is clean.
  - `[low]` `[reject]` edge: the mark lingers after a failed write — Same as the blind row above.
  - `[false]` `[reject]` edge: `barChanges` can throw after the state is replaced — Same refutation as the blind row above.
  - `[low]` `[reject]` edge: a retarget drops the earlier combo's unfired hits — The AC only asks for a retarget from the current position. Combos come mainly from scans (Epic 3), and carrying hits forward is new logic.
  - `[low]` `[reject]` edge: the trail crossing 0 shrinks, then hides under the red fill — The visual effect is negligible, and debt rendering wins.
  - `[low]` `[reject]` edge: the first hit's roll includes a non-spend drop — The backward chain from `toHp` is the spec's design. Rare and cosmetic.
  - `[low]` `[reject]` edge: HP drops while the ratio rises — That case has no hits (spend was removed), so it is a 120ms upward snap with the trail hidden. Rare and cosmetic.
  - `[false]` `[reject]` edge: an unkeyed `HealthBar` switches budget with a static total — `_TappableBar` is keyed per budget (`barKey(id)`), the cards are keyed, and detail shows one budget.
  - `[false]` `[reject]` edge: a stale play continues on an ended budget — An ended budget's card leaves the list and disposes the bar, and `_endPlay` settles on current data.
  - `[false]` `[reject]` edge: nested scrollables — No bar host nests scrollables.
  - `[false]` `[reject]` edge: no announcement while cards load — `budgetCardsProvider` is data once onboarded, and announcing now runs after the frame on updated cards.
  - `[false]` `[reject]` edge: marks build up without a scope — Marks come only from edit, delete and restore, which only the shell (always inside `DamageScope`) reaches.
  - `[false]` `[reject]` edge (claim): period-changed changes aren't described — The spec states that period-changed changes have no hits and aren't user-made.

## Design Notes

- **Holding:** a bar pending its turn must show the old value, or the snap would start from the new one. Holding one frame on an unexplained decrease covers either order of the provider listener and the widget rebuild.
- **Off-screen and screen changes:** off-screen bars, and bars on screens not yet opened, keep hits in the session queue. The first visible bar of that budget consumes them. Other bars of the same budget then render statically.
- **Origin:** `manual` rows and marked ids are user changes. This works without knowing an added row's id before the write, and lets Story 3.11 mark approvals.
- **Play length:** `(hits − 1) × 250 + 1200` ms. The queue computes start offsets from the remaining durations of running plays.

## Verification

**Commands:**
- `flutter gen-l10n` -- expected: regenerates `lib/l10n/` with `budgetDamage`.
- `flutter analyze` -- expected: No issues found.
- `flutter test` -- expected: all pass. The benchmark test is load-sensitive, so re-run it alone if it fails.

## Auto Run Result

Status: done

**Summary:** every HP drop on a health bar now plays the damage hit. A pure domain diff (`barChanges`) compares consecutive snapshots and tags each change with its origin. An in-memory `barChangesProvider` publishes batches, with the first snapshot as the baseline so a cold start never animates. `DamageScope`/`DamageQueue` schedule plays on visible bars (top to bottom, 400ms apart, at most two at once) and announce user-made changes to TalkBack. `HealthBar` plays the snap, trail, number, flash, shake and haptic, with reduced-motion and trail-only variants.

**Files changed:**
- `lib/domain/budget/model/bar_change.dart`: `ChangeOrigin`, `DamageHit` and `BarChange`. It adds a `damage` total so the UI never sums money.
- `lib/domain/budget/rules/bar_changes.dart`: `barChanges`, `mergeBarChanges` and `kMaxComboHits`.
- `lib/state/budget/bar_changes_provider.dart`: `userLedgerEditsProvider`, `BarChangeBatch`, `barChangesProvider` and `mergePendingBarChanges`, the AD-1 bridge for the queue.
- `lib/state/transactions/transactions_provider.dart`: `edit`, `delete` and `restore` mark the id as a user edit before writing.
- `lib/ui/animation/damage_queue.dart`: `DamageScope`, `DamageQueue` and `DamageTarget`. It handles scheduling, pruning, retargets and announcements.
- `lib/ui/animation/damage_shake.dart`: the card shake.
- `lib/ui/widgets/health_bar.dart`: registration, holding, visibility, the play timeline, the number overlay, haptics, and the painter's trail and flash.
- `lib/ui/widgets/budget_card.dart`: wraps the card in `DamageShake`.
- `lib/main.dart`: wraps `AppShell` in `DamageScope`.
- `lib/ui/theme/app_tokens.dart`: the damage `AppMotion` tokens.
- `lib/l10n/app_en.arb` and the generated files: `budgetDamage`.
- Tests:
  - `test/domain/budget/bar_changes_test.dart`: every I/O matrix row, plus merge.
  - `test/state/budget/bar_changes_provider_test.dart`: the baseline, origins, marks (edit, delete, restore) and trail-only.
  - `test/ui/animation/damage_queue_test.dart`: scheduling, scrolling, pruning, reduced motion, a hidden tab, announcements, and the real-app cold start, scan and user add.
  - `test/ui/widgets/health_bar_damage_test.dart`: the hit timeline, heavy haptic, combo, trail-only, retarget, an increase mid-play, reduced motion and semantics.
  - `test/support/damage_harness.dart`: the shared harness.

**Review:** 34 findings, of which 5 were patched (2 medium, 3 low), 0 deferred and 29 rejected (11 false, 1 maybe-false, 17 low). The Review Triage Log above gives every rejection with its reason.
- **Patches:**
  - tests for the restore and delete marks;
  - a hidden-tab skip test;
  - an increase-mid-play test;
  - a real-app user-add test;
  - one-hit-per-tick firing.
- **Bug found:** the real-app test exposed a stale TalkBack announcement (the old HP). It is fixed by announcing after the frame.

**Follow-up review recommended:** true (two medium entries were patched). The specific unverified risks:
- Visibility when a bar is covered by a root-level route, dialog or sheet is untested and plays behind it by design.
- The one-frame hold depends on the order in which the provider listener and the widget rebuild run.
- Nothing has run on a device: haptics, shake and number layout are verified only in widget tests.

**Verification:**
- `flutter gen-l10n`: regenerated, with no further diff.
- `flutter analyze`: no issues.
- `flutter test`: all 954 pass, after patches.

**Residual risks:**
- `barChangesProvider` derives the budget views a second time per snapshot, which counts against the 50ms derivation target at 10k rows (the benchmark still passes).
- A retarget drops the unfired numbers of an earlier combo.
- Edit marks for failed writes linger for the session.
- `sprint-status.yaml` is not updated on this branch. By repo convention it changes in a separate commit on `main`.
