---
title: 'Story 3.5: Paste an SMS'
type: 'feature'
created: '2026-10-21'
status: 'done'
baseline_commit: '81b0ebf1597d6e38bd356a13889508330490cf0a'
baseline_revision: '81b0ebf1597d6e38bd356a13889508330490cf0a'
review_loop_iteration: 0
followup_review_recommended: false
context:
  - '{project-root}/_bmad-output/implementation-artifacts/epic-3-context.md'
warnings: ['oversized']
deferred: []
---

<intent-contract>

## Intent

**Problem:** A user can't get a bank SMS into BudgetMane without capture, there is no Inbox, and there is no single import path. Story 3.9's capture also needs `importSms`, with dedupe, content matching and paste-row claiming exactly as AD-9 defines them.

**Approach:**
- **Domain:** add pure `normalizeBody`, the two `sourceHash` builders and a category-slug resolver.
- **Repository:** add `TransactionRepository.importSms` covering both paste and captured input in one `db.transaction`.
- **State:** add a paste command that parses with `parseSms`, resolves the category and imports.
- **UI:** register the Inbox tab, listing review rows newest first with a "Paste SMS" button, and add the Paste SMS sheet.

Build Story 3.5 as written in `epic-3-import-from-bank-sms.md`; the spine (AD-9) wins on conflict.

## Boundaries & Constraints

**Always:**
- **Domain (pure, `domain/` imports only):**
  - `normalizeBody(String)` in `lib/domain/parsing/rules/normalize_body.dart` trims, turns `\r\n` and `\r` into `\n`, then collapses every whitespace run, newlines included, to one space.
  - `lib/domain/parsing/rules/source_hash.dart` holds:
    - `pasteSourceHash(String rawSender, String body)`: `sha256(utf8("paste\n" + rawSender.trim().toUpperCase() + "\n" + normalizeBody(body)))`;
    - `capturedSourceHash(String senderKey, String body, int receivedAtMs)`: `sha256(utf8("sms\n" + senderKey + "\n" + normalizeBody(body) + "\n" + receivedAtMs))`.
    - Both return lowercase hex and use `package:crypto`.
  - `String resolveImportCategoryId(String slug, List<Category> categories)` in `lib/domain/ledger/rules/` returns the id of the unarchived category with that slug, otherwise the `transfers` category's id.
- **Import input and result:** sealed types in `lib/domain/parsing/model/sms_import.dart`.
  - Input `SmsImport`:
    - `PasteImport(rawSender, body, parsed, categoryId, nowMs)`;
    - `CapturedImport(senderKey, rawSender, body, receivedAtMs, parsed, categoryId, status, nowMs)`.
  - Result `ImportResult`:
    - `Inserted(Transaction)`;
    - `Claimed(Transaction)`;
    - `Duplicate(TransactionStatus existingStatus)`.
- **`TransactionRepository.importSms(SmsImport)`** runs in one `db.transaction` and builds the row through the `Transaction` constructor, so a `DomainError` writes nothing. It stores `rawBody` (raw text), the raw `sender` and `senderKey`.
  - **Paste:**
    - `senderKey = normalizeSender(rawSender)`, which is null when the sender is blank or invalid; `hash = pasteSourceHash`.
    - If `senderKey` is non-null and any row (any origin or status) has the same `senderKey` and `normalizeBody(rawBody)` equals `normalizeBody(body)`, return `Duplicate(thatRow.status)`.
    - Else, if a row has `sourceHash == hash`, return `Duplicate(status)`.
    - Else insert with `origin paste`, `status review`, `occurredAt = createdAt = nowMs` and `capturedAt null`.
  - **Captured:**
    - `hash = capturedSourceHash`; an existing `sourceHash` returns `Duplicate`.
    - Otherwise the candidates are the unclaimed paste rows: `origin paste`, same `senderKey`, equal normalized body, and `sourceHash == pasteSourceHash(sender ?? '', rawBody)`. Take the first in `(createdAt, id)` order.
    - That row is claimed: its `sourceHash` is replaced by `hash` and `capturedAt` is set to `min(receivedAtMs, nowMs)` if it was null. Every other column is kept. Return `Claimed`.
    - With no candidate, insert with `origin sms`, the given `status`, `occurredAt = receivedAtMs`, `capturedAt = min(receivedAtMs, nowMs)` and `createdAt = nowMs`. Return `Inserted`.
  - Between captured messages, `sourceHash` is the only duplicate check.
  - `TransactionRepository` adds `watchReview()`: review rows in ledger order, newest first.
- **Paste command:** `PasteSmsCommand` in `lib/state/sms/paste_sms_command.dart` (a provider) has `Future<PasteOutcome> paste({required String sender, required String body})`.
  - **Unreadable:** a body that is empty after trimming, or that `parseSms(normalizeSender(sender), body, banks)` returns null for, gives `unreadable` and stores nothing. So does a `DomainError` from the `Transaction` constructor.
  - **Category:** it reads the categories once from `CategoryRepository` and resolves the parsed slug with `resolveImportCategoryId`.
  - **Import:** it calls `importSms(PasteImport(...))` with `clock.nowUtcMs()`.
  - **Result:**
    - `Inserted` gives `added`.
    - `Duplicate(review)` gives `alreadyInInbox`.
    - Any other `Duplicate` gives `alreadyImported`.
    - A `DataError` propagates.
  - `PasteOutcome { added, alreadyInInbox, alreadyImported, unreadable }`.
- **Inbox tab:**
  - **Registration:** `registerInbox(r)` in `lib/ui/screens/inbox/register_inbox.dart` at `TabOrder.inbox`, with a new `TabId.inbox` and Phosphor `tray` icons. `buildRegistrations()` calls it. There is no badge (Story 3.6).
  - **List:** `InboxScreen` follows `budgets_screen.dart`'s tab layout: a title row with the `smsInboxTitle` header and a `SecondaryButton` "Paste SMS" as its trailing action. Below that, the review rows newest first, using `TransactionTile`; tapping one opens `showTransactionSheet(editing: …)`, so the date can be changed.
  - **Empty:** "All clear." in a `Semantics(liveRegion)`; Paste SMS stays in the title row.
  - **Errors:** a load error shows a localized message.
- **Paste SMS sheet:** `lib/ui/screens/paste_sms_sheet/paste_sms_sheet.dart`, opened with `showAppSheet(isScrollControlled: true, useSafeArea: true)` after reading `Clipboard.getData(Clipboard.kTextPlain)`.
  - **Fields:** a sender field, then a multiline message field. Clipboard text prefills the message. With no text it opens empty and the message field is autofocused.
  - **Submit (`PrimaryButton`):**
    - An empty message shows an inline error.
    - `unreadable`, `alreadyInInbox`, `alreadyImported` and a `DataError` each show an inline `TransactionFailure`-style live-region message, and the sheet stays open.
    - `added` pops, and the Inbox shows a floating snackbar "Added to your Inbox.".
    - The button is disabled while busy.
- **l10n:** all text goes through new `sms*` keys in `lib/l10n/app_en.arb`, each with a description; then run `flutter gen-l10n`. There are no string literals in `ui/`.
- **UI definition of done:** `Semantics` and TalkBack labels; colour is never the only signal; layout works at 200% font scale; the sheet keeps focus order and traps focus; contrast follows the existing tokens.

**Never:** capture, drain, `autoAdd` or the mirror (Story 3.9); the review card, Approve, Ignore, tombstones or the badge (Story 3.6); the onboarding step (Story 3.10); a schema change; parsing in `ui/`; a `double` on the money path.

## I/O & Edge-Case Matrix

| Scenario | Input / State | Expected |
|---|---|---|
| Paste new | sender `VM-HDFCBK-T`, a parsable body | `added`; row `paste`/`review`, `senderKey HDFCBK`, `occurredAt = now`, `capturedAt` null, `rawBody` raw |
| Paste twice | same sender and body | second gives `alreadyInInbox`, still 1 row |
| Paste, whitespace differs | same sender, body with extra spaces or `\r\n` | `alreadyInInbox` (content match) |
| Paste, no sender, twice | sender `''`, same body | 1 row, matched by `sourceHash`; `senderKey` null; generic patterns |
| Paste after a captured import | captured row exists, same key and normalized body | `alreadyImported` (status `auto`) or `alreadyInInbox` (status `review`) |
| Captured after a paste | an unclaimed paste row matches | `Claimed`; row keeps `paste`/`review`; `sourceHash` is the captured hash; `capturedAt = min(received, now)` |
| Two identical captures after one paste | two `CapturedImport`s, different `receivedAtMs` | first claims, second inserts: 2 rows in total |
| Two identical captures, no paste | — | 2 rows |
| Capture, whitespace differs from the paste | — | still claims |
| Ignored row | paste row set to `ignored`, then a matching capture | claims it; status stays `ignored` |
| Capture, same hash again | — | `Duplicate`, no write |
| Unknown or archived slug | parsed slug `food` archived | category `transfers` |
| Unreadable | `Hello there` | `unreadable`, nothing stored |
| Review totals | pasted review row in this period | period totals unchanged |

</intent-contract>

## Code Map

- `lib/data/repositories/transaction_repository.dart` -- add `importSms` and `watchReview`; reuse `_guard`, `_toCompanion` (~L160), `_toModel` (~L176) and the ledger order (`watchAll` L42). It already takes a `Uuid`; check its constructor.
- `lib/data/db/tables/transactions.dart` -- `sourceHash` is UNIQUE, and `senderKey` has the index `transactions_sender_key`, so query by `senderKey` and compare normalized bodies in Dart.
- `lib/domain/ledger/model/transaction.dart` -- the constructor validates; the origin and status enums live in the sibling files.
- `lib/domain/parsing/rules/parse_sms.dart`, `sender.dart`, `lib/domain/parsing/model/parsed_sms.dart`, `banks.dart` -- the parser inputs and outputs.
- `lib/domain/ledger/model/category.dart` (`slug`, `isArchived`), `category_seed.dart` (`kTransfersSlug`).
- `lib/state/categories/categories_provider.dart:14` -- `categoryRepositoryProvider`. `lib/state/transactions/transactions_provider.dart` -- `transactionRepositoryProvider` (26) and the notifier patterns. `lib/state/ledger/ledger_provider.dart:18` -- a `StreamProvider.autoDispose` over the repo (copy it for `inboxProvider`). `lib/state/clock_provider.dart`.
- `lib/ui/shell/registrations.dart` -- `TabOrder.inbox` (20) is reserved; add `TabId.inbox` and the `registerInbox(r)` call. `lib/ui/shell/shell_entries.dart:9-36` -- `TabEntry`.
- `lib/ui/screens/budgets/register_budgets.dart`, `budgets_screen.dart:58-68` -- tab registration and the tab layout (`ShellInsets.scroll`, header `Semantics`). `lib/ui/screens/home/home_screen.dart:30-55` -- the transparent-`Scaffold` wrapper a tab needs for snackbars.
- `lib/ui/screens/transaction_sheet/transaction_sheet.dart` -- the sheet pattern (`_busy`, inline errors, outcome pop) and `showTransactionSheet`. `transaction_sheet_parts.dart:29` -- `transactionFieldDecoration`; line 355 -- `TransactionFailure`. `lib/ui/screens/settings/settings_sheet_parts.dart` -- `settingsSheetPadding` and `SettingsSheetTitle`.
- `lib/ui/widgets/buttons/secondary_button.dart`, `primary_button.dart`; `lib/ui/widgets/transaction_row.dart:48` -- `TransactionTile`. `lib/ui/screens/transaction_sheet/deleted_snackbar.dart:15` -- `ledgerSnackBarMargin`.
- `lib/l10n/app_en.arb` -- the key style (`appNavBadgeSemantics` already uses "Inbox"). Run `flutter gen-l10n` and commit the output.
- Tests to copy: `test/ui/screens/transaction_sheet_test.dart` (the full-app pump with an overridden container, `FixedClock`, `markOnboarded`) and `test/ui/screens/budgets_screen_test.dart` (tab tap). Support files are in `test/support/`.

## Tasks & Acceptance

**Execution:**
- [x] `lib/domain/parsing/rules/normalize_body.dart`, `source_hash.dart`, `lib/domain/ledger/rules/import_category.dart`, `lib/domain/parsing/model/sms_import.dart`, with unit tests (the hashes against known sha256 hex for fixed inputs).
- [x] `lib/data/repositories/transaction_repository.dart`: `importSms` and `watchReview`, plus `test/data/repositories/transaction_import_test.dart` covering every repository row of the matrix, including the epic's list (paste twice; paste after a captured import; captured after a paste; two identical captures after one paste; two with no paste; capture text that differs only in whitespace; an ignored row stays ignored).
- [x] `lib/state/sms/paste_sms_command.dart` with `PasteOutcome` and its tests (`added`, `alreadyInInbox`, `alreadyImported`, `unreadable`, the archived-slug fallback, and a test that a review row leaves `periodTotalsProvider` unchanged).
- [x] `lib/state/sms/inbox_provider.dart` -- a `StreamProvider.autoDispose` of review `TransactionListItem`s.
- [x] `lib/ui/screens/inbox/register_inbox.dart`, `inbox_screen.dart`, `lib/ui/shell/registrations.dart`.
- [x] `lib/ui/screens/paste_sms_sheet/paste_sms_sheet.dart`.
- [x] `lib/l10n/app_en.arb` and the generated `lib/l10n/app_localizations*.dart`.
- [x] `test/ui/screens/inbox_screen_test.dart`, `test/ui/screens/paste_sms_sheet_test.dart`:
  - the Inbox tab shows "All clear." when empty and lists review rows newest first;
  - Paste SMS with clipboard text prefills the message (mock `SystemChannels.platform` `Clipboard.getData`);
  - an empty clipboard focuses the message field;
  - pasting a parsable message closes the sheet, shows the snackbar and lists the row;
  - unreadable, already-in-Inbox and already-imported each show their message with the sheet still open;
  - a 2.0 text-scale smoke test of the sheet and the screen.

**Acceptance Criteria:**
- Given the full test suite, when it runs, then every matrix row is covered and passes.
- Given `flutter analyze`, when it runs, then it reports no issues, including no string literals in `ui/` beyond the existing exceptions.
- Given a review row, when `periodTotalsProvider` is read, then the totals match those before the paste.

## Spec Change Log

## Review Triage Log

### 2026-10-21 — Review pass
- verdicts: 30 findings — high 0, medium 1, low 21, false 8, maybe-false 0
- findings:
  - `low` `patch` (blind 1) The sheet stays busy for good on an `Error` thrown from the command. It's unreachable today (`transfers` is seeded and can't be removed), but the sheet would never recover. Fixed: `_busy` resets in a `finally`, and a catch-all shows the failure.
  - `low` `patch` (blind 2) Stale errors stay while the user edits. Fixed: `onChanged` clears them.
  - `low` `patch` (blind 3) The captured import scans every row from the sender. Fixed: the SQL filters to `origin paste` with a non-null `raw_body`.
  - `low` `patch` (blind 4) A paste reports "Already imported." while a copy waits in review. Fixed: a review match is preferred, with a test.
  - `low` `patch` (blind 5) The `(createdAt, id)` tie-break is untested. Fixed: a test with equal `createdAt`.
  - `low` `patch` (blind 6) There are no rollback tests for captured or claim failures. Fixed: tests for a `DomainError` and for a refused claim update.
  - `low` `patch` (blind 7) The null-`senderKey` behaviour is unpinned. Fixed: tests pin AD-9 (a blank-sender paste matches by `sourceHash` only and is never claimed).
  - `low` `reject` (blind 8) `CapturedImport` accepts any `senderKey`. A model can't import `normalizeSender` (AD-1), and there is no caller until Story 3.9, whose drain validates keys against sender rules.
  - `false` `reject` (blind 9) The clipboard is read unasked and there's no size limit. The AC requires the clipboard prefill, and `parseSms` rejects bodies over 4000 characters, so nothing that large is stored.
  - `low` `reject` (blind 10) The Inbox is blank while loading. This matches the existing All Transactions screen, and loading from the local database is instant.
  - `low` `patch` (blind 11) A dead `unreadable || added` arm. Fixed: restructured.
  - `low` `patch` (blind 12) The `paste` doc omits the `StateError` cases. Fixed.
  - `low` `patch` (blind 13) The sender example sits in the label. Fixed: it moved to a new `smsPasteSenderHint` used as `hintText`.
  - `low` `patch` (edge 1) An `Error` leaves `_busy` stuck. Same fix as blind 1.
  - `low` `patch` (edge 2) A `StateError` escapes the command. Covered by the blind 1 and blind 12 fixes.
  - `medium` `patch` (edge 3) The Inbox drops `TransactionDeleted`, so there's no Undo after deleting a review row (a hard delete until Story 3.6 adds tombstones). Fixed: `showDeletedSnackbar`, with a test.
  - `false` `reject` (edge 4) A blank-sender paste should content-match captured rows. AD-9 says "a paste with a null senderKey uses sourceHash only"; that behaviour is now pinned by tests (blind 7).
  - `low` `patch` (edge 5) A whitespace-only clipboard counts as prefilled. Fixed.
  - `low` `patch` (verification-gap 1) The Inbox tile's category isn't asserted. Fixed: a test asserts its slug.
  - `low` `patch` (verification-gap 2) "Disabled while busy" is untested. Fixed: a `Completer`-held fake command.
  - `low` `patch` (verification-gap other) The `StateError` path. Same as blind 1.
  - `false` `reject` (intent a) Paste SMS sits in a title row, not an app bar. This app's tab screens have no app bar; the title row is its equivalent (Budgets has the same layout), and the button keeps the `button-secondary` style.
  - `false` `reject` (intent b) The captured half has no caller. The epic places it in `importSms`, with direct tests; Story 3.9 is the caller.
  - `low` `patch` (intent c) Editing a review row's date is untested. Fixed: a test checks that status, origin and `sourceHash` are kept.
  - `low` `reject` (intent d) Budget bars are untested for review rows. Bars and totals share the `isCounted` predicate, which existing tests cover; the totals test proves the wiring.
  - `false` `reject` (intent e) Extra outcome messages. These are the spec's handling of `DomainError` and `DataError`.
  - `low` `reject` (intent f) The focus trap is untested. The modal bottom sheet provides it, and the 2.0-scale and tap-target tests run.
  - `false` `reject` (intent g) The onboarding route to the sheet. That is Story 3.10.
  - `false` `reject` (intent h) The AD-8 `capturedAt` on a claimed paste. The epic cites "AD-8 (capturedAt on claim)", and AD-9 defines the claim.
  - `false` `reject` (intent i) The shell test was edited. Its new tab order follows from the registration.

## Verification

**Commands:**
- `flutter --version` -- expected: 3.47.7 (put `C:\Users\abhin\flutter\bin\cache\dart-sdk\bin` first on PATH)
- `flutter gen-l10n` -- expected: regenerates `lib/l10n/app_localizations*.dart` with no errors
- `flutter analyze` -- expected: No issues found
- `flutter test` -- expected: all tests pass

## Auto Run Result

Status: done

**Summary:** Added the Paste SMS flow and the Inbox tab.
- **Domain:** pure `normalizeBody`, `pasteSourceHash` and `capturedSourceHash` (sha256), and `resolveImportCategoryId`, where an unknown or archived slug falls back to `transfers`.
- **Repository:** `TransactionRepository.importSms` handles paste and captured input in one transaction (content match, `sourceHash` dedupe, paste-row claiming in `(createdAt, id)` order), plus `watchReview`.
- **State:** `PasteSmsCommand` returns `added`, `alreadyInInbox`, `alreadyImported` or `unreadable`.
- **UI:** the Inbox tab (review rows newest first, "Paste SMS", "All clear.") and the Paste SMS sheet (clipboard prefill, sender field, inline outcomes, an "Added to your Inbox." snackbar), with all text in new `sms*` l10n keys.

**Files changed:**
- Domain: `lib/domain/parsing/rules/normalize_body.dart`, `source_hash.dart`, `lib/domain/parsing/model/sms_import.dart`, `lib/domain/ledger/rules/import_category.dart` (all new).
- Data: `lib/data/repositories/transaction_repository.dart` (`importSms`, `watchReview`) and `category_repository.dart` (`getAll`).
- State: `lib/state/sms/paste_sms_command.dart` and `inbox_provider.dart` (new).
- UI: `lib/ui/screens/inbox/register_inbox.dart`, `inbox_screen.dart`, `lib/ui/screens/paste_sms_sheet/paste_sms_sheet.dart` (new), and `lib/ui/shell/registrations.dart` (`TabId.inbox`, `registerInbox`).
- l10n: `lib/l10n/app_en.arb` and the generated `app_localizations*.dart`.
- Tests:
  - `transaction_import_test` covers every matrix row and the epic's list, plus the tie-break, rollbacks and null-`senderKey` pinning.
  - `paste_sms_command_test` includes totals staying unchanged.
  - New `source_hash`, `import_category`, `inbox_screen` and `paste_sms_sheet` tests.
  - `app_shell_test` has the new tab order.

**Review findings:** 30 findings, 1 pass.
- Patched: 20 rows. One was medium: the Inbox dropped `TransactionDeleted`, so there was no Undo. In practice it is reachable only for manual-origin rows, because the sheet offers Delete on those alone, so a pasted row can't be deleted from the Inbox. The low patches: the busy reset, stale errors, the claim SQL filter, preferring a review match, the whitespace-only clipboard, the sender hint, the doc, and the added tests.
- Deferred: none.
- Rejected: 10.
  - Three low: `CapturedImport` key validation (AD-1 forbids the import; Story 3.9 validates), the blank loading state (matches All Transactions), the bars test (covered by the shared `isCounted`) and the focus-trap test (the modal sheet provides it). That is four rows.
  - Six false: the size limit (`parseSms` caps at 4000 characters), the null-key content match (contradicts AD-9), the app-bar placement (tab screens have no app bar), and the intent items owned by the epic or other stories.

**Follow-up review recommended:** false. Patched by verdict: high 0, medium 1, low 19.

**Verification:**
- `flutter gen-l10n`: clean.
- `flutter analyze`: no issues.
- `flutter test`: 1218 pass.

**Residual risks:**
- A pasted review row can't be deleted or ignored until Story 3.6 adds Ignore and tombstones.
- The success snackbar uses `ledgerSnackBarMargin`, which leaves room for Home's add button, so it sits slightly high on the Inbox.
- A blank-sender paste is not content-matched against captured rows (per AD-9), so it can duplicate a captured message.
