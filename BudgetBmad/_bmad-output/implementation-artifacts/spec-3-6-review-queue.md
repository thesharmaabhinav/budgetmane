---
title: 'Story 3.6: Review queue'
type: 'feature'
created: '2026-10-22'
status: 'done'
baseline_commit: '68ed9a0cc515c0c28cc02a7ca830597861f8f7d2'
baseline_revision: '68ed9a0cc515c0c28cc02a7ca830597861f8f7d2'
review_loop_iteration: 0
followup_review_recommended: false
context:
  - '{project-root}/_bmad-output/implementation-artifacts/epic-3-context.md'
warnings: ['oversized']
deferred: []
---

<intent-contract>

## Intent

**Problem:** Pasted (and, later, captured) SMS rows sit in the Inbox as plain ledger rows. The user can't approve or ignore them, nothing badges the queue, and deleting an imported row hard-deletes it, which breaks AD-9's tombstone rule.

**Approach:**
- **Data:** add status writes and a review count to `TransactionRepository`. Make `delete` a tombstone for imported rows, and let `updateManual` approve.
- **State:** add `approve`, `ignore` and `restoreStatus` to `TransactionsNotifier`, a derived confidence hint per review row, and a review-count stream.
- **UI:** add a `ReviewCard` with a two-action swipe reveal, the Inbox badge, Home's `reviewPrompt` slot, and the raw SMS plus imported-row delete in the Transaction sheet.

Build Story 3.6 as written in `epic-3-import-from-bank-sms.md`; the spine (AD-9) wins on conflict.

## Boundaries & Constraints

**Always:**
- **Confidence is derived, never stored** (AD-2; no schema change).
  - `enum ConfidenceHint { high, low }` lives in `lib/domain/parsing/model/confidence_hint.dart`.
  - `ConfidenceHint reviewConfidence(Transaction t, List<Bank> registry)` lives in `lib/domain/parsing/rules/review_confidence.dart`. It re-runs `parseSms(t.senderKey, t.rawBody, registry)` and returns `high` when the confidence is ≥ `autoAddThreshold`. It returns `low` otherwise, including when `rawBody` is null or the parse returns null.
- **Repository** (`TransactionRepository`, the only writer):
  - `Future<Transaction> setStatus(String id, TransactionStatus status)` writes only `status` and returns the row as it was before. It throws a `DataError` when no row has `id`. It refuses `manual → anything else` on a non-imported row, by throwing a `DataError(StateError)`: manual rows have no review state.
  - `delete(id)` on a row with a non-null `sourceHash` sets `status = ignored` and keeps the row (the AD-9 tombstone). It still returns the row as it was before. Rows without a `sourceHash` are hard-deleted, as today.
  - `updateManual(..., {bool approve = false})`: with `approve`, it also writes `status = manual`. Every other preserved column is unchanged.
  - `Stream<int> watchReviewCount()` is a SQL `COUNT` of `status = review`.
- **Notifier** (`TransactionsNotifier`). Each method marks the edit as the user's before writing (`_markUserEdit`), so bar changes are announced.
  - `approve(id)` calls `setStatus(manual)`.
  - `ignore(id)` calls `setStatus(ignored)` and returns the prior `Transaction`.
  - `restoreStatus(Transaction before)` calls `setStatus(before.id, before.status)`.
  - `edit` passes `approve: original.status == TransactionStatus.review`, so Save on a review row anywhere approves it (UX-DR20).
- **State:**
  - `inboxProvider` now yields `List<ReviewItem>`, where `ReviewItem(TransactionListItem item, ConfidenceHint confidence)` is defined in `inbox_provider.dart` and uses `banks`.
  - `reviewCountProvider` is a `StreamProvider<int>` in `lib/state/sms/review_count_provider.dart`.
  - `Stream<int> watchReviewCount(WidgetRef ref)` in the same file is the tab's `badgeCount`.
- **ReviewCard** (`lib/ui/widgets/review_card.dart`) is a `surface-raised` card containing, in order:
  - a `review-chip` reading "Needs review" (text, never colour alone);
  - the merchant, the signed amount, and the date · category meta;
  - a confidence line: `high` reads "Confident match" and `low` reads "Check the details";
  - the raw SMS in a monospace (`fontFamily: 'monospace'`, the system font, so nothing is bundled) `surface-raised-2` block;
  - a `Wrap` with Approve (`PrimaryButton`), then Edit and Ignore (`SecondaryButton`), each at least 48dp.
  - TalkBack reads the summary as one node: "Needs review, spent ₹450 at Swiggy".
  - The buttons stay separate nodes.
- **Swipe:** `SwipeReveal` is generalised to a list of one or two `SwipeRevealAction(label, icon, onTap, key, background, foreground)`.
  - The existing Delete callers pass one action with the current `hpDebt`/`onEmber` colours, and their behaviour is unchanged.
  - The review card reveals Approve (`ember`/`onEmber`) and Ignore (`surface-raised-2`/`ink-primary`).
  - Release never acts.
- **Inbox:**
  - Each review row is a `ReviewCard` in a `SwipeReveal`, newest first.
  - **Approve:** `HapticFeedback.lightImpact()` fires after a successful approve, and the card leaves through the stream.
  - **Edit:** opens `showTransactionSheet(editing:)`.
  - **Ignore:** the card leaves and an "Ignored." snackbar shows Undo for 8 s (`persist` under accessible navigation). Undo calls `restoreStatus`.
  - A failure shows a localized snackbar.
  - Taps are ignored while that row's write is in flight.
- **Transaction sheet:**
  - When `rawBody != null`, it shows an "Original SMS" label and the same monospace block above Save. The widget is shared as `RawSmsBlock` in `lib/ui/widgets/raw_sms_block.dart`.
  - Delete is offered for manual rows and for imported rows that are not already `ignored`.
  - **Delete snackbar:** `showDeletedSnackbar` shows "Ignored. It won't come back." for 4 s, with no Undo, when the returned transaction has a `sourceHash`. A manual row keeps "Deleted." with Undo.
- **Badge and Home prompt:**
  - **Badge:** `registerInbox` sets `badgeCount: watchReviewCount`. The existing `NavPill` rules (hidden at 0, "99+" above 99, `appNavBadgeSemantics`) are reused.
  - **Prompt slot:** `registerInbox` also fills `HomeSlot.reviewPrompt` with `ReviewPrompt` (`lib/ui/screens/home/review_prompt.dart`).
  - **Prompt layout:** a `surface-raised` card reading `smsReviewPrompt(count)` ("1 message needs a look." / "3 messages need a look.") followed by "Review ›". Tapping it calls `ShellNavigation.maybeOf(context)?.selectTab(TabId.inbox)`.
  - **Prompt visibility:** it renders nothing at 0, while loading, or on error.
  - **Accessibility:** it is one button node.
- **l10n:** new `sms*` keys with descriptions; plurals are ARB plurals; run `flutter gen-l10n`. There are no string literals in `ui/`.
- **UI definition of done:** UX-DR36/38/40/42/43/44/46/47. Layout works at 2.0 text scale.

**Never:**
- a schema change or a stored confidence;
- capture, drain, pull-to-refresh or the import progress bar (Story 3.9);
- the Senders screen (Story 3.7);
- a swipe Ignore on ordinary ledger rows (UX-DR34's row half is not in this story's ACs);
- hard-deleting a row with a `sourceHash`;
- parsing in `ui/`.

## I/O & Edge-Case Matrix

| Scenario | Input / State | Expected |
|---|---|---|
| Approve | review row | status `manual`; leaves the Inbox; counted in totals; light haptic |
| Edit + Save on a review row | change the merchant | edits stored and status `manual` |
| Edit + Save on an auto/manual row | — | status unchanged (as today) |
| Ignore, then Undo | review row | `ignored` (findable under All transactions → Ignored); Undo → `review`, back in the Inbox |
| Delete an imported row in the sheet | any status but ignored, `sourceHash` set | row kept as `ignored`; "Ignored. It won't come back."; a re-paste reports "Already imported." |
| Delete a manual row | — | hard delete, "Deleted." with Undo (unchanged) |
| Ignored imported row in the sheet | — | no Delete button; raw SMS shown |
| setStatus, unknown id | — | `DataError`, nothing written |
| Confidence | bank-format body with merchant, last4 and ref / generic body | `high` / `low`; null `rawBody` → `low` |
| Badge | 0 / 3 / 120 review rows | none / "3" with "Inbox, 3 messages need review" / "99+" |
| Home prompt | 0 / 1 / 3 | hidden / "1 message needs a look." / "3 messages need a look."; tap → Inbox tab |
| Empty Inbox | — | "All clear." and Paste SMS |
| Swipe review card | drag past half, release | Approve and Ignore revealed; status unchanged until one is tapped |

</intent-contract>

## Code Map

- `lib/data/repositories/transaction_repository.dart`:
  - `delete` (~L300) becomes the tombstone;
  - `updateManual` (~L255) gains `approve`;
  - add `setStatus` and `watchReviewCount` next to `watchReview` (L52);
  - reuse `_rowById`, `_toModel` and `_guard`.
- `lib/state/transactions/transactions_provider.dart`:
  - `TransactionsNotifier.edit` (~L150), `delete` and `restore` (~L220);
  - `_markUserEdit` (L233) feeds `userLedgerEditsProvider` (`lib/state/budget/bar_changes_provider.dart:14`), so Approve announces the bar.
- `lib/state/sms/inbox_provider.dart` -- change it to `ReviewItem`s. `lib/domain/parsing/model/banks.dart` holds `banks`; `lib/domain/parsing/rules/parse_sms.dart` holds `autoAddThreshold` (L15) and `parseSms`.
- `lib/ui/screens/inbox/inbox_screen.dart`:
  - swap `TransactionTile` for `SwipeReveal(ReviewCard)`;
  - the transparent `Scaffold` already hosts snackbars;
  - `_edit` already handles `TransactionDeleted`.
- `lib/ui/screens/inbox/register_inbox.dart` -- add `badgeCount` and the `reviewPrompt` slot registration.
- `lib/ui/shell/shell_entries.dart:35` holds `badgeCount`. `lib/ui/shell/nav_pill.dart` already renders the badge, 99+ and semantics (`appNavBadgeSemantics` in the ARB at L19). `app_shell.dart:59` calls `badgeCount` once in `initState`.
- `lib/ui/shell/shell_navigation.dart` -- `ShellNavigation.maybeOf(context)?.selectTab(TabId.inbox)`.
- `lib/ui/screens/home/home_screen.dart` renders the slots in enum order. `health_card.dart:55-70` is the `surface-raised` card styling to copy.
- `lib/ui/widgets/swipe_reveal.dart` -- generalise `_RevealedAction` to N actions. Its callers are `lib/ui/screens/home/recent_slot.dart:128` and `lib/ui/screens/all_transactions/all_transactions_screen.dart:134`.
- `lib/ui/widgets/transaction_row.dart` -- `formatMoney`, `ledgerAmountDebit/Credit`, `ledgerRowMeta` and `ledgerRowSemantics` to reuse; the needs-rate chip styling (`reviewSoft`/`review`) is the `review-chip` look.
- `lib/ui/screens/transaction_sheet/transaction_sheet.dart`:
  - `canDelete` (~L300);
  - add the raw SMS block before the failure messages;
  - `deleted_snackbar.dart:30` `showDeletedSnackbar`, which handles the imported branch;
  - `showLedgerFailureSnackbar` for failures.
- `lib/ui/screens/all_transactions/all_transactions_screen.dart` -- the Ignored filter already exists (`LedgerStatusFilter.ignored`).
- `lib/ui/widgets/buttons/primary_button.dart` and `secondary_button.dart`; `lib/ui/theme/app_typography.dart` (Nunito only, so add a `raw` style with `fontFamily: 'monospace'`).
- Tests to extend or copy:
  - `test/data/repositories/transaction_import_test.dart` and the repository tests;
  - `test/ui/screens/inbox_screen_test.dart` (its rows change to cards);
  - `test/ui/screens/transaction_sheet_test.dart`;
  - `test/ui/shell/nav_pill_test.dart` and `app_shell_test.dart`;
  - `test/ui/screens/home_screen_test.dart:28` (skips `reviewPrompt`);
  - `test/ui/screens/home_recent_test.dart` and `all_transactions_screen_test.dart` (the swipe API change).

## Tasks & Acceptance

**Execution:**
- [x] `lib/domain/parsing/model/confidence_hint.dart` and `lib/domain/parsing/rules/review_confidence.dart`, with a unit test.
- [x] `lib/data/repositories/transaction_repository.dart`: `setStatus`, `watchReviewCount`, the tombstone `delete` and `updateManual(approve:)`, with repository tests for each matrix row at that layer.
- [x] `lib/state/transactions/transactions_provider.dart`: `approve`, `ignore`, `restoreStatus` and `edit` approving review rows, with notifier tests (including that totals count a row after approve).
- [x] `lib/state/sms/inbox_provider.dart` (`ReviewItem`) and `lib/state/sms/review_count_provider.dart`.
- [x] `lib/ui/theme/app_typography.dart` (`raw`), `lib/ui/widgets/raw_sms_block.dart` and `lib/ui/widgets/review_card.dart`.
- [x] `lib/ui/widgets/swipe_reveal.dart` (multi-action) and its two callers.
- [x] `lib/ui/screens/inbox/inbox_screen.dart` and `register_inbox.dart`; `lib/ui/screens/home/review_prompt.dart`.
- [x] `lib/ui/screens/transaction_sheet/transaction_sheet.dart` and `deleted_snackbar.dart`.
- [x] `lib/l10n/app_en.arb` and the regenerated `lib/l10n/app_localizations*.dart`.
- [x] Widget tests:
  - the review card renders every field, and its buttons are each ≥ 48dp;
  - Approve → status `manual`, the card gone, a haptic call recorded (mock `SystemChannels.platform` `HapticFeedback.vibrate`);
  - Edit → Save approves;
  - Ignore → snackbar → Undo restores it;
  - the ignored row shows under the All transactions Ignored filter;
  - deleting an imported row from the sheet gives `ignored` and the "won't come back" snackbar;
  - the badge count and its TalkBack label;
  - Home prompt plurals and the tap selecting Inbox;
  - the empty state;
  - the swipe reveals Approve and Ignore and changes nothing on release;
  - 2.0 text scale for the card and the prompt.

**Acceptance Criteria:**
- Given the full test suite, when it runs, then every matrix row is covered and passes, including the updated existing swipe and shell tests.
- Given `flutter analyze`, when it runs, then it reports no issues.

## Spec Change Log

## Review Triage Log

### 2026-10-22 — Review pass
- verdicts: 42 findings — high 0, medium 0, low 33, false 9, maybe-false 0
- findings:
  - `low` `patch` (verification-gap 1) The Approve and Ignore failure snackbars and a failed Ignore Undo have no test. Fixed: Inbox tests use `failTransactionUpdates` for each.
  - `low` `reject` (verification-gap 2) The in-flight `_busy` guard is untested. A double tap inside one local write is rare, and testing it needs new fake-repository plumbing in the Inbox harness.
  - `low` `patch` (verification-gap 3) `persist` under accessible navigation is untested. Fixed: an assertion on the "Ignored." `SnackBar` under an accessible-navigation `MediaQuery`.
  - `low` `reject` (verification-gap other a) `ReviewCard`'s doc says null callbacks are passed while a write is in flight. This is the same defect as blind 5, which is patched in the doc.
  - `low` `reject` (verification-gap other b) The swipe colours are untested. This was already untested before the change, and the callers pass the old tokens unchanged.
  - `low` `reject` (edge 1) `setStatus` doesn't check the prior status. Only the Inbox calls it, on review rows; a compare-and-set would add parameters to guard a race nobody has shown.
  - `low` `reject` (edge 2) A stale card can be tapped between `_busy` clearing and the stream emitting. The window is one local drift emission, and the user did tap that action; fixing it needs a compare-and-set.
  - `low` `patch` (edge 3) A haptic failure is reported as an approve failure. Fixed: the haptic now fires after the approve's try.
  - `low` `patch` (edge 4) The buttons look enabled while a write is in flight, and the doc claims otherwise. Fixed: the `ReviewCard` doc now matches the code; the taps are still dropped by `_busy`.
  - `low` `reject` (edge 5) A late Undo overwrites a newer status. That needs a change elsewhere within the 8 s window; the fix is a compare-and-set.
  - `low` `patch` (edge 6) The badge stream is single-subscription, so a remounted listener fails. Fixed: the controller subscribes in `onListen` and closes in `onCancel`.
  - `low` `patch` (edge 7) The badge controller is never closed. Fixed differently: the subscription closes in `onCancel` and Riverpod closes it on dispose; the broadcast controller stays open on purpose, so a remounted listener can subscribe again.
  - `false` `reject` (edge 8) `canDelete` lets a non-manual row with a null `sourceHash` be hard-deleted. `importSms` always sets `sourceHash` on `sms` and `paste` rows, so no such row exists.
  - `false` `reject` (edge 9) `ReviewPrompt` with no `ShellNavigation`. The prompt is only registered as a Home slot, and Home always sits inside the `AppShell` that provides it.
  - `low` `reject` (intent 1) Approve's effect on Home totals and bars is checked only at the provider layer. `periodTotalsProvider` after approve and `_markUserEdit` are tested, and the UI reads the same stream.
  - `low` `reject` (intent 2a) There is no swipe Ignore on ledger rows. The story's ACs cover only the review card's swipe; UX-DR34's row half belongs to another story.
  - `false` `reject` (intent 2b) There is no swipe hint in the Inbox. UX-DR34 asks for a hint on the first swipeable list a user sees, and Home's recent list already shows it.
  - `low` `reject` (intent 3a) Delete is now offered on `auto` imports from every surface. This is UX-DR20's rule (Delete on an imported row sets ignored); the tombstone is tested at the repository for every status.
  - `false` `reject` (intent 3b) `canDelete` and the repository use different signals. `origin != manual` is equivalent to a non-null `sourceHash` for every row `importSms` writes.
  - `low` `patch` (intent 4) "Ignored. It won't come back." auto-dismisses under TalkBack (UX-DR37). Fixed: `persist` under accessible navigation.
  - `low` `reject` (intent 5) The confidence hint can drift from the confidence at import time. This is a documented design choice (AD-2; Design Notes).
  - `false` `reject` (intent 7) The `epic-3-context.md` rewrite. The workflow's step 1 regenerated the stale cache with compile-epic-context; the source planning files are unchanged and stay authoritative.
  - `low` `reject` (intent R3) `sprint-status.yaml` and the spec checkboxes weren't updated. The fix edits BMAD tracking and spec files, not code; sprint status is synced outside this run.
  - `low` `reject` (blind 1) An ignored row can't be restored after Undo expires. The AC only requires that it stays findable; a restore action is new surface.
  - `false` `reject` (blind 2) Edit → Delete on a review row has no Undo while Ignore does. UX-DR20 specifies "Ignored. It won't come back." for a deleted import.
  - `low` `reject` (blind 3) Status writes aren't compare-and-set, and `edit` approves from a snapshot. This is the same race as edge 1 and 5, with the same reason.
  - `low` `patch` (blind 4) A haptic failure is reported as an approve failure. Same fix as edge 3.
  - `low` `patch` (blind 5) The in-flight guard is invisible and the doc doesn't match. Same fix as edge 4.
  - `low` `reject` (blind 6a) After a read error the badge keeps its last count while Home hides. It needs a failing local count query, and Home and the badge agree again on the next emission.
  - `low` `patch` (blind 6b) The badge controller is never closed. Same fix as edge 7.
  - `low` `reject` (blind 7a) Confidence is re-parsed on every emission. The review queue is small and `parseSms` is a bounded regex pass (bodies are capped at 4000 characters); caching adds state.
  - `low` `reject` (blind 7b) `banks` is a global rather than a provider. This matches `PasteSmsCommand`; the registry is compiled-in data.
  - `low` `reject` (blind 8) The TalkBack summary omits the date and category. It matches `TransactionTile`'s row sentence; the doc that claimed otherwise is fixed (blind 5).
  - `low` `reject` (blind 9) Focus isn't moved when a card leaves. Flutter moves accessibility focus off removed nodes, and managing it would add complexity.
  - `false` `reject` (blind 10) Edit → Save approves silently. UX-DR20 specifies "Save on a review row also approves".
  - `low` `reject` (blind 11) The raw SMS can't be copied. No AC asks for it, and it would add new surface.
  - `false` `reject` (blind 12a) The raw block and imported Delete have no sheet test. `inbox_screen_test` opens the real sheet and asserts the raw SMS, Delete, the tombstone and the snackbar.
  - `low` `reject` (blind 12b) The listed coverage gaps. The failure snackbars and `persist` are patched (verification-gap 1 and 3); the double tap is rejected (verification-gap 2); the 2.0-scale card test exists.
  - `low` `reject` (blind 13) The spec's checkboxes and metadata lag. The fix edits this build's spec.
  - `false` `reject` (blind 14) The epic context dropped facts. It was regenerated by the workflow under compile-epic-context's "scope aggressively" rule; the dropped items live in the epic and spine files.
  - `low` `patch` (blind 15) Both confidence icons are grey. Fixed: the low hint's icon uses `review`.
  - `low` `reject` (blind 16) The `app_shell_test` probe moved to `xpHeader` and will collide later. It's test-only, and it will fail loudly when Epic 4 registers that slot.

## Design Notes

- **Confidence is re-derived** because the schema has no confidence column, and AD-2 favours recomputation over storage. The hint is advisory: if a later registry update changes a bank's formats, the hint follows the current parser.
- **`setStatus` returning the prior row** mirrors `delete` → `restore`. Ignore's Undo then restores exactly the prior status, without guessing `review`.
- **The tombstone lives in the repository**, so no caller can hard-delete an import by mistake. The UI tells the two delete results apart by `sourceHash`.

## Verification

**Commands:**
- `flutter --version` -- expected: 3.47.7 (put `C:\Users\abhin\flutter\bin\cache\dart-sdk\bin` first on PATH)
- `flutter gen-l10n` -- expected: no errors
- `flutter analyze` -- expected: No issues found
- `flutter test` -- expected: all pass

## Auto Run Result

Status: done

**Summary:** Built the Inbox review queue.
- **Review card:** each review row is a `ReviewCard` showing the merchant, amount, date and category, a confidence hint (worked out again from the raw SMS, never stored), the raw SMS in monospace, and Approve, Edit and Ignore.
- **Actions:**
  - Approve makes the row `manual` and fires a light haptic.
  - Ignore makes it `ignored`, with an 8 s Undo.
  - Edit → Save approves.
  - A swipe reveals Approve and Ignore and never acts on release.
- **Tombstone:** deleting an imported row from the sheet keeps it as `ignored` (AD-9) and shows "Ignored. It won't come back."
- **Badge and prompt:** the Inbox tab has a review-count badge, and Home's `reviewPrompt` slot reads "N messages need a look. Review ›", which opens the Inbox.
- **Sheet:** the Transaction sheet shows the original SMS for imported rows.

**Files changed:**
- Domain: `lib/domain/parsing/model/confidence_hint.dart` and `lib/domain/parsing/rules/review_confidence.dart` (new).
- Data: `lib/data/repositories/transaction_repository.dart` -- `setStatus`, `watchReviewCount`, the tombstone `delete` and `updateManual(approve:)`.
- State:
  - `lib/state/transactions/transactions_provider.dart` -- `approve`, `ignore` and `restoreStatus`; `edit` approves review rows.
  - `lib/state/sms/inbox_provider.dart` -- `ReviewItem`s.
  - `lib/state/sms/review_count_provider.dart` (new) -- the count provider and the badge stream.
- UI:
  - `lib/ui/widgets/review_card.dart` and `raw_sms_block.dart` (new); `lib/ui/theme/app_typography.dart` -- `raw` monospace.
  - `lib/ui/widgets/swipe_reveal.dart` -- now takes one or two actions; `recent_slot.dart` and `all_transactions_screen.dart` are migrated to it.
  - `lib/ui/screens/inbox/inbox_screen.dart` and `register_inbox.dart` -- the cards, the badge and the Home prompt registration; `lib/ui/screens/home/review_prompt.dart` (new).
  - `lib/ui/screens/transaction_sheet/transaction_sheet.dart` and `deleted_snackbar.dart` -- the raw SMS, Delete on imported rows, and the tombstone snackbar.
- l10n: `lib/l10n/app_en.arb` and the regenerated `app_localizations*.dart`.
- Tests:
  - New: `test/domain/parsing/review_confidence_test.dart`.
  - Extended: the repository and notifier tests.
  - Rewritten: `test/ui/screens/inbox_screen_test.dart`.
  - Adjusted: the bar-changes, home-recent, paste-sheet, app-shell, paste-command and typography tests.

**Review findings:** 42 findings, 1 pass (high 0, medium 0, low 33, false 9).
- **Patched:** 11 rows, all low, covering 6 distinct fixes:
  - the failure-snackbar and `persist` tests;
  - the haptic now fires outside the approve's try;
  - the `ReviewCard` doc;
  - the low-confidence icon in `review`;
  - `persist` on the import-delete snackbar;
  - a broadcast badge stream with `onListen`/`onCancel`.
- **Deferred:** none.
- **Rejected:** 31, each with its reason in the triage log. The main ones:
  - compare-and-set status writes (a race with no demonstrated path; it would add complexity);
  - the double-tap test (needs new fake-repository plumbing);
  - ledger-row swipe Ignore (outside this story's ACs);
  - confidence drift (a documented AD-2 design choice);
  - the epic-context rewrite (the workflow regenerated a stale cache);
  - the spec and sprint-status bookkeeping (edits to tracking files).
  - The 9 false findings each have a refutation.

**Follow-up review recommended:** false. Patched by verdict: high 0, medium 0, low 11.

**Verification:**
- Flutter 3.47.7.
- `flutter gen-l10n`: clean.
- `flutter analyze`: no issues.
- `flutter test`: 1259 pass.
- Every matrix row is covered by a passing test.

**Residual risks:**
- **Confidence hint:** it follows the current parser and can drift from the confidence at import time.
- **Status writes:** Undo and Ignore are not compare-and-set, so a late Undo can overwrite a status changed elsewhere within 8 s.
- **Ignored rows:** they can't be restored after the Undo window; the AC only requires them to be findable.
- **Imported ledger rows:** they get no swipe Ignore yet (UX-DR34's row half).
- **Sprint status:** `sprint-status.yaml` still lists `3-6-review-queue: backlog`; sync it with the sprint workflow.
