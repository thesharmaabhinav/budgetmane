---
title: 'Story 3.7: Senders screen'
type: 'feature'
created: '2026-10-22'
status: 'done'
baseline_commit: '29a6930c4da1bb92584fe2445252633c107bc280'
baseline_revision: '29a6930c4da1bb92584fe2445252633c107bc280'
review_loop_iteration: 0
followup_review_recommended: false
context:
  - '{project-root}/_bmad-output/implementation-artifacts/epic-3-context.md'
warnings: ['oversized']
deferred: []
---

<intent-contract>

## Intent

**Problem:** `SenderRepository` (Story 3.4) can list, add and remove sender rules, but the user has no screen to see which SMS senders BudgetMane reads or to change them (FR7, UX-DR30).

**Approach:** add a Senders state layer (a grouped stream plus add and remove commands) over the existing `SenderRepository`, and a Senders screen reached from a registered You section, with an Add sender sheet and a confirmed Remove.

Build Story 3.7 as written in `epic-3-import-from-bank-sms.md`; the spine (AD-9) wins on conflict.

## Boundaries & Constraints

**Always:**
- **State:** `lib/state/sms/senders_provider.dart`.
  - `SenderListItem(SenderRule rule, String? bankName)`. `bankName` is the name of the `banks` entry whose `bankId == rule.bankId`, else null.
  - `SendersView(List<SenderListItem> seeded, List<SenderListItem> user)`:
    - `seeded` holds the active `registry` rules, sorted by bank name and then key, with unnamed ones last.
    - `user` holds the active `user` rules, sorted by key.
    - Disabled rules are never included.
  - `sendersProvider` is a `StreamProvider.autoDispose<SendersView>` over `senderRepositoryProvider`'s `watchAll()`, with `retry: (_, _) => null`.
- **Commands:** `SendersCommand` (a `NotifierProvider`, `sendersCommandProvider`) in the same file.
  - `Future<SenderAddResult> add(String raw)` returns `({SenderAddOutcome outcome, String? senderKey})`, with `enum SenderAddOutcome { added, reEnabled, alreadyAdded, invalid }`.
    - `senderKey` is `normalizeSender(raw)`, and is null when the outcome is `invalid`.
    - An `InvalidSenderError` from `addUser` becomes `invalid`.
    - A `DataError` propagates.
  - `Future<void> remove(String senderKey)` calls `SenderRepository.remove`; a `DataError` propagates.
  - Neither command calls the SMS channel or the sender mirror. The capture filter picks changes up through Story 3.9's sync.
- **You section:** `registerSenders(r)` in `lib/ui/screens/senders/register_senders.dart`.
  - It is registered at `YouOrder.senders`, with id `senders`.
  - It is a `PrefGroup` with one `PrefRow`: Phosphor `chatText` and the label "Senders". The row pushes `SendersScreen` on the tab's navigator.
  - It is called from `buildRegistrations()`.
- **SendersScreen** (`lib/ui/screens/senders/senders_screen.dart`) follows the `CategoriesScreen` layout: a `BackHeader` reading "Senders", then:
  - a `PrefGroup` with an "Add sender" `PrefRow` (Phosphor `plus`) that opens the Add sender sheet;
  - a `PrefGroup` labelled "Bank senders" listing `seeded`, shown only when it is non-empty;
  - a `PrefGroup` labelled "Added by you" listing `user`, shown only when it is non-empty;
  - with both empty, "No senders yet. Add one, or paste a message from your Inbox." in a live region.
  - A load error shows a localized message.
- **SenderRow:**
  - **Layout:** the key in `body` `ink-primary`, the bank name (when known) under it in `meta` `ink-secondary`, and a trailing Remove `IconButton` (Phosphor `minusCircle`, at least 48dp).
  - **Semantics:** the label is one node, "HDFCBK, HDFC Bank". The button is its own node, labelled "Remove HDFCBK".
- **Remove:** an `AlertDialog` reads "Stop reading messages from {key}? Messages already imported stay as they are.", with Cancel and "Remove".
  - On confirm it calls `remove`, and the row leaves through the stream.
  - Cancel changes nothing.
  - A failure shows the "Couldn't remove that sender. Try again." snackbar.
- **Add sender sheet** (`lib/ui/screens/senders/add_sender_sheet.dart`, `showAppSheet(isScrollControlled: true, useSafeArea: true)`):
  - **Layout:** a `SettingsSheetTitle` "Add a sender"; an autofocused field labelled "Sender ID" with the hint "e.g. VM-HDFCBK-T"; a `PrimaryButton` "Add".
  - **Submit:**
    - `invalid` shows the inline live-region error "That isn't a bank sender ID. Use the letters your bank's messages come from, like HDFCBK.", and the sheet stays open.
    - `alreadyAdded` shows the inline "{key} is already added.", and the sheet stays open.
    - A `DataError` shows the inline "Couldn't add that sender. Try again.", and the sheet stays open.
    - `added` and `reEnabled` pop with the key.
  - Typing clears the inline messages. The button is disabled while busy.
  - **Snackbar:** after `added` or `reEnabled`, the screen shows a floating snackbar: "New messages from {key} will be captured from now on. Older ones can be pasted from your Inbox."
- **l10n:** all text goes through new `sms*` keys in `lib/l10n/app_en.arb`, each with a description; then run `flutter gen-l10n`. There are no string literals in `ui/`.
- **UI definition of done:** UX-DR36/38/40/42/43/44/46/47. Layout works at 2.0 text scale; the sheet keeps focus order and traps focus.

**Never:**
- a schema change, or new `SenderRepository` writes;
- calling `setSenderKeys` or the SMS channel (Story 3.9);
- touching or re-classifying any transaction when a sender is removed;
- showing disabled rules;
- hard-deleting a rule.

## I/O & Edge-Case Matrix

| Scenario | Input / State | Expected |
|---|---|---|
| List | registry rules (some removed) and user rules | seeded active rules with their bank name, under "Bank senders"; user rules under "Added by you"; removed ones hidden |
| Remove confirm | tap Remove on `HDFCBK`, confirm | `disabledAt` set; the row is gone; after `applyRegistry()` it is still gone |
| Remove cancel | — | nothing written |
| Remove keeps transactions | a review row from `HDFCBK` exists | after removal the row is still `review`, with the same status and fields |
| Add new | `VM-ABCDEF-S` | `added`, key `ABCDEF`; a user rule is stored; the sheet pops; the capture snackbar names `ABCDEF` |
| Add removed | a removed registry key | `reEnabled`; it shows again under "Bank senders"; snackbar |
| Add active | `HDFCBK` already active | inline "HDFCBK is already added."; the sheet stays open |
| Add invalid | `+919876543210`, `''`, `AB` | inline invalid message; nothing stored |
| Add fails | storage error | inline add-failed message; the sheet stays open |
| Both groups empty | no active rules | the empty message and the Add sender row |

</intent-contract>

## Code Map

- `lib/data/repositories/sender_repository.dart`:
  - `watchAll()` (sorted by key; it includes disabled rules, so filter by `isActive`);
  - `addUser(raw)` → `AddSenderResult`, which throws `InvalidSenderError` and wraps storage errors as `DataError`;
  - `remove(senderKey)`;
  - `applyRegistry()`, for the "never comes back" test.
- `lib/domain/parsing/model/sender_rule.dart` (`SenderRule`, `SenderRuleOrigin`, `AddSenderResult`); `lib/domain/parsing/model/banks.dart` (`const banks`, `Bank.bankId`, `Bank.name`); `lib/domain/parsing/rules/sender.dart` (`normalizeSender`).
- `lib/domain/errors/model/sender_errors.dart` (`InvalidSenderError`); `lib/data/errors/data_error.dart`.
- `lib/state/sms/sender_repository_provider.dart` -- `senderRepositoryProvider`. `lib/state/sms/inbox_provider.dart` is the pattern for a `StreamProvider.autoDispose` with no retry. `lib/state/sms/paste_sms_command.dart` is the `Notifier` command pattern.
- `lib/ui/screens/categories/register_categories.dart` and `categories_screen.dart` -- the You section, `PrefGroup`/`PrefRow`, the `BackHeader` layout, and the snackbar margin (`ShellInsets.scrollBottom`).
- `lib/ui/shell/registrations.dart` -- `YouOrder.senders` (30) is reserved; add the `registerSenders(r)` call.
- `lib/ui/screens/budget_detail/budget_detail_screen.dart:124-144` -- the confirm `AlertDialog` pattern.
- `lib/ui/screens/paste_sms_sheet/paste_sms_sheet.dart` -- the sheet pattern (`_busy`, inline live-region errors that clear on change, `transactionFieldDecoration`, `settingsSheetPadding`, pop with a result).
- `lib/l10n/app_en.arb` -- the `sms*` key style.
- Tests to copy:
  - `test/ui/screens/categories_screen_test.dart` (push from You);
  - `test/ui/screens/paste_sms_sheet_test.dart` (the full-app pump with a container override and the sheet);
  - the `failTransactionUpdates`-style failure helpers in `test/data/repositories/`;
  - the sender repository tests (`test/data/repositories/sender_repository_test.dart`).

## Tasks & Acceptance

**Execution:**
- [x] `lib/state/sms/senders_provider.dart` -- `SenderListItem`, `SendersView`, `sendersProvider`, `SendersCommand`, `SenderAddOutcome`; with `test/state/sms/senders_provider_test.dart` (grouping, sorting, hidden disabled rules, bank names, each add outcome, remove, remove-survives-`applyRegistry`, and a review transaction left unchanged by remove).
- [x] `lib/ui/screens/senders/register_senders.dart`, `senders_screen.dart`, `add_sender_sheet.dart`; plus `lib/ui/shell/registrations.dart` (`registerSenders(r)`).
- [x] `lib/l10n/app_en.arb` and the regenerated `lib/l10n/app_localizations*.dart`.
- [x] `test/ui/screens/senders_screen_test.dart`:
  - the You tab shows the Senders row, which opens the screen;
  - the groups and bank names render;
  - removed rules are hidden;
  - Remove confirm and cancel;
  - each add outcome: the snackbar text for added and re-enabled, and the inline text for already added, invalid and failed;
  - the empty state;
  - the row semantics and the Remove button's label and 48dp target;
  - 2.0 text scale for the screen and the sheet.
- [x] Update any existing You-tab or shell test that counts You sections.

**Acceptance Criteria:**
- Given the full test suite, when it runs, then every matrix row is covered and passes.
- Given `flutter analyze`, when it runs, then it reports no issues.

## Spec Change Log

## Review Triage Log

### 2026-10-22 — Review pass
- verdicts: 21 findings — high 0, medium 1, low 17, false 3, maybe-false 0
- findings:
  - `medium` `patch` (edge 1) Remove disables the wrong rule when the stored key isn't a fixed point of `normalizeSender`. For example, adding `VM-AB-HDFCBK` stores `AB-HDFCBK`, and removing it re-normalizes to `HDFCBK`. `normalizeSender` strips each affix once and is not idempotent. Fixed: `SenderRepository.remove` matches the exact key first and normalizes only as a fallback, with a test.
  - `low` `reject` (edge 2) A sheet dismissed while an add is in flight shows no snackbar. The add still lands and the row appears in the list; blocking dismissal adds state for a rare race.
  - `low` `reject` (edge 3) A double tap on Remove can stack two dialogs. `remove` is idempotent (an inactive rule is a no-op), and a guard would add state for a sub-frame race.
  - `low` `patch` (verification-gap 1) The seeded sort can't be told apart from a sort by `bankId`. Fixed: a fixture bank whose id order differs from its name order, with the key order asserted.
  - `low` `reject` (intent 1) "Never reappears after restarts" is tested in one DB session. The guarantee belongs to Story 3.4's `reconcileSenderRules`, which has its own tests; this story pins it through `applyRegistry()`.
  - `low` `reject` (intent 2) The capture filter and the "captured from now on" copy rely on the unbuilt Story 3.9. The epic deliberately routes capture through Story 3.9's sync with no call from this screen; the copy is the epic's own, and v0.3 ships with Story 3.9.
  - `low` `reject` (intent 3) Review rows staying in the Inbox after a remove is tested at the state layer only. The row is byte-for-byte unchanged, and the Inbox reads the same stream.
  - `false` `reject` (intent 4) User rules can carry a bank name. That is spec-consistent: `SenderListItem.bankName` resolves for any rule with a `bankId`, and nothing in the epic forbids it.
  - `low` `reject` (intent 5) Focus order and the trap are untested. `showAppSheet` is a modal sheet (the same as Paste SMS); the autofocus and 2.0-scale guideline tests run.
  - `low` `reject` (intent 6) The tests seed a registry subset. Full-registry seeding is Story 3.4's (`applyRegistry` with `banks`); this story only renders rules.
  - `low` `reject` (intent 7) `sprint-status.yaml` and the checkboxes weren't updated. These are tracking files, synced outside the build; the fix edits the spec.
  - `low` `reject` (blind 1) The capture snackbar promises capture before Story 3.9. Same as intent 2.
  - `low` `reject` (blind 2) `on Object` catches programming errors. This matches the Story 3.5 sheet decision (the sheet must never stay busy), and logging infrastructure doesn't exist yet.
  - `low` `reject` (blind 3) There's no loading indicator, and a late error hides stale data. Local reads are instant (the same as Categories), and an error after data needs a failing drift watch.
  - `low` `reject` (blind 4) The focus-trap test. Same as intent 5.
  - `low` `patch` (blind 5) Re-enabling a removed user rule is untested. Fixed: a test checks `reEnabled`, that the origin stays `user`, and that it's listed under user.
  - `false` `reject` (blind 6) `-P` headers are accepted. AD-9 drops promotional messages at capture; the key `HDFCBK` from `VM-HDFCBK-P` is the right rule key.
  - `low` `reject` (blind 7) The command and the repository both normalize. It's the same pure function, so the results can't drift without a migration (per `sender.dart`).
  - `low` `reject` (blind 8) There's a nullable `senderKey` and a dead fallback. That's cosmetic, and a sealed type adds surface.
  - `false` `reject` (blind 9) Remove uses the outer context for the snackbar. There's no nested `ScaffoldMessenger`, so both contexts find the same messenger; the "a failed Remove shows the snackbar" test passes.
  - `low` `reject` (blind 10) The spec metadata and the hard-coded PATH. The fix edits this build's spec.

## Design Notes

- The screen only filters and groups `watchAll()`. "Never reappears after restarts or registry updates" is already guaranteed by `disabledAt` and `reconcileSenderRules`, so the test pins it at the state layer, through `applyRegistry()`.
- `alreadyAdded` stays in the sheet, so the user can correct the input; `added` and `reEnabled` close it and show the capture snackbar.

## Verification

**Commands:**
- `flutter --version` -- expected: 3.47.7 (put `C:\Users\abhin\flutter\bin\cache\dart-sdk\bin` first on PATH)
- `flutter gen-l10n` -- expected: no errors
- `flutter analyze` -- expected: No issues found
- `flutter test` -- expected: all pass

## Auto Run Result

Status: done

**Summary:** Added the Senders screen.
- **You tab:** a "Senders" row opens the screen.
- **List:** active bank senders, with their bank names, sorted by bank name; the user's own senders under "Added by you". Removed senders are hidden.
- **Remove:** asks for confirmation, then sets `disabledAt`. The sender never comes back through `applyRegistry`, and its transactions are left untouched.
- **Add sender sheet:**
  - normalizes the input;
  - reports invalid input, an already-added sender, or a storage failure inline;
  - when a sender is added or re-enabled, closes and shows a snackbar saying new messages will be captured from now on and older ones can be pasted.
- **Capture filter:** nothing here touches the SMS channel or the sender mirror; that sync is Story 3.9.

**Files changed:**
- State: `lib/state/sms/senders_provider.dart` (new) -- `SenderListItem`, `SendersView`, `sendersViewOf`, `sendersProvider`, and `SendersCommand` (`add` and `remove`).
- UI: `lib/ui/screens/senders/register_senders.dart`, `senders_screen.dart`, `add_sender_sheet.dart` (new), and `lib/ui/shell/registrations.dart` (`registerSenders`).
- Data: `lib/data/repositories/sender_repository.dart` -- `remove` matches the exact key first (a review fix).
- l10n: 20 new `sms*` keys in `lib/l10n/app_en.arb`, and the regenerated `app_localizations*.dart`.
- Tests: `test/state/sms/senders_provider_test.dart` and `test/ui/screens/senders_screen_test.dart` (new).

**Review findings:** 21 findings, 1 pass (high 0, medium 1, low 17, false 3).
- **Patched:** 3 fixes.
  - **medium:** Remove re-normalized an already-stored key, so `AB-HDFCBK` disabled `HDFCBK`. It now matches the exact key first, with a test.
  - **low:** a test that tells the bank-name sort apart from a `bankId` sort.
  - **low:** a test for re-enabling a removed user sender.
- **Deferred:** none.
- **Rejected:** 18, each with its reason in the triage log. The main ones:
  - The "captured from now on" copy relies on Story 3.9's sync. The epic routes capture through it by design.
  - The focus trap is provided by the modal sheet.
  - The dismiss and double-tap races are rare and idempotent.
  - `on Object` in the sheet follows Story 3.5's precedent.
  - The spec and status bookkeeping is out of scope.

**Follow-up review recommended:** false. Patched by verdict: high 0, medium 1, low 2.

**Verification:**
- Flutter 3.47.7.
- `flutter gen-l10n`: clean.
- `flutter analyze`: no issues.
- `flutter test`: 1298 pass.
- Every matrix row is covered by a passing test.

**Residual risks:**
- **Capture not wired yet:** until Story 3.9 ships its sender-key sync, adding or removing a sender changes only `sender_rules`, not what the native listener captures. The capture snackbar's promise depends on Story 3.9.
- **Non-idempotent `normalizeSender`:** it can still store keys that re-normalize differently, such as `AB-HDFCBK`. Remove now handles this, but other callers that re-normalize a stored key could hit it.
- **Sprint status:** `sprint-status.yaml` still lists `3-7-senders-screen: backlog`.
