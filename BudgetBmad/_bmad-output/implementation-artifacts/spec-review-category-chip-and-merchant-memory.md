---
title: 'Review category chip and merchant memory'
type: 'feature'
created: '2026-11-12'
status: 'done'
baseline_commit: 'a109185bebd3f70358c40916f31182709d098e33'
route: 'dispatch'
review_loop_iteration: 0
context:
  - '{project-root}/_bmad-output/implementation-artifacts/epic-3-context.md'
---

<frozen-after-approval reason="human-owned intent — do not modify unless human renegotiates">

## Intent

**Problem:** A review SMS keeps the parser's keyword category, and an unknown merchant falls back to Transfers. Approve counts the row there, so a debit the user meant for a custom budget (for example Investments) never reaches it. The only way to change the category is the Edit sheet, which is hard to find. The app also forgets the choice, so the next SMS from the same merchant lands in the wrong place again.

**Approach:** Put a tappable category chip on each review card. It opens a picker that lists categories with an active budget first. Picking a category changes the row's category and leaves it in review, so Approve stays one tap. The pick is remembered in a new `merchant_rules` table (merchant key → category), and every later import (captured or pasted) from that merchant uses the remembered category instead of the parser's keyword slug. The You tab gets a "Merchant rules" screen that lists the learned rules and removes them.

## Boundaries & Constraints

**Always:**
- **Schema (AD-12):** add the `merchant_rules` table (`merchantKey` TEXT PK, `merchant` TEXT display name, `categoryId` TEXT that references `categories` `ON DELETE CASCADE`, `updatedAt` INT UTC ms). Bump `schemaVersion` 2 → 3 through `dart run drift_dev make-migrations`, and commit the snapshot, the steps and the generated tests.
- **AD-3:** `MerchantRuleRepository` is the only writer of `merchant_rules`. Learning is one command in `lib/state/commands/recategorize_command.dart` that runs in a single `db.transaction`. Inside it, it sets the row's category, upserts the rule when the merchant is learnable, and moves the other waiting rows (below).
- **Decision (2026-11-12): both paths learn.** The chip and the Edit sheet's Save both learn, the latter when Save runs on a review row whose `sourceHash` is non-null and whose category changed.
  - `TransactionsNotifier.edit` for that case calls the command, which runs `updateManual(approve: true)` plus the upsert and the backfill in the one transaction.
  - Every other edit is unchanged.
- **Decision (2026-11-12): move waiting cards.** When a rule is upserted, every other `status = review` row whose `merchantKey` matches moves to the rule's category in the same transaction, through `TransactionRepository.setCategoryForReview(ids, categoryId)`, which updates only rows still in `review`.
  - The command picks the ids in domain code from the review rows.
  - `auto`, `manual` and `ignored` rows are never touched.
- **Merchant key:** `merchantKey(String merchant)` is a pure function in `lib/domain/ledger/rules/` that applies `foldCase` to the merchant after trimming it and collapsing its whitespace.
  - `learnableMerchantKey(Transaction t, List<Bank> registry)` returns null when:
    - the row is not imported (`sourceHash == null`);
    - the merchant is `Unknown`;
    - the merchant's key equals any registry bank name's key.
  - In those cases the category still changes, but no rule is stored.
- **Import:** `resolveImportCategoryId` gains a `rules` input. A rule whose category exists and is unarchived wins; otherwise the slug rule applies as today. Status (auto or review) is unchanged (AD-9). This applies to both `SmsImportNotifier._importPage` and `PasteSmsCommand.paste`.
- **Picker:** a `showAppSheet` sheet built from the existing `TransactionCategoryChip`. It shows unarchived categories plus the row's current category; categories with an active budget come first, then the rest, each group sorted by name. All text comes from `AppLocalizations`.
- **Card:** the chip sits outside the summary `Semantics` node and is a 48dp-or-larger button labelled with the category name. The meta line keeps the date only.

**Never:** change the AD-9 parser, slugs, the confidence or auto/review status; add `merchant_rules` to `backupRequiredTables` (v2 backups lack it, and the migration creates it); learn from manual rows; approve on pick; edit `ARCHITECTURE-SPINE.md` (a deferred entry records the new owner row for the Structural Seed).

## I/O & Edge-Case Matrix

| Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----------|--------------|---------------------------|----------------|
| Pick a category | Review row "Groww", Transfers → Investments | row category = Investments, status review; rule `groww`→Investments upserted | write fails → snackbar "Couldn't change the category. Try again.", nothing changes |
| Next import | rule `groww`→Investments; new SMS from "GROWW " | categoryId = Investments; status per AD-9 | — |
| Rule category archived | rule → archived category | parser slug used | — |
| Category deleted | category with rules, no transactions | rules cascade-deleted | — |
| Bank-name or Unknown merchant | merchant "HDFC Bank" | category changes, no rule | — |
| Re-pick | existing rule `groww` | rule updated to the new category | — |
| Backfill | 3 review rows "Groww", 1 manual "Groww"; pick on one | all 3 review rows → Investments; manual row unchanged | all-or-nothing |
| Edit sheet Save | review SMS row, category changed | approved (manual) + rule upserted + waiting rows moved | save error shown in sheet as today |
| Remove rule | Merchant rules screen, confirm | rule deleted; existing rows unchanged | failure snackbar |

</frozen-after-approval>

## Code Map

- `lib/ui/widgets/review_card.dart:27,74-134,176-195` -- the card; add `onCategoryTap` and the chip outside the summary Semantics node; add a `categoryKey(id)` key.
- `lib/ui/screens/inbox/inbox_screen.dart:68-110,160-201` -- the handlers; add `_pickCategory` with the `_busy` guard and the failure snackbar.
- `lib/ui/screens/transaction_sheet/transaction_sheet_parts.dart:193` -- reuse `TransactionCategoryChip`.
- `lib/ui/widgets/sheets/app_sheet.dart:26`, `lib/ui/screens/settings/currency_sheet.dart:15`, `settings_sheet_parts.dart:11,19` -- the pattern for a picker sheet that returns a value.
- `lib/state/budget/budgets_provider.dart:185` -- copy the `budgetableCategoriesProvider` pattern for `budgetedCategoryIdsProvider` (the active budgets' categoryIds).
- `lib/state/categories/categories_provider.dart:20,26` -- `categoriesProvider` and `activeCategoriesProvider`.
- `lib/data/repositories/transaction_repository.dart:78,293` -- the `setStatus`/`updateManual` style; add `setCategory(id, categoryId)`, which writes only `categoryId`, throws `DataError` when the row is missing, and returns the row as it was before.
- `lib/data/repositories/sender_repository.dart:22-110` -- the pattern for the new `merchant_rule_repository.dart` (`watchAll`, `getAll`, `upsert`, `remove`, `_guard`).
- `lib/data/db/tables/`, `lib/data/db/app_database.dart:59-68` -- the new table, `schemaVersion`, `stepByStep(from2To3)` with `m.createTable`.
- `lib/domain/ledger/rules/import_category.dart:9`, `ledger_filter.dart:8` (`foldCase`) -- resolution and the key rule.
- `lib/state/sms/sms_import_notifier.dart:314-375`, `lib/state/sms/paste_sms_command.dart:58` -- read the rules once per page or paste, and pass them in.
- `lib/state/sms/senders_provider.dart:68-124`, `lib/ui/screens/senders/*`, `lib/ui/shell/registrations.dart:36,85` -- the list-and-remove screen pattern; register at `YouOrder.merchantRules = 35`.
- `test/data/db/schema_test.dart:15`, `test/data/backup/backup_service_test.dart:16`, `test/drift/default/` -- table lists and migration tests to extend.
- `test/ui/screens/inbox_screen_test.dart:266` -- it checks the category in the meta line and must move to the chip.

## Tasks & Acceptance

**Execution:**
- [x] `lib/data/db/tables/merchant_rules.dart`, `app_database.dart` -- add the table and v3 migration; run make-migrations and build_runner.
- [x] `lib/domain/ledger/model/merchant_rule.dart`, `lib/domain/ledger/rules/merchant_key.dart`, `import_category.dart` -- add the model, `merchantKey`/`learnableMerchantKey`, and rules-aware resolution.
- [x] `lib/data/repositories/merchant_rule_repository.dart`, `transaction_repository.dart` -- add the repository, `setCategory`, `setCategoryForReview` and a `review`-rows read.
- [x] `lib/state/commands/recategorize_command.dart`, `lib/state/merchant_rules/merchant_rules_provider.dart`, `lib/state/budget/budgets_provider.dart` -- add the command (pick and edit-approve modes, with the backfill), the providers and the remove command, and `budgetedCategoryIdsProvider`.
- [x] `lib/state/transactions/transactions_provider.dart:176` -- route the learning case of `edit` through the command, and keep `_markUserEdit`.
- [x] `sms_import_notifier.dart`, `paste_sms_command.dart` -- pass the rules into resolution.
- [x] `review_card.dart`, `inbox_screen.dart`, `lib/ui/screens/inbox/category_picker_sheet.dart` -- add the chip and the picker.
- [x] `lib/ui/screens/merchant_rules/{merchant_rules_screen,register_merchant_rules}.dart`, `registrations.dart` -- add the screen and its You section.
- [x] `lib/l10n/app_en.arb` -- add the strings; run `flutter gen-l10n`.
- [x] tests -- domain rules (matrix rows), repository (in-memory drift, cascade), command atomicity, import with rules, migration v2→v3, the review card chip and picker order, and the Merchant rules screen; update the schema and backup table lists.
- [x] `deferred-work.md` -- add an entry to record `MerchantRuleRepository: merchant_rules` in the spine's Structural Seed.

**Acceptance Criteria:**
- Given a review card, when the user taps its category chip and picks a category, then the card shows the new category, stays in the Inbox, and Approve then counts it toward that category's budget bar.
- Given the picker, when it opens, then the categories with an active budget are listed before the others and the current category is selected.
- Given a learned rule, when the user removes it on the Merchant rules screen, then the next import from that merchant uses the parser's slug again.
- Given a v2 database, when the app opens, then it migrates to v3 with every existing row intact and `merchant_rules` empty.

## Implementation Notes

- Implemented by a fresh subagent from this spec, then checked against the diff from `a109185`. `flutter analyze` reports 0 issues, and `flutter test` passes 2072 tests with Flutter's `dart-sdk/bin` first on PATH.
- `resolveImportCategoryId` takes optional `merchant:` and `rules:`, so existing callers are unchanged. `learnableMerchantKey` compares against registry bank *names*, which is the same string `parseSms` uses as the fallback merchant. It keeps its own copy of `kUnknownMerchant`, because the parser's constant is private.
- The Edit-sheet path learns from the original parsed merchant, not the edited name, so later imports match the key.
- The picker labels its groups ("With a budget" / "Other categories") only when at least one category has a budget.
- The new You section pushed Settings and About below the fold in tests. `test/support/you_scroll.dart` (`scrollYouTo`) scrolls to them in the affected tests.
- The generated `schema_v1.dart`/`schema_v2.dart` were restored after `make-migrations` rewrote only their line endings.

## Spec Change Log

## Review Triage Log

Pass 1 (blind, edge-case, verification-gap):

| # | Finding | Verdict | Evidence | Route |
|---|---------|---------|----------|-------|
| VG1 | No test edits an imported `auto`/`manual` row to a new category; dropping `review &&` in `edit` would go unnoticed | medium | `transactions_provider_test.dart:466` keeps the category; `recategorize_command_test.dart:241` has no `sourceHash` | patch (test) |
| VG2 / B7 | "a refused edit writes nothing" fails in `_validate` before `approveEdit`, so the edit-path rollback is untested | medium | `_validate` throws before the branch at `transactions_provider.dart:212` | patch (test) |
| VG3 | Ended budgets' exclusion from "With a budget" is untested | low | nothing in `test/` references `budgetedCategoryIdsProvider` | patch (test, a direct addition) |
| VG-o | The inbox "dismissing…" test never dismisses, and its last assertion compares the food id with itself | low | `inbox_screen_test.dart:538` | patch (test) |
| B2 | `kUnknownMerchant` copies the parser's private constant and no test ties them together | medium | `parse_sms.dart:24` vs `merchant_key.dart`; tests use the literal | patch (test parsing a no-merchant SMS) |
| B1 | `pick` writes before it checks the status; `setCategory` has no guard | false | the write is inside `_run`'s transaction and is rolled back; `pick` is `setCategory`'s only caller | reject |
| B3 / EH2 | Merchant rules screen shows an empty group while categories load or fail | low | `categoriesProvider` is a warm local stream; when it fails, the whole app is broken; the fix adds branches | reject |
| B4 | A rule pointing to an archived category looks active | low | only after archiving a category that has a rule; the fix adds UI state | reject |
| B5 | A pick has no Undo or snackbar for the moved cards | low | the moved cards show their new chip at once; a re-pick reverses it | reject |
| B6 / EH6 | The picker has no loading indicator, and its error state is untested | low | its providers are already loaded by the Inbox; loading lasts a frame | reject |
| B8 | `auto` rows never teach a rule | false | the intent scopes learning to review SMS and the Edit sheet on review rows | reject (raised with the user as a follow-up) |
| B9 / EH3 | Rules ignore direction, so credits (refunds, redemptions) follow the debit's category | false | by AD-5, credits subtract from the same category's net spend, so a refund landing in the same budget is the intended result | reject |
| B10 | `_remove` catches `on Object` | low | it matches `senders_screen.dart:89`, the pattern it was copied from | reject |
| B11 | Provider placement; the new `Set` rebuilds the picker on every snapshot | low | the rebuild is negligible; no harm named for the placement | reject |
| B12 | The picker can't create a category | low | outside the intent; Categories is one tab away | reject |
| B13 | The chip is hidden when the category is null | low | the FK rules out a missing category, and the meta line already hid it before this change | reject |
| B14 | A v3 manifest without `merchant_rules` passes validation; the rules' export round-trip is untested | low | every v3 database the app writes has the table (migration); `VACUUM INTO` copies the whole database | reject |
| B15 | Sorting uses `toLowerCase`, while keys use `foldCase` | low | cosmetic, non-ASCII only | reject |
| EH1 | A pick during a drain page misses rows imported later in that page | low | needs a pick to land inside a page import that takes milliseconds | reject |
| EH4 | `approveEdit` learns from a stale snapshot that is no longer review | false | the sheet is modal; nothing changes a row's status while it is open | reject |
| EH5 | Remove after a cascade deletion shows a failure | low | the list re-emits on the cascade, so the row disappears first | reject |

## Design Notes

A rule is keyed on the parsed display merchant, which is the same string `_insertImport` stores, so resolving at import and learning on re-pick use the same key. The FK cascade keeps `CategoryRepository.delete` from writing `merchant_rules` (AD-3). Deletion is allowed only for categories that no transaction references, so the cascade removes only rules that point to unused categories.

## Verification

**Commands:**
- `dart run drift_dev make-migrations` -- expected: v3 snapshot, steps and tests generated
- `flutter gen-l10n` -- expected: `lib/l10n/` regenerated
- `flutter analyze` -- expected: zero issues
- `flutter test` -- expected: all pass (Flutter's `dart-sdk/bin` first on PATH)

**Manual checks:**
- On a device, pick Investments on a Groww review card, Approve it, and check that the Investments bar drops; then paste the same SMS again and check that it lands in Investments.
