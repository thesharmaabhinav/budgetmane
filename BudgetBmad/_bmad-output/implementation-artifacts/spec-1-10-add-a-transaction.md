---
title: 'Story 1.10: Add a transaction'
type: 'feature'
created: '2026-10-18'
status: 'done'
route: 'dispatch'
baseline_commit: '746365fb3e33f6d89e9667d6b6322fc2a92a3e7e'
review_loop_iteration: 0
context:
  - '{project-root}/_bmad-output/implementation-artifacts/epic-1-context.md'
  - '{project-root}/_bmad-output/planning-artifacts/ux-designs/ux-BudgetMane-2026-10-15/DESIGN.md'
---

<frozen-after-approval reason="human-owned intent — do not modify unless human renegotiates">

## Intent

**Problem:** Nothing writes the `transactions` table and Home has no FAB, so the user can't log any spending.

**Approach:**
- Add a validated `Transaction` model, an exact amount parser, and `TransactionRepository` as the only writer of `transactions` (manual add only).
- Add a Home FAB that opens the Transaction sheet (direction, amount, currency, merchant, category, date, and a converted amount for foreign currencies).
- Fill Home's `recent` slot with the latest transaction rows.

**Decisions (human, 2026-10-18):**
1. Keep the full spec (about 2,700 tokens): adding and seeing the added row are one goal.
2. No category is preselected. Saving without one shows `ledgerCategoryEmpty` under the field.
3. Currency is chosen in a picker over `Iso4217.codes`, reusing the currency sheet with a sheet-specific title and no keep-currency notice. An invalid code is rejected only by the model.
4. The `recent` slot shows the latest 5 rows. With an empty ledger it shows `ledgerRecentEmpty`: "Nothing logged yet. Add one."

## Boundaries & Constraints

**Always:**
- The `Transaction` constructor throws a typed `DomainError` for amount ≤ 0, a blank merchant (trimmed), a converted amount ≤ 0, or a converted amount in the same currency as the amount. `Money` already throws `InvalidCurrencyError`.
- Amount text parses exactly, never through `double`: digits with an optional `.` and fraction. More fraction digits than the currency's exponent (JPY 12.5) throws `TooManyDecimalsError`; anything else malformed, empty or zero throws `InvalidAmountError`.
- Manual add stores `origin = manual`, `status = manual`, `sourceHash = null`, a UUID v4 id, and `createdAt = clock.nowUtcMs()`.
- The converted amount is always in the default currency. Rate mode uses Story 1.3's `convert(amount, rate, defaultCurrency)`; charged mode parses the text in the default currency. Only the resulting `Money` is stored. Switching back to the default currency clears it.
- The date picker's last date is today (local). Picking today stores now; picking an earlier day stores that local day at now's local time of day (a pure rule in `domain/time/rules/`).
- Validation runs on Save; each message is localized and sits under its field; the sheet stays open and nothing is written.
- Rows: category dot in the category's color (archived categories included, unknown falls back), merchant in `headline`, local date in `meta`, right-aligned `moneyRow` amount: `−₹450` in `debit`, `+₹2,000` in `credit`, via `NumberFormat.currency(name: currency)`. TalkBack reads "spent ₹450 at Swiggy" / "received ₹2,000 from Acme".
- ARB keys prefixed `ledger*`. Phosphor icons, theme tokens, 48dp targets, `Semantics`, focus starting on the amount.

**Never:**
- A schema change, edit, delete, swipe, "See all" or status chips (Stories 1.11–1.12; no dead buttons).
- Editing shell files (`lib/ui/shell/**`) beyond one `registerTransactions(r)` line in `registrations.dart`.
- Storing a rate, or summing across currencies.

## I/O & Edge-Case Matrix

| Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----------|--------------|---------------------------|----------------|
| Happy INR | Debit, `450`, INR, "Swiggy", Food, today | row `Money(45000, INR)`, no converted | N/A |
| Zero / negative / junk | `0`, `-5`, `1.2.3`, empty | nothing saved | `InvalidAmountError` → `ledgerAmountInvalid` |
| JPY decimals | `12.5` JPY | nothing saved | `TooManyDecimalsError` → `ledgerAmountTooManyDecimals` |
| Blank merchant | `"   "` | nothing saved | `EmptyMerchantError` → `ledgerMerchantEmpty` |
| USD by rate | `10` USD, rate `83.125`, default INR | converted `Money(83125, INR)` | N/A |
| USD by charged | `10` USD, charged `831.50` | converted `Money(83150, INR)` | N/A |
| Rate empty / 0 | USD, rate `` or `0` | nothing saved | `ledgerConvertedInvalid` |
| Back to default | USD with rate, then INR | converted null | N/A |
| Drift failure | insert throws | sheet stays open, inline `ledgerSaveFailed` | `DataError` |

</frozen-after-approval>

## Code Map

- `lib/data/db/tables/transactions.dart` -- columns match the model; no change. `categoryId` is an FK with `PRAGMA foreign_keys = ON`.
- `lib/domain/money/model/money.dart`, `iso4217.dart`, `rules/convert.dart` -- reuse; `Money.exponent`, `Iso4217.minorUnits`, `convert` throws `InvalidRateError`.
- `lib/domain/errors/model/*.dart` -- one error per file, `final class X extends DomainError` with `toString`.
- `lib/domain/time/rules/local_time.dart` -- `localWallClock`, `localMidnightUtcMs`; build the occurred-at rule on these.
- `lib/data/repositories/category_repository.dart` -- copy `_guard` and the `Companion.insert` style.
- `lib/state/categories/categories_provider.dart` -- provider and notifier pattern; `activeCategoriesProvider` for the picker, `categoriesProvider` (all) for row colors.
- `lib/state/settings/settings_provider.dart` -- `settingsProvider` gives `defaultCurrency`. `lib/state/clock_provider.dart` gives `clockProvider`.
- `lib/ui/screens/home/home_screen.dart` -- wrap the list in a `Stack` with `AddFab` bottom-right above the nav pill (mockup: right 24, bottom 96 plus gesture inset); list bottom padding becomes `AppSpacing.fabClearance`.
- `lib/ui/widgets/buttons/add_fab.dart`, `primary_button.dart`, `secondary_button.dart`, `sheets/app_sheet.dart` (`showAppSheet`, `isScrollControlled`), `screens/settings/settings_sheet_parts.dart` (`SettingsSheetTitle`, `settingsSheetPadding`, `SettingsOptionRow`), `screens/settings/currency_sheet.dart` -- reuse.
- `lib/ui/screens/categories/category_sheet.dart` -- inline-error text field style to copy.
- `lib/ui/theme/category_palette.dart` (`resolve`), `category_icons.dart` (`resolve`), `app_colors.dart` (`debit`, `credit`), `app_typography.dart` (`moneyRow`, `headline`, `meta`, `labelCaps`).
- `lib/ui/shell/shell_entries.dart` -- `HomeSlot.recent`; `r.homeSlots.register`.
- `test/support/test_database.dart`, `fixed_clock.dart` (`FixedClock`, `ist`, `localMs`), `test/ui/shell/shell_harness.dart`.

## Tasks & Acceptance

**Execution:**
- [x] `lib/domain/ledger/model/transaction.dart` (+ `transaction_direction.dart`, `transaction_origin.dart`, `transaction_status.dart`) -- `Transaction{id, direction, amount, converted?, merchant, categoryId, occurredAt, createdAt, origin, status, sourceHash?, rawBody?, sender?, senderKey?}`, validating per Always, with `==`/`hashCode`.
- [x] `lib/domain/errors/model/` -- `InvalidAmountError`, `TooManyDecimalsError`, `EmptyMerchantError`, `InvalidConvertedAmountError`.
- [x] `lib/domain/money/rules/parse_money.dart` -- `parseMoney(text, currency)` (trims; exact).
- [x] `lib/domain/time/rules/occurred_at.dart` -- `occurredAtFor(year, month, day, clock)`, never after now.
- [x] `lib/data/repositories/transaction_repository.dart` -- `watchRecent(limit)` (occurredAt desc, then createdAt desc) and `addManual({direction, amount, converted, merchant, categoryId, occurredAt, createdAtUtcMs})`, guarded.
- [x] `lib/state/transactions/transactions_provider.dart` -- `transactionRepositoryProvider`, `recentTransactionsProvider`, and `TransactionsNotifier.add(...)` that reads the clock, builds `occurredAt` from the picked local date, and converts the rate. Expose each row's local wall-clock `DateTime` so `ui/` formats with `DateFormat` without importing rules.
- [x] `lib/ui/screens/transaction_sheet/transaction_sheet.dart` (+ parts) -- the sheet per Always and the matrix.
- [x] `lib/ui/widgets/transaction_row.dart`, `lib/ui/screens/home/recent_slot.dart`, `register_transactions.dart` -- the row, the `recent` slot with a `labelCaps` "Recent" header, and its registration.
- [x] `lib/ui/screens/home/home_screen.dart`, `lib/ui/shell/registrations.dart` -- FAB and one registration line.
- [x] `lib/l10n/app_en.arb` -- `ledger*` keys (sheet labels, Debit/Credit, Enter rate / Enter charged amount, rate hint "1 {from} = ? {to}", errors, Recent, TalkBack `ledgerRowSemantics` select on direction, FAB label); run `flutter gen-l10n`.
- [x] Tests: `test/domain/money/parse_money_test.dart`, `test/domain/ledger/transaction_test.dart`, `test/domain/time/occurred_at_test.dart` (IST and a DST gap), `test/data/repositories/transaction_repository_test.dart`, `test/state/transactions/transactions_provider_test.dart` cover the matrix; `test/ui/screens/transaction_sheet_test.dart` and `home_recent_test.dart` cover the ACs.

**Acceptance Criteria:**
- Given Home, when the user taps the FAB, then the sheet opens with Debit selected, the default currency, today's date, and focus on the amount.
- Given the date picker, when it opens, then no date after today is selectable.
- Given USD while the default is INR, when it is selected, then a "Converted amount" row with an "Enter rate / Enter charged amount" switch appears; switching back to INR removes it.
- Given a valid entry, when Save is tapped, then the sheet closes and the row is first in Home's recent list, and the stored row has `origin = manual`, `status = manual`, null `sourceHash`, a v4 id and `createdAt` from the clock.
- Given a debit of ₹450 at Swiggy, when TalkBack focuses the row, then it reads "spent ₹450 at Swiggy"; the amount shows "−₹450" in `debit` with tabular figures.
- Given the sheet and Home, when checked with `androidTapTargetGuideline`, `labeledTapTargetGuideline` and a text scale of 2.0, then they pass with no overflow.
- Given `flutter analyze` and `flutter test`, when they run, then zero issues and all tests pass.

## Implementation Notes

- **Implemented by a subagent** and checked here against the diff:
  - `flutter analyze` reports no issues.
  - `flutter test` passes 384 tests.
  - `flutter gen-l10n` leaves the committed output unchanged.
- **Choices the spec left open:**
  - `TransactionsNotifier.add` throws one `TransactionInputError` (in `state/`) that carries every refused field, so one Save shows every inline message. Storage failures stay `DataError` and show `ledgerSaveFailed` inline with the sheet open.
  - Every converted-amount failure shows `ledgerConvertedInvalid`, including a malformed charged amount and a rate that rounds to 0.
  - Whole amounts drop the fraction ("−₹450"); others show every minor digit ("₹831.50"). The symbol comes from `NumberFormat.simpleCurrency`, because `NumberFormat.currency(name:)` alone prints "INR450". Display formatting goes through `double`; nothing stored does.
  - The row's second line is "date · category name" (`ledgerRowMeta`), so the dot's color is never the only signal. At a large text scale a long amount moves under the merchant.
  - Amount input is strict: `.5`, `5.`, `+5`, `1,000` and `12.50` JPY are refused.
  - Categories are an inline wrap of chips, not a separate sheet.
  - `localMidnightUtcMs` now delegates to a new `localWallClockToUtcMs`, which `occurredAtFor` also uses. Its behavior is unchanged.
  - The row widget is `TransactionTile`, because drift already generates `TransactionRow`.
  - `CurrencySheet` takes an optional `title`; with one, the keep-currency notice is hidden.
- **Review patches (triage #1–5):** every currency change clears the converted input; the model stores the trimmed merchant; `ledgerMerchantEmpty` reads "Add who you paid or who paid you."; new tests pin the picker's title and missing notice and the unknown-category row. After the patches, `flutter analyze` is clean and `flutter test` passes 387 tests.
- **Test quirk:** a stale `flutter_tester` process can hold `sqlite3.dll` and block the next run. Stop it if a run fails to delete that file.

## Spec Change Log

## Review Triage Log

| # | Layer | Finding | Verdict | Route | Evidence |
|---|---|---|---|---|---|
| 1 | verification-gap, blind | No test checks that the transaction currency picker shows its own title and hides the keep-currency notice | medium | patch | Filed evidence: only the settings tests assert the notice, and only that it is present. Dropping the `title == null` guard fails nothing. |
| 2 | verification-gap | No test pins `TransactionTile`'s unknown-category fallback | low | patch | Filed evidence: no test builds a tile with a null category, which happens while categories load. The fix is one widget test. |
| 3 | edge | Switching between two foreign currencies keeps the old rate or charged amount | medium | patch | `_pickCurrency` clears `_converted` only when the new code is the default, so a USD rate is saved for EUR. The fix is a direct correction. |
| 4 | blind | The `Transaction` constructor checks a trimmed merchant but stores it untrimmed | low | patch | `checkMerchant`'s result is discarded; only `addManual` trims, so Epic 3 imports would persist padding. The fix is a direct correction. |
| 5 | blind | `ledgerMerchantEmpty` ("Add who it was with.") is unclear | low | patch | Shown on every blank-merchant Save. The fix is a copy change. |
| 6 | edge, blind | Comma decimal separators are refused | maybe-false | defer | Depends on whether Android keyboards emit `,` for `numberWithOptions(decimal: true)` in comma locales. Settle on a device; medium if true. |
| 7 | edge | With an invalid amount, an empty rate isn't reported in the same Save | low | reject | It shows on the next Save, and the fix adds a branch to rate validation. |
| 8 | edge, blind | A sheet left open past midnight dates the entry yesterday | low | reject | Rare, and the fix adds a touched-date flag. |
| 9 | edge, blind | A Dart `Error` from `add` leaves Save disabled | false | reject | An `Error` is a bug and should surface; the sheet can still be dismissed. Story 1.9 settled the same finding. |
| 10 | edge | `addManual` can throw an unlisted `DomainError` | false | reject | The notifier parses and validates every constructor rule first, and the picker offers only valid codes, so none is reachable. |
| 11 | edge, blind | One invalid stored row errors the recent stream | low | reject | Every write path validates; only a corrupt DB holds such a row. Story 1.9 rejected the same for categories. |
| 12 | edge, blind | `RecentSlot` shows nothing while loading or on a stream error | low | reject | Local drift stream errors are unlikely, and the fix adds a branch and an ARB key. Story 1.9 rejected the same. |
| 13 | edge, blind | `formatMoney` goes through `double` for fractional amounts | low | reject | Display only; digits go wrong only above 2^53 minor units (about ₹90 trillion). Exact formatting needs a custom formatter. |
| 14 | edge, blind | A category archived or deleted while the sheet is open is still saved | false | reject | The sheet is modal, so the Categories screen can't be reached while it is open. |
| 15 | edge | The default currency can change while the sheet is open | false | reject | The sheet is modal, so Settings can't be reached while it is open. |
| 16 | blind | No guidance when no categories are active | false | reject | The last unarchived category can't be archived or deleted (Story 1.9), so the picker is never empty after seeding. |
| 17 | blind | Overflow and charged-amount decimal errors show the "above 0" converted message | low | reject | Needs 3+ decimals in INR or an amount past 64 bits; a per-cause message adds branches and keys. |
| 18 | blind | Rows don't show the converted amount | low | reject | Neither the story nor UX-DR12 asks for it, and it adds row UI. |
| 19 | blind | TalkBack hears less than the visible row (no date or category) | low | reject | The spec sets the sentence ("spent ₹450 at Swiggy"); changing it edits this build's spec. |
| 20 | blind | `formatMoney` builds `NumberFormat`s on every row build | low | reject | Five rows on Home; no measurable cost. |
| 21 | blind | Showing the keep-currency notice depends on `title == null` | low | reject | No caller needs a titled default picker, and patch #1 pins the current behavior. |
| 22 | blind | The merchant field's Done action doesn't save or move focus | low | reject | Cosmetic; Done closes the keyboard as on other sheets. |
| 23 | blind | `ledgerRowSemantics` has an unused `other` branch | false | reject | ICU `select` requires an `other` case. |

## Design Notes

- **Wall-clock `DateTime` for display:** `ui/` can't import `domain/**/rules/`, so the provider hands each row a `localWallClock` value; `DateFormat` reads its fields and ignores the instant.
- **Same time of day on backdated entries** keeps rows on one local day sorted in entry order and avoids a midnight that a DST gap can skip.

## Verification

**Commands:**
- `flutter gen-l10n` -- expected: regenerates without errors.
- `flutter analyze` -- expected: "No issues found!"
- `flutter test` -- expected: all pass, including `test/architecture_test.dart`.
