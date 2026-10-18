---
title: 'Story 1.12: All transactions'
type: 'feature'
created: '2026-10-18'
status: 'done'
route: 'dispatch'
baseline_commit: '26a82ef8ca191dc47988b93ef6ae8ef969cc29e1'
review_loop_iteration: 0
context:
  - '{project-root}/_bmad-output/implementation-artifacts/epic-1-context.md'
  - '{project-root}/_bmad-output/implementation-artifacts/spec-1-11-edit-and-delete-a-transaction.md'
---

<frozen-after-approval reason="human-owned intent — do not modify unless human renegotiates">

## Intent

**Problem:** Home shows only the five latest rows, so older transactions can't be found, filtered or searched.

**Approach:**
- A "See all" link on Home's RECENT header pushes an All transactions screen: the whole ledger newest first, using `TransactionTile`.
- A status filter (All / Counted / Review / Ignored, default All) and a merchant search that narrows as the user types (trimmed, Unicode case-folded, "contains").
- An optional category argument limits the list to one category (for Insights later).
- A localized empty message when nothing matches.

**Decisions (human, 2026-10-18):**
1. Keep the full spec (about 2,400 tokens): filter, search, category argument and "See all" share one provider and one rule.
2. Rows act as on Home: tap opens the edit sheet; a manual row's swipe reveals Delete with the Undo snackbar. No swipe hint on this screen.
3. No add FAB on All transactions.
4. "See all" is hidden while the ledger is empty.

## Boundaries & Constraints

**Always:**
- Counted = `isCounted(t)` from a new `lib/domain/ledger/rules/counted.dart` (`status ∈ {auto, manual}`, AD-5); Review = `status == review`; Ignored = `status == ignored`.
- Filtering (status, query, category) is one pure rule in `domain/ledger/rules/`, tested with plain lists; the UI never filters itself (AD-1).
- Search: query trimmed; empty after trim → no narrowing; match = folded merchant contains folded query, where fold = `toUpperCase().toLowerCase()` then `ß`→`ss` (Dart's `toLowerCase` alone misses final sigma and ß).
- Order matches `watchRecent`: `occurredAt` desc, `createdAt` desc, `id` desc. The list is lazy (`ListView.builder`/slivers), stream-backed, so edits and deletes show at once.
- Filter chips: `Semantics(selected, inMutuallyExclusiveGroup)`, ≥48dp, wrap at 200% text scale; selected shown by border + bold, not color alone.
- ARB keys `ledger*`; theme tokens, Phosphor icons, `BackHeader`, motion rules, tap-target guidelines.

**Never:**
- A schema change, a new dependency, SQL `LIKE` search, or a persisted filter/query.
- Review chips on rows, Approve/Ignore, or imported-row actions (Epic 3); the Insights entry point (Epic 5).
- Editing `lib/ui/shell/**`.

## I/O & Edge-Case Matrix

| Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----------|--------------|---------------------------|----------------|
| Default | open from Home | All active, every status, newest first | N/A |
| Counted | rows auto, manual, review, ignored | auto + manual only | N/A |
| Review / Ignored | same rows | only that status | N/A |
| Search case | `"  swig "` vs `Swiggy` | matches | N/A |
| Search fold | `strasse` vs `Straße Café`; `σ` vs `ΣΟΦΟΣ` | matches | N/A |
| Blank query | `"   "` | every row of the active filter | N/A |
| Filter + search | Counted + `uber`, Uber row in review | empty message | N/A |
| Category arg | `categoryId = food` | only food rows; filter and search still apply | N/A |
| No matches | any | `ledgerAllEmpty` shown, no blank screen | N/A |
| Stream error | repository throws | `ledgerAllLoadFailed` message | N/A |

</frozen-after-approval>

## Code Map

- `lib/data/repositories/transaction_repository.dart:26` -- `watchRecent(limit)`; add `watchAll()` with the same ordering and no limit (share the ordering terms).
- `lib/domain/ledger/model/transaction_status.dart` -- `auto, review, ignored, manual`; no change.
- `lib/domain/ledger/rules/counted.dart` (new) -- `bool isCounted(Transaction t)`; Story 1.13 reuses it.
- `lib/domain/ledger/model/ledger_query.dart` (new) -- `enum LedgerStatusFilter { all, counted, review, ignored }`; `LedgerQuery(status, text, categoryId)` value type with `==`/`hashCode` (family key).
- `lib/domain/ledger/rules/ledger_filter.dart` (new) -- `foldCase(String)`, `matchesLedgerQuery(Transaction, LedgerQuery)`, `filterLedger(Iterable<T>, LedgerQuery, Transaction Function(T))` or equivalent over `Transaction`.
- `lib/state/ledger/ledger_provider.dart` (new; epic's shared path) -- `allTransactionsProvider` (StreamProvider of `TransactionListItem`, mapping like `recentTransactionsProvider` in `lib/state/transactions/transactions_provider.dart:41`), `filteredTransactionsProvider` (family on `LedgerQuery`, `AsyncValue<List<TransactionListItem>>`).
- `lib/ui/screens/all_transactions/all_transactions_screen.dart` (new) -- `AllTransactionsScreen({String? categoryId})`, `ConsumerStatefulWidget` holding filter + `TextEditingController`; `Scaffold(backgroundColor: colors.pageBg)` + `ShellInsets.scroll` like `lib/ui/screens/categories/categories_screen.dart:63-68`; `BackHeader` titled `ledgerAllTitle`, or the category's name when a category is given; search `TextField` (Phosphor `magnifyingGlass`, decoration like `transactionFieldDecoration` in `transaction_sheet_parts.dart:29`); a `Wrap` of filter chips styled like `TransactionCategoryChip` (`transaction_sheet_parts.dart:193`) without the icon; rows = `TransactionTile` (`lib/ui/widgets/transaction_row.dart`).
- `lib/ui/screens/home/recent_slot.dart` -- the "RECENT" label becomes a `Row` with a `ledgerSeeAll` text button (≥48dp, `Semantics(button)`) pushing `MaterialPageRoute(builder: (_) => const AllTransactionsScreen())` onto the Home tab navigator (pattern: `lib/ui/screens/categories/register_categories.dart:27`).
- Row actions (decision 2): reuse `SwipeReveal` (`lib/ui/widgets/swipe_reveal.dart`), `showTransactionSheet` (`transaction_sheet.dart`), `showDeletedSnackbar`/`showLedgerFailureSnackbar` (`deleted_snackbar.dart`) and RecentSlot's in-flight `_deleting` guard; the screen's own `Scaffold` hosts snackbars; no swipe hint.
- Tests: `test/support/test_database.dart`, `fixed_clock.dart`, `test/ui/shell/shell_harness.dart`, `home_recent_test.dart` patterns.

## Tasks & Acceptance

**Execution:**
- [x] `lib/domain/ledger/rules/counted.dart`, `model/ledger_query.dart`, `rules/ledger_filter.dart` -- counted predicate, query type, fold + filter.
- [x] `lib/data/repositories/transaction_repository.dart` -- `watchAll()`.
- [x] `lib/state/ledger/ledger_provider.dart` -- all + filtered providers.
- [x] `lib/ui/screens/all_transactions/all_transactions_screen.dart` -- screen, chips, search, empty/error states, row actions (decision 2), no FAB (decision 3).
- [x] `lib/ui/screens/home/recent_slot.dart` -- "See all", hidden when the ledger is empty (decision 4).
- [x] `lib/l10n/app_en.arb` -- `ledgerSeeAll` "See all", `ledgerAllTitle` "All transactions", `ledgerSearchHint` "Search merchants", `ledgerFilterAll` "All", `ledgerFilterCounted` "Counted", `ledgerFilterReview` "Review", `ledgerFilterIgnored` "Ignored", `ledgerAllEmpty` "Nothing matches.", `ledgerAllLoadFailed` "Couldn’t load your transactions."; run `flutter gen-l10n`.
- [x] Tests: domain (`counted_test`, `ledger_filter_test` covering the matrix), repository `watchAll` order, provider filtering, widget tests for the screen and "See all".

**Acceptance Criteria:**
- Given Home with rows, when "See all" is tapped, then All transactions opens with every row newest first and Back returns to Home.
- Given the screen, when the user types into search, then the list narrows on each keystroke without pressing a button.
- Given the screen opened with a category id, when shown, then only that category's rows show and the header names the category.
- Given the screen at text scale 2.0 with `androidTapTargetGuideline` and `labeledTapTargetGuideline`, when checked, then they pass with no overflow.
- Given `flutter analyze` and `flutter test`, when run, then zero issues and all pass (incl. `architecture_test.dart`).

## Implementation Notes

- **Implemented by a subagent** and checked here against the diff: `flutter analyze` is clean and `flutter test` passes 467 tests (437 before); the `flutter gen-l10n` output is current.
- **Choices the spec left open:**
  - `allTransactionsProvider` sets `retry: (_, _) => null`. Riverpod 3 retries failed providers by default and stays in loading meanwhile, so `ledgerAllLoadFailed` would never show.
  - `filteredTransactionsProvider` is a `Provider.autoDispose.family` over `LedgerQuery` that returns `AsyncValue`; it filters with `filterLedger` and never re-queries.
  - With a category argument, the header shows `ledgerAllTitle` until categories load, then the category's name.
  - "See all" is a `TextButton` in bold `inkPrimary` body text (≥48dp), not an accent colour.
  - Snackbars reuse `ledgerSnackBarMargin` (FAB clearance), so on this FAB-less screen they float slightly higher than needed.
  - `LedgerFilterChip` lives in the screen file; it is `TransactionCategoryChip` without the icon.
- **Review patches (triage #1–6):** `allTransactionsProvider` is `autoDispose`; the list dismisses the keyboard on drag; `LedgerQuery.copyWith` is gone; the category-header test is scoped to `BackHeader`; new tests cover sheet Delete with Undo, a failed swipe delete and a double Delete on this screen. After the patches, `flutter analyze` is clean and `flutter test` passes 470 tests.

## Spec Change Log

## Review Triage Log

| # | Layer | Finding | Verdict | Route | Evidence |
|---|---|---|---|---|---|
| 1 | blind, edge | `allTransactionsProvider` is not autoDispose: the full-ledger watch outlives the screen and a load error is cached for the session | medium | patch | Plain `StreamProvider`; after the first "See all" every write re-maps the whole ledger with no listener, and `retry: null` makes a failure permanent. Fix: `.autoDispose`. |
| 2 | blind | The keyboard stays up over the results while scrolling | low | patch | `CustomScrollView` has no `keyboardDismissBehavior`; hit on every search. Fix: one argument. |
| 3 | blind | `LedgerQuery.copyWith` is unused and can't set `categoryId` | low | patch | Only `ledger_filter_test.dart:155` calls it. Fix: delete it. |
| 4 | blind | The category-header test cannot fail | medium | patch | `find.text(names['food']!)` also matches each row's meta line, so dropping the header name still passes. |
| 5 | verification-gap | Sheet Delete with Undo from this screen is untested | medium | patch | Filed evidence: dropping the `TransactionDeleted` branch in `_edit` fails no test. |
| 6 | verification-gap | Failed-delete snackbar and in-flight guard are untested on this screen | medium | patch | Filed evidence: only `home_recent_test.dart` covers them, through `RecentSlot`. |
| 7 | edge | An error after data keeps showing the stale list | low | reject | Riverpod keeps the previous value on `AsyncError`; a local drift watch failing mid-stream is rare, and stale rows beat replacing them with an error. |
| 8 | edge, blind | "Nothing matches." shows when nothing was filtered (last row deleted here, or an empty category) | low | reject | Real, but rare in v0.1 and the fix adds a second empty state and copy. |
| 9 | edge, blind | The header says "All transactions" for a missing category | low | reject | Categories are hard-deleted only when unreferenced (1.9), so the list is empty then; while loading it is a single frame. |
| 10 | edge | Double-tapping "See all" pushes two routes | low | reject | The same push pattern as the You-tab links; a guard adds state for an edge users rarely hit. |
| 11 | edge | No NFC/NFD normalization in search | low | reject | Dart has no built-in normalizer; manual entries are typed NFC. Revisit with SMS imports (Epic 3). |
| 12 | edge | `watchAll` re-maps the whole ledger on every write | low | reject | Accepted in Design Notes (v0.1 ledgers are small, list is lazy); finding 1 removes the cost when the screen is closed. |
| 13 | blind | Loading shows a blank area | low | reject | A local drift read resolves within a frame or two; a spinner would only flash. |
| 14 | blind | No clear button on search | low | reject | Not in intent or UX; adds a widget and state. |
| 15 | blind | Search ignores diacritics (`cafe` vs `Café`) | low | reject | The intent asks for case folding, not accent-insensitive matching. |
| 16 | blind | Result changes aren't announced to TalkBack | low | reject | No UX rule asks for a count announcement; adds new copy and behaviour. |
| 17 | blind | The `id` tie-break order is untested | low | reject | It matters only for identical `occurredAt` and `createdAt` ms; same ordering list as the already tested `watchRecent`. |
| 18 | blind | No tests for edit re-sorting, loading, or "See all" vanishing after the last Home delete | low | reject | Stream-backed like delete (tested); no defect shown. |
| 19 | blind | `ledgerSearchHint` is used as a label | low | reject | Naming only; no user or developer harm named. |
| 20 | blind | The patch omits generated l10n, spec and sprint status | false | reject | Excluded on purpose; `flutter gen-l10n` output was verified current and analyze/test pass against it. |
| 21 | blind | Snackbars float higher than needed on this FAB-less screen | low | reject | Recorded in Implementation Notes; a per-screen margin parameter adds API for a cosmetic offset. |

## Design Notes

- **Filter in memory, not SQL:** a pure rule keeps `isCounted` the single definition (AD-5) and is testable without drift; v0.1 ledgers are small, and the list is lazy.
- **Fold:** `"ΣΟΦΟΣ".toLowerCase()` gives `σοφοσ` but a typed `σοφος` ends in `ς`; upper-then-lower maps both to `σ`. Dart has no `ß`→`ss`, so it is added by hand.

## Verification

**Commands:**
- `flutter gen-l10n` -- expected: regenerates without errors.
- `flutter analyze` -- expected: "No issues found!"
- `flutter test` -- expected: all pass.
