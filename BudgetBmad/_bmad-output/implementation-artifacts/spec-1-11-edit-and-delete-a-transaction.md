---
title: 'Story 1.11: Edit and delete a transaction'
type: 'feature'
created: '2026-10-18'
status: 'done'
route: 'dispatch'
baseline_commit: '29967767ee7f52a1482d364f839d175d3cdca8b7'
review_loop_iteration: 0
context:
  - '{project-root}/_bmad-output/implementation-artifacts/epic-1-context.md'
  - '{project-root}/_bmad-output/implementation-artifacts/spec-1-10-add-a-transaction.md'
---

<frozen-after-approval reason="human-owned intent — do not modify unless human renegotiates">

## Intent

**Problem:** A logged transaction can't be fixed or removed, so one typo stays in the ledger forever.

**Approach:**
- Tapping a transaction row opens the Transaction sheet prefilled; Save edits it with the same validation as adding.
- The sheet gets a Delete button for manual rows; deleting closes the sheet and shows a "Deleted." snackbar with Undo that restores the row exactly.
- Swiping a row reveals a labeled Delete button that does the same; the first time a swipeable list shows, a one-time hint teaches the swipe.

**Decisions (human, 2026-10-18):**
1. Keep the full spec (about 2,500 tokens): edit, delete with Undo, swipe and hint share the sheet, row and repository.
2. Swipe hint: the first recent row slides partly open and back once (about 600ms, skipped when animations are disabled) and a `meta` line `ledgerSwipeHint` "Swipe a row left to delete it." shows under the "RECENT" header for that mount.

## Boundaries & Constraints

**Always:**
- Edit updates only `direction`, `amount`, `converted`, `merchant` (trimmed), `categoryId` and `occurredAt`, through the `Transaction` constructor's rules; `id`, `createdAt`, `origin`, `status`, `sourceHash`, `rawBody`, `sender`, `senderKey` are never written by an edit.
- Edit runs the same validation as add (shared code, not a copy) and shows the same inline messages; the sheet stays open and nothing is written on refusal.
- Edit date: an unchanged local day keeps the stored `occurredAt`; a different day uses `occurredAtFor` like add.
- Delete removes the row and returns the full `Transaction`; Undo re-inserts it unchanged (same `id`, `createdAt`, every field).
- The Undo snackbar: copy `ledgerDeleted` "Deleted.", action `ledgerUndo` "Undo", 8s, floating above the nav pill, and it does not auto-dismiss while TalkBack is on (`MediaQuery.accessibleNavigationOf`). A second delete queues its own snackbar through `ScaffoldMessenger`.
- A swipe (end-to-start) only reveals a labeled Delete button (icon and text, ≥48dp) and snaps open or closed on release; nothing is deleted until that button is tapped. Tapping an open row closes it. The row also exposes a `Semantics` custom action "Delete".
- Delete (sheet and swipe) appears only on `origin = manual` rows; imported rows are Epic 3's.
- The swipe hint shows only when the list has at least one row and `swipeHintSeen` is false; showing it sets `swipeHintSeen = true` through `SettingsNotifier` → `SettingsRepository`, and it stays visible for that mount only.
- ARB keys prefixed `ledger*`; theme tokens, Phosphor icons, motion rules (press 100ms, interruptible), 200% text scale, tap-target guidelines.

**Never:**
- A schema change, a new dependency (no `flutter_slidable`), or `Dismissible` (it acts on release).
- A confirm dialog before delete; Undo replaces it.
- "See all", status chips or All transactions (Story 1.12); Ignore or imported-row delete (Epic 3).
- Editing `lib/ui/shell/**`.

## I/O & Edge-Case Matrix

| Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----------|--------------|---------------------------|----------------|
| Edit amount | ₹450 Swiggy → `500` | same id/createdAt, `Money(50000, INR)` | N/A |
| Edit invalid | merchant `"  "` | nothing written, sheet open | `ledgerMerchantEmpty` |
| Edit to foreign | `5` INR → `5` USD, rate `83` | converted `Money(41500, INR)` | empty rate → `ledgerConvertedInvalid` |
| Edit keeps date | date untouched | `occurredAt` unchanged | N/A |
| Edit gone row | row deleted elsewhere | sheet open | `ledgerSaveFailed` |
| Delete + Undo | delete then Undo within 8s | row back, identical | N/A |
| Two deletes | delete A, then B | two queued snackbars, each Undo restores its own row | N/A |
| Delete fails | drift throws | row stays | sheet: inline `ledgerDeleteFailed`; swipe: snackbar `ledgerDeleteFailed` |
| Undo fails | insert throws | row stays gone | snackbar `ledgerUndoFailed` |
| TalkBack on | `accessibleNavigation` true, 10s pass | snackbar still shown | N/A |

</frozen-after-approval>

## Code Map

- `lib/data/repositories/transaction_repository.dart` -- add `updateManual(id, {direction, amount, converted, merchant, categoryId, occurredAt})` (load existing row, build a `Transaction` with its immutable fields to validate, then `update(..)..where(id)` writing only the editable columns; zero rows → `DataError`), `delete(id)` → removed `Transaction` (in one `_db.transaction`), `restore(Transaction)` (insert via `_toCompanion`). Reuse `_guard`, `_toModel`.
- `lib/state/transactions/transactions_provider.dart` -- extract `add`'s parse/validate block into a private helper returning the validated pieces or throwing `TransactionInputError`; add `edit(original, …same params as add)`, `delete(id)`, `restore(t)`. `TransactionListItem` already carries the local wall clock for the sheet's initial date.
- `lib/state/settings/settings_provider.dart` -- add `markSwipeHintSeen()` via `_commit`.
- `lib/domain/settings/model/app_settings.dart` -- `swipeHintSeen` already exists; no change.
- `lib/ui/screens/transaction_sheet/transaction_sheet.dart` -- `showTransactionSheet(context, {TransactionListItem? editing})`; prefill controllers, direction, currency, converted (mode `charged`, text = converted amount formatted exactly from minor units), category, date; title `ledgerEditTitle` when editing; Delete via `SecondaryButton` under Save for manual rows. Pop with an outcome (saved / deleted(Transaction)).
- `lib/ui/widgets/transaction_row.dart` -- `TransactionTile` keeps its layout; add `onTap`. Swipe-reveal goes in a new `lib/ui/widgets/swipe_reveal.dart` (custom `GestureDetector` horizontal drag + `AnimatedSlide`/`Transform`, `AppMotion` tokens) so Story 1.12 reuses both.
- `lib/ui/screens/home/recent_slot.dart` -- wrap each tile in `SwipeReveal`, tap opens the edit sheet, own the hint; a shared `showDeletedSnackbar(context, ref, transaction)` helper in `lib/ui/screens/transaction_sheet/` (copy the floating margin from `categories_screen.dart:46-51`).
- `lib/ui/widgets/buttons/secondary_button.dart`, `sheets/app_sheet.dart`, `theme/app_tokens.dart` (`touchMin`, `AppMotion`), `app_colors.dart` (`hpDebt` for destructive) -- reuse.
- Tests: `test/support/test_database.dart`, `fixed_clock.dart`, `test/ui/shell/shell_harness.dart`; extend `test/data/repositories/transaction_repository_test.dart`, `test/state/transactions/transactions_provider_test.dart`, `test/ui/screens/transaction_sheet_test.dart`, `home_recent_test.dart`.

## Tasks & Acceptance

**Execution:**
- [x] `lib/data/repositories/transaction_repository.dart` -- `updateManual`, `delete`, `restore`.
- [x] `lib/state/transactions/transactions_provider.dart` -- shared validation; `edit`, `delete`, `restore`.
- [x] `lib/state/settings/settings_provider.dart` -- `markSwipeHintSeen`.
- [x] `lib/ui/screens/transaction_sheet/transaction_sheet.dart` (+ parts, + snackbar helper) -- edit mode, Delete, outcomes, inline `ledgerDeleteFailed`.
- [x] `lib/ui/widgets/swipe_reveal.dart`, `lib/ui/widgets/transaction_row.dart` -- reveal-only swipe and tap.
- [x] `lib/ui/screens/home/recent_slot.dart` -- tap to edit, swipe Delete, hint.
- [x] `lib/l10n/app_en.arb` -- `ledgerEditTitle`, `ledgerDelete`, `ledgerDeleted`, `ledgerUndo`, `ledgerDeleteFailed`, `ledgerUndoFailed`, `ledgerSwipeHint`; run `flutter gen-l10n`.
- [x] Tests covering the matrix (repository, notifier incl. immutable fields, settings) and the ACs (sheet, recent slot, snackbar timing with `accessibleNavigation`, swipe release, hint persistence across a reload).

**Acceptance Criteria:**
- Given a row on Home, when tapped, then the sheet opens titled "Edit transaction" with every field prefilled and no field autofocused (the keyboard stays closed).
- Given an edit is saved, when the stored row is read, then `createdAt`, `origin`, `id` and `status` are unchanged and Home shows the new values.
- Given a manual row in the sheet, when Delete is tapped, then the sheet closes, the row leaves Home, and a "Deleted." snackbar with Undo shows for 8s; Undo restores the identical row.
- Given a row, when swiped and released, then a labeled Delete button is revealed and the row still exists; tapping the button deletes with Undo.
- Given `swipeHintSeen` false and at least one row, when Home first shows, then the hint appears once and, after reloading settings from the database, it does not appear again.
- Given the edit sheet and Home with an open swipe, when checked with `androidTapTargetGuideline`, `labeledTapTargetGuideline` and a text scale of 2.0, then they pass with no overflow.
- Given `flutter analyze` and `flutter test`, when they run, then zero issues and all tests pass.

## Implementation Notes

- **Implemented by a subagent** and checked here against the diff: `flutter analyze` clean, `flutter test` passes 432 tests (387 before), `flutter gen-l10n` output up to date.
- **Choices the spec left open:**
  - `HomeScreen` wraps its body in a transparent `Scaffold` (`resizeToAvoidBottomInset: false`) so snackbars have a host on Home; `lib/ui/shell/**` is untouched.
  - Snackbar bottom margin is `AppSpacing.fabClearance` + gesture inset, not the `navClearance` margin of `categories_screen.dart`, so it never covers the add FAB.
  - In Flutter 3.47 an action snackbar never auto-dismisses by default and the timer no longer checks TalkBack, so `persist: MediaQuery.accessibleNavigationOf(context)` is set explicitly.
  - `showTransactionSheet` returns a sealed `TransactionSheetOutcome` (`TransactionSaved` / `TransactionDeleted(transaction)`); the caller shows the Undo snackbar via `showDeletedSnackbar` in `deleted_snackbar.dart`.
  - The converted prefill uses exact `moneyInputText` (no `double`). A converted amount in a previous default currency isn't prefilled; Save then asks for it, matching add.
  - An archived category on an edited row still shows as a selected chip.
  - `updateManual`/`delete` don't check `origin`; only the UI limits Delete to manual rows. An edit of an imported row keeps every import field (tested).
  - A failed `swipeHintSeen` save is ignored; the hint shows again next time.
  - New tokens `AppMotion.reveal` (200ms), `revealCurve`, `swipeHint` (600ms); `SecondaryButton` gains `foregroundColor`.
- **Review patches (triage #1–10):** an in-flight delete guard in `RecentSlot`; the hint peeks the first manual row; the archived chip is keyed on the edited row's category; the sheet's Delete label uses `debit` (4.64 light, 5.82 dark); the dead `count == 0` checks are gone; new tests cover a credit edit, an archived category, `moneyInputText` padding, a double delete and the hint with animations disabled. After the patches, `flutter analyze` is clean and `flutter test` passes 437 tests.

## Spec Change Log

## Review Triage Log

| # | Layer | Finding | Verdict | Route | Evidence |
|---|---|---|---|---|---|
| 1 | blind, edge | A double tap on the swiped Delete (or a repeated semantics action) deletes, then shows "Couldn't delete" | medium | patch | `RecentSlot._delete` has no guard and the button stays tappable during the 200ms close; the second `delete(id)` hits `_rowById` → `DataError`. Fix: a private in-flight id set, which also stops `_edit` opening a row whose delete is pending. |
| 2 | blind, edge | The hint peeks `items.first` even when it is imported | low | patch | Imported rows get no `SwipeReveal`, so nothing slides and the flag is still saved. Not reachable until Epic 3, but the fix (pick the first manual row) is a direct correction. |
| 3 | blind, edge | The archived chip vanishes after picking another category | low | patch | The filter uses `_categoryId`, which changes on tap. Fix: key on `editing.transaction.categoryId`. |
| 4 | verification-gap | No test covers editing a row in an archived category | medium | patch | Filed evidence: dropping the archived-chip spread fails no test. |
| 5 | blind | The sheet's Delete label is below 4.5:1 | medium | patch | Measured: `hpDebt` on `surfaceRaised2` is 4.46 light and 4.30 dark; `headline` at 17px bold isn't WCAG large text. `debit` gives 4.64 and 5.82. |
| 6 | verification-gap | Credit prefill is untested (Debit is also the add default) | medium | patch | Filed evidence: removing `_direction = t.direction` fails nothing, and an untouched save would flip a credit to a debit. |
| 7 | verification-gap, blind | `moneyInputText` zero-padding is untested | medium | patch | Filed evidence: removing `padLeft` turns ₹831.05 into 831.50 on an untouched save, and no test fails. |
| 8 | blind | `count == 0` checks in `updateManual`/`delete` are dead | low | patch | `_rowById` throws first inside the same transaction. Fix: delete the checks. |
| 9 | blind | The `TransactionInputError` doc comment is badly wrapped | low | patch | Visible in the diff. Fix: rewrap. |
| 10 | blind | The peek skip under disabled animations is untested | low | patch | The spec lists it as a known gap; a one-test fix. |
| 11 | blind | The repository and notifier don't enforce manual-only edit and delete | low | reject | No imported rows exist in Epic 1. Epic 3 specifies imported-row edit and delete (Save approves, Delete ignores) and owns those paths. |
| 12 | blind | Several rows can be open at once; scroll doesn't close them | low | reject | Neither the intent nor UX asks for single-open, and the fix adds cross-row coordination. |
| 13 | blind, edge | After a default-currency change, the old converted amount isn't prefilled and Save asks for it | low | reject | Rare (the default rarely changes), add's rule keeps converted in the current default, and the fix adds branches against that rule. |
| 14 | edge | Saving a now-default-currency entry clears its old converted amount | false | reject | The 1.10 rule: converted exists only when the currency differs from the default, and switching to the default clears it. |
| 15 | blind, edge | With TalkBack on, a persistent Undo snackbar holds the next one in the queue | false | reject | The AC requires both no auto-dismiss under TalkBack and queuing; the second shows once the first is dismissed. |
| 16 | blind | The Undo snackbar may move or vanish on a tab switch | maybe-false | reject | It depends on which registered Scaffold the root messenger shows on; if true it would only be low. Settle by switching tabs on a device with a snackbar up. |
| 17 | blind, edge | A sheet dismissed while its delete is in flight shows no Undo | low | reject | The delete takes milliseconds, and the fix adds a branch or blocks dismissal. |
| 18 | edge | The edited row's category id may be missing from `categoriesProvider` | false | reject | Categories are hard-deleted only when unreferenced (Story 1.9), so a stored row's category always exists. |
| 19 | edge | A Dart `Error` from a corrupt row escapes `on Exception` | low | reject | Only a corrupt DB holds such a row; Stories 1.9 and 1.10 rejected the same. |
| 20 | verification-gap, blind | Swipe RTL handling is untested | low | reject | Only `app_en.arb` ships, so no RTL locale reaches it. |
| 21 | edge | Imported rows can't be swiped or deleted | false | reject | The spec limits Delete to manual rows; imported rows belong to Epic 3. |
| 22 | blind | No tests for changing category, clearing converted via the sheet, or dismissing without writes | low | reject | The repository tests cover clearing converted and editable columns; the remaining cases add tests with no defect shown. |

## Design Notes

- **Update writes only editable columns** so immutability of `createdAt`/`origin` holds structurally, not by convention; the existing row is still loaded so the constructor validates the merged result.
- **Converted prefill in charged mode** avoids reconstructing a rate that was never stored (AD-4 stores only the converted `Money`).
- **No dependency for swipe:** a small reveal widget is cheaper than auditing a package for F-Droid, and `Dismissible` violates "never act on release".

## Verification

**Commands:**
- `flutter gen-l10n` -- expected: regenerates without errors.
- `flutter analyze` -- expected: "No issues found!"
- `flutter test` -- expected: all pass, including `test/architecture_test.dart`.
