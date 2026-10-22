---
title: 'Story 3.11: Integration with health bars'
type: 'feature'
created: '2026-10-22'
status: 'done'
baseline_revision: 'f7b4728aefbfc4a4558304d469179a5236ea7920'
review_loop_iteration: 0
followup_review_recommended: false
context:
  - '{project-root}/BudgetBmad/_bmad-output/implementation-artifacts/spec-2-11-damage-animation.md'
warnings: ['oversized']
deferred: []
---

<intent-contract>

## Intent

**Problem:** Story 2.11 already tags imported rows `scan` (silent) and Approve as a user edit (announced), but nothing proves it end to end. Also, one drain imports its messages one write at a time, so each import is its own snapshot. On a visible bar, every later import retargets the running play: the hits fire a few ms apart instead of 250 ms apart, and more than 5 hits are never merged (UX-DR8 combo rules broken).

**Approach:** `DamageScope` holds the start of scan-only drops while an SMS drain is in flight, plus a short settle window after it ends. The drain's drops merge into one pending change per bar (`mergePendingBarChanges`, which caps at 5) and play as one combo when the hold lifts. Integration tests through `BudgetManeApp` cover both ACs.

## Boundaries & Constraints

**Always:**
- **Hold rule** (`lib/ui/animation/damage_queue.dart`): `_schedule` skips starting a non-playing bar whose pending change is not `userMade` while held.
  - "Held" = `smsImportNotifierProvider.select((s) => s.draining)` is true, or the settle controller is running.
  - Retargets of already-playing bars are not held (a playing bar takes every change).
  - A pending change merged with a user change (`userMade` true) is not held.
  - Bars with held drops keep holding their `fromRatio`/`fromHp` (existing `pendingFor` behaviour).
- **Settle:** when `draining` turns false, an `AnimationController` of the new token `AppMotion.damageImportSettle` (150 ms) runs. A batch landing in that window still merges. On completion `_schedule()` runs. If `draining` turns true again, the hold continues. No `Timer`, so `pumpAndSettle` settles.
- **Reduced motion:** the hold still applies, so the drain's drops show one combined static "−{total}" and one haptic.
- **Announcements are unchanged:** scan-only changes are silent; each `userMade` change announces `HealthBar.semanticsLabel` once, post-frame, whether or not its bar is visible.
- Approve keeps marking the id through `TransactionsNotifier.approve` (`_markUserEdit`); the importer never marks.
- The import result snackbar's own announcement (UX-DR41) is not a bar announcement. Tests assert that no announcement equals or contains the bar's sentence, not that there are zero announcements.

**Never:**
- a change to the domain rules (`bar_changes.dart`), the snapshot or the importer's write path;
- persisting anything, or a schema change;
- `Timer`s or a new package;
- announcing scan-only changes;
- touching `BudgetBmad/` (except this spec).

## I/O & Edge-Case Matrix

The examples use a Food budget, INR, limit ₹8,000, ₹3,000 already spent (HP ₹5,000), with Home visible and auto-add on. The Swiggy SMS is a confident HDFC debit of ₹250 (category `food`).

| Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----------|--------------|---------------------------|----------------|
| Live drain, one SMS | a tick drains 1 Swiggy SMS | one hit "−₹250" on the Food bar, one medium haptic, the label ends at ₹4,750 / ₹8,000; no announcement contains the bar sentence | — |
| Resume drain, 3 SMS | pause, resume, and the drain imports 3 confident debits | one combo: three "−₹" numbers that start ≥ 250 ms apart (not on the same frame), three haptics, one trail; silent | — |
| Drain of 7 | 7 confident debits in one drain | five hits; the 5th carries the remaining three amounts | — |
| Bar off Home tab | a drain while the Inbox tab shows | nothing plays; on returning to Home the combo plays | — |
| Review SMS | autoAdd off, so the drain stores a review row | no bar change, nothing plays | — |
| Approve on Inbox | tap Approve on the review card | exactly one announcement equal to the Food bar's new sentence (₹4,750 left); on Home the bar plays "−₹250" | approve failure: existing snackbar, no hit |
| Approve via Edit → Save | Save in the transaction sheet on a review row | same as Approve | — |
| User add during drain | a manual add on Food while a drain is running | the user hit is not held; it plays and is announced | — |
| Reduced motion, 3 SMS | animations disabled | a static "−₹750" and one haptic | — |

</intent-contract>

## Code Map

- `lib/ui/animation/damage_queue.dart` -- `_DamageScopeState`: `_onBatch` (merging into `_pending`), `_schedule` (the start loop where the hold goes; the `_playing` retarget loop stays unheld), `build` (where `ref.listen(barChangesProvider, …)` lives; add a listen on `smsImportNotifierProvider.select((s) => s.draining)`), and `_gap` (the controller pattern for the settle controller; switch to `TickerProviderStateMixin`).
- `lib/state/sms/sms_import_notifier.dart:64` -- `SmsImportState.draining`: set true at the first channel call in `_pages` (line ~268), false in `_drainLocked`'s final state. Each message is a separate `importSms` write (`_importPage`, ~line 345), so the snapshot re-emits per import. No change is expected.
- `lib/ui/widgets/sms_import_progress.dart:35` -- an existing UI read of `draining` via `select` (the pattern to copy).
- `lib/ui/widgets/health_bar.dart:247` -- `play` (a retarget starts a new `_Play` from what is shown: the reason the hold is needed). No change is expected.
- `lib/state/budget/bar_changes_provider.dart` -- `userLedgerEditsProvider`, `barChangesProvider`, `mergePendingBarChanges`. `lib/state/transactions/transactions_provider.dart:222` -- `approve` marks the user edit.
- `lib/ui/screens/inbox/inbox_screen.dart:76` -- `_approve`; `lib/ui/widgets/review_card.dart:43` -- `ReviewCard.approveKey(id)`.
- `lib/ui/theme/app_tokens.dart:85-94` -- the `AppMotion` damage tokens; add `damageImportSettle`. `test/ui/theme/app_tokens_test.dart` -- extend it if it enumerates the tokens.
- Tests to reuse:
  - `test/support/damage_harness.dart` -- `DamageScope` outside `BudgetManeApp`. Add a fake `SmsImportNotifier` override (`build` returns `const SmsImportState()`, plus a `setDraining(bool)` method), so harness tests can drive the hold without channels.
  - `test/ui/animation/damage_queue_test.dart:212-365` -- the "through BudgetManeApp" group (a DB with a Food budget, haptics, `onBar`, `takeAnnouncements`).
  - `test/ui/screens/sms_import_feedback_test.dart:40-112` and `test/state/sms/sms_drain_test.dart:45-160` -- the `_swiggy`/`_hdfc` fixtures, `FakeSmsChannel.addPending`, `tickController`, `fakeSmsChannelOverrides`, `applyRegistry`, `settingsProvider.adopt`. Also `test/support/lifecycle.dart` (`pauseAndResume`).

## Tasks & Acceptance

**Execution:**
- [x] `lib/ui/theme/app_tokens.dart` -- add `AppMotion.damageImportSettle = Duration(milliseconds: 150)` with a doc comment -- the settle window after a drain.
- [x] `lib/ui/animation/damage_queue.dart` -- the hold and the settle controller as in Boundaries; update the class docs -- combo rules for a drain.
- [x] `test/support/damage_harness.dart` -- the fake `SmsImportNotifier` override and a `setDraining` helper -- harness tests of the hold.
- [x] `test/ui/animation/damage_queue_test.dart` -- harness tests:
  - a scan drop pushed while draining does not start; two more merge; after draining is false and settle passes, one play with 3 hits;
  - a user drop while draining starts at once;
  - a playing bar still retargets while draining;
  - with reduced motion the merged total shows once.
- [x] `test/ui/screens/sms_health_bar_integration_test.dart` (new) -- the `BudgetManeApp` scenarios of the matrix: a live tick drain, a resume drain (3, combo spacing), the drain of 7 (5 numbers), off-tab, the review row, Approve on Inbox (one announcement, then the hit on Home), Edit → Save approve, and the user add during a drain.

**Acceptance Criteria:**
- Given a drain (on app resume, or live while the app is open) that auto-adds counted debits to a budgeted category, when Home renders, then the bar plays the damage hits per UX-DR8 (250 ms combo spacing, a 5-hit cap, one trail), and no TalkBack announcement carries the bar's value.
- Given a review item, when the user approves it, then TalkBack announces the bar's new value exactly once, and its bar plays the hit when Home shows.
- Given `flutter analyze` and `flutter test`, when they run, then there are zero issues and every test passes.

## Spec Change Log

## Review Triage Log

### 2026-10-22 — Review pass
- verdicts: 23 findings — high 0, medium 0, low 13, false 9, maybe-false 1
- findings:
  - `low` `reject` (blind 1) A bar already playing when a drain starts still retargets once per import. The spec leaves retargets unheld on purpose. It needs a play running at the moment a drain starts (about 1.5 s of play), and holding it needs pending-on-playing bookkeeping plus a `pendingChanged` on play end.
  - `low` `reject` (blind 2) The hold has no upper bound if a channel call never returns. The platform channel always answers or throws (3.10 triage, blind 5); a long drain holding until it ends is the intended merge.
  - `low` `reject` (blind 3) Scan drops pending from before the drain are also held mid-drain. They play right after the drain and merge with it, which is harmless; separating them needs per-drop provenance.
  - `low` `patch` (blind 4) The off-tab test checks only the first gap, loosely. Fixed: both gaps in the combo window, and no bar announcement.
  - `low` `patch` (blind 5) The drain-of-7 test skips silence, spacing and haptic kind. Fixed: announcements cleared and checked, five medium haptics, gaps checked.
  - `low` `reject` (blind 6) Approve failure and reduced motion have no app-level test. The approve-failure snackbar is covered in `inbox_screen_test.dart:404`, and a failed write changes no ledger row, so no bar change can follow. Reduced motion is covered by the harness test with the same queue code.
  - `low` `patch` (blind 7) Settle and combo timings are hard-coded in tests. Fixed: derived from `AppMotion.damageImportSettle` and `AppMotion.damageComboGap`.
  - `low` `patch` (blind 8) There is no test for a scope mounting mid-drain, or for dispose during the settle. Grouped with verification-gap 1 and fixed for the mount case. The dispose case is rejected: `dispose` disposes `_settle`, and its status listener checks `mounted` through `_scheduleSoon`/`_schedule`.
  - `false` `reject` (blind 9) The new token isn't pinned in `app_tokens_test.dart`. That test pins no damage token at all, so `damageImportSettle` follows the existing pattern.
  - `false` `reject` (blind 10) The code uses `listenManual` in `initState` where the Code Map says `build`, and the tasks are unchecked. `listenManual` with `fireImmediately` is the correct way to seed a scope mounted mid-drain; the task boxes are bookkeeping, ticked at finalize. The fix would edit this spec.
  - `low` `reject` (blind 11) The announcement predicates are inconsistent across tests. This is cosmetic; both forms check the bar sentence.
  - `low` `reject` (edge 1) The same as blind 1.
  - `maybe-false` `reject` (edge 2) The drain's last batch may land more than 150 ms after `draining` turns false. Settling it needs on-device timing. If true, the result is only a late single-hit retarget (low), as the Design Notes accept.
  - `low` `patch` (verification-gap 1) The `fireImmediately` seed is untested. Fixed: a harness test mounts the scope with draining already true.
  - `low` `reject` (intent 1) Reduced motion is checked only in the harness. The same as blind 6.
  - `false` `reject` (intent 2) Cold launch is excluded. The AC names resume and live drains, and UX-DR8 says a cold start renders without animation.
  - `low` `reject` (intent 3) The settle rests on a timing assumption. The same as edge 2.
  - `low` `reject` (intent 4) No app test has a scan hit and a user hit competing on one bar. The harness covers the merge ("a held scan drop merged with a user drop starts at once") through the same queue code.
  - `false` `reject` (intent 5) The Approve announcement fires on the Inbox, apart from the hit. Story 2.11 announces whether or not the bar is visible; AC2 asks for both, and both happen.
  - `false` `reject` (intent 6) Silence is checked as "no bar announcement". The import result announcement is required by UX-DR41, so a literal zero-announcement check would contradict it.
  - `false` `reject` (intent 7) The Integration rule is overridden. AC2 and UX-DR41 make Approve announce (Design Notes).
  - `false` `reject` (intent 8) The named shared files are untouched. The epic lists them as merge hot spots; no change there was needed.
  - `false` `reject` (intent 9) The diff adds a file under `BudgetBmad/`. This spec is written by the BMAD build workflow, which AGENTS.md allows.

## Design Notes

- **Approve announces even though the integration rule says "silent":** the epics' integration-story rule says imports "stay silent for TalkBack". Story 3.11's AC and UX-DR41 ("announces … after a user-initiated change") make Approve announce. Silence applies to captured imports only.
- **Why a settle window:** the drain flips `draining` false after its last write, but the drift watch stream re-emits asynchronously. The last import's batch can land just after the flag drops. 150 ms covers that, and a late batch past the window only plays as a separate retarget (the 2.11 behaviour), which is harmless.
- **Cold start:** imports from the start drain that land before the first snapshot are the baseline and never animate (UX-DR8 "cold start renders without animation"). Ones landing after it animate as a resume drain would. The AC covers resume and live drains only.

## Verification

**Commands:**
- `flutter --version` -- expected: 3.47.7 (put `C:\Users\abhin\flutter\bin\cache\dart-sdk\bin` first on PATH)
- `flutter analyze` -- expected: No issues found
- `flutter test` -- expected: all pass

## Auto Run Result

Status: done

**Summary:** SMS imports and Approve now hit the health bars as UX-DR8 asks. Story 2.11 already tagged imports as silent and Approve as a user edit, so the main code change is a hold in the damage queue:
- While an SMS drain runs, and for `AppMotion.damageImportSettle` (150 ms) after it ends, bars whose pending drop is scan-only do not start.
- The drain's per-message drops merge into one combo per bar (hits 250 ms apart, at most 5, one trail) and play when the hold lifts.
- User-made drops and retargets of bars already playing are never held.
- Approve announces the bar's new value once; imports stay silent.

**Files changed:**
- `lib/ui/animation/damage_queue.dart` -- the drain hold, the settle controller and the `draining` listen (seeded on mount).
- `lib/ui/theme/app_tokens.dart` -- the `AppMotion.damageImportSettle` token.
- `test/support/damage_harness.dart` -- `FakeSmsImport` (with an initial draining value) and `setDraining`.
- `test/ui/animation/damage_queue_test.dart` -- 8 harness tests of the hold.
- `test/ui/screens/sms_health_bar_integration_test.dart` -- 8 end-to-end tests through `BudgetManeApp` with the real drain.

**Review findings:** 23 in total.
- 5 low patched, all test-only:
  - the mid-drain mount test (`fireImmediately`);
  - stronger off-tab assertions;
  - stronger drain-of-7 assertions;
  - timings taken from tokens (two findings).
- 0 deferred.
- 18 rejected; the reason for each is in the Review Triage Log:
  - a playing bar still retargets during a drain (by design);
  - the hold has no time cap;
  - scan drops from before the drain are held too;
  - a late batch arrives after the settle (maybe-false, low);
  - and the rest are false or duplicates.

**Follow-up review recommended:** false (patched: high 0, medium 0, low 5).

**Verification:** Flutter 3.47.7.
- `flutter analyze`: No issues found.
- `flutter test`: all 1427 pass.
- Mutation checks: forcing the hold off fails the combo integration tests, and `fireImmediately: false` fails the mid-drain mount test.

**Residual risks:**
- The 150 ms settle window has not been checked on a device. If the drain's last batch lands after it, that import plays as a separate retarget.
- A bar already playing when a drain starts retargets once per import.
- Device check, still to do: on an Android 13+ device, send several bank SMS while Home is open and confirm they play as one combo.
