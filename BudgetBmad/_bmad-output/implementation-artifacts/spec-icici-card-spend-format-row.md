---
title: 'ICICI card-spend format row'
type: 'bugfix'
created: '2026-11-04'
status: 'done'
baseline_commit: '14a1b51165d6ebdd6ce1e1e55ea34523c9c93b69'
route: 'dispatch'
review_loop_iteration: 0
context: []
---

<frozen-after-approval reason="human-owned intent — do not modify unless human renegotiates">

## Intent

**Problem:** ICICI's card-spend alert (`INR … spent using ICICI Bank Card XX… on … on <MERCHANT>. Avl Limit: INR …`) parses only through the generic patterns. They read no merchant after "on", so it imports as "ICICI Bank Limited" at confidence 0.45, and every card spend waits for review. Neither it nor the ICICI UPI debit to a merchant payee (fixed by `spec-icici-upi-debit-format-row.md`) has a real-message test, so a later change could stop either being captured without any test failing.

**Approach:** Add one ICICI card-spend `FormatRow` (data, AD-9), and add both real 2026-11-03 messages, redacted, as cases in `test/fixtures/sms/icici.yaml`. ICICI stays `generic`.

## Boundaries & Constraints

**Always:**
- The row is the second entry in `icici.formats`: direction debit; groups for currency (`INR`), amount, card digits (account) and merchant; no reference group; whitespace-tolerant like the UPI row.
- It needs `INR`, so a foreign-currency card spend falls through to the generic patterns as today.
- The fixture senders are the real headers: `BP-ICICIT-S` for the card case and `AX-ICICIT-S` for the Blinkit case (decided 2026-11-04). Both end in `-S`, so `suffixes` stays `[S]`.
- Redaction follows the first ICICI spec: the card digits (in `Card XX…` and `SMS BLOCK …`, the same new digits), the account digits (`XX581`, the replacement the first ICICI case uses for this account), the UPI reference (12 other digits) and the `Avl Limit` value (a different value in the same format). Public merchants (`ZOMATO LIMITED`, `Blinkit`), amounts, dates, wording and ICICI's helpline numbers stay exact.

**Never:**
- the real card, account or reference digits or the real limit in any committed file, this spec included;
- changes to `parse_sms.dart`, the generic patterns, `generic.yaml` or the UPI row;
- flipping ICICI to `verified` (there is still no credit sample);
- touching `sprint-status.yaml`.

## I/O & Edge-Case Matrix

| Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----------|--------------|---------------------------|----------------|
| ICICI card spend | `BP-ICICIT-S` + the card fixture body | debit, 16364 INR minor, merchant `Zomato Limited`, card `4417`, category `food`, confidence 0.95 (decided 2026-11-04: counted at once when auto-add is on) | — |
| ICICI UPI debit to a merchant | `AX-ICICIT-S` + the Blinkit fixture body | debit, 10800 INR minor, merchant `Blinkit`, category `groceries`, confidence 0.95 (the UPI row) | — |
| Foreign-currency card spend | `USD … spent using ICICI Bank Card …` | row skipped; generic result unchanged | — |
| Everything else | every other fixture and `generic.yaml` case | unchanged | the existing tests fail |

</frozen-after-approval>

## Code Map

- `lib/domain/parsing/model/banks.dart` -- `icici.formats` holds the UPI row. Add the card row after it, with a placeholder-only comment quoting the shape and why generic misreads it. The header says icici "carries a format row": make it plural.
- `lib/domain/parsing/rules/parse_sms.dart:104-108` -- the generic merchant patterns need `at`/`from`, so "on ZOMATO LIMITED" gives no merchant and the bank's name is used (`:323-324`). Read only.
- `test/fixtures/sms/icici.yaml` -- one case today; append two in the same style and make the header comment describe all three.
- `test/domain/parsing/parse_sms_test.dart` -- `ICICI UPI debit row` and `ICICI row skipped for a body without its credited UPI tail` are the style for the card-row matrix test.

## Tasks & Acceptance

**Execution:**
- [x] `test/fixtures/sms/icici.yaml` -- append the two redacted cases (Design Notes) with `amountMinor`, `currency`, `direction`, `band`, `merchant` and `category`; update the header comment -- regression evidence for both.
- [x] `lib/domain/parsing/model/banks.dart` -- add the card row (Design Notes) and update the header wording -- the fix.
- [x] `test/domain/parsing/parse_sms_test.dart` -- add the matrix test `ICICI card spend row`: the card body gives the full `ParsedSms` from `ICICIT`; with `INR 163.64` changed to `USD 12.00`, it equals the parse against a registry whose `icici` entry has `formats: []` (non-null) -- covers the matrix rows the fixture can't.

**Acceptance Criteria:**
- Given the three `icici.yaml` cases, when `flutter test test/domain/parsing` runs, then all pass, and without the card row the card case fails on its merchant.
- Given the committed diff, when scanned for the real card, account and reference digits and the real limit (from the conversation, never written down), then none appears.
- Given `flutter analyze` and `flutter test`, when they run, then there are zero issues and every test passes.

## Implementation Notes

- A fresh subagent implemented the three tasks, fixtures and test first: before the row, the card case and the new test failed with "ICICI Bank Limited" at 0.45. Beyond the task text, it added doubled-space and line-break checks to `ICICI card spend row`, and moved the row-less registry into a shared `withoutRows(bankId)` test helper, now used by the UPI skip test too.
- Without the card row the card case still fails, but on its band (0.45 is `review`) before its merchant: `expectCase` checks the band first. The new matrix test shows the merchant.
- Matrix audit: the Blinkit row expects exactly 0.95, and the fixture only checked the band, so `confidence: 0.95` was added to that case.
- Redaction: a word-by-word comparison with the real messages shows only the card digits (twice) and the limit differ in the card case, and only the account digits (twice) and the UPI reference in the Blinkit case. A scan of the diff and the working tree finds none of the real values.
- Gate (Flutter 3.47.7, Flutter's Dart first on PATH): `dart format` changed nothing; `flutter test test/domain/parsing` passed 159; `flutter analyze` found no issues; `flutter test` passed all 2018. A name-filtered run lists `bank fixtures …icici.yaml` and the three ICICI matrix tests as passed.
- Review patches, applied by the same subagent. The card row's merchant group is now `([\s\S]+?)` where Design Notes show `(.+?)`, so a line break inside the merchant name no longer skips the row; the UPI row is unchanged. `ICICI card spend row` also covers `ZOMATO\nLIMITED`, `INR 1,163.64` and `AMAZON PAY INDIA PVT. LTD`, checking the full `ParsedSms` for each. Written test-first: the line-break variant failed with the old row ("ICICI Bank Limited" at 0.45).
- Gate after the patches: `dart format` changed nothing; `flutter test test/domain/parsing` passed 159; `flutter analyze` found no issues; `flutter test` passed all 2018. A name-filtered run lists `bank fixtures …icici.yaml` and the three ICICI matrix tests as passed. A rescan finds none of the real values.

## Spec Change Log

## Review Triage Log

### 2026-11-04 — Review pass
- verdicts: 12 findings — high 0, medium 1, low 9, false 1, maybe-false 1
- findings:
  - `low` `patch` (verification-gap other 1, edge 1, blind 1; one root cause) The card row's merchant group `(.+?)` does not match a line break, so a reflowed body with a break inside the merchant name skips the row and imports as "ICICI Bank Limited" at 0.45 (AD-9: SMS apps reflow notification text). The fix is `([\s\S]+?)`; `_titleCase` collapses the break. The UPI row's payee group has the same gap, but this story's intent forbids changing that row, so it is deferred.
  - `low` `patch` (verification-gap 1, pre-verified; blind 2; one root cause) Every card-row test uses `163.64`, so narrowing the amount group to drop commas passes every test, and card spends of INR 1,000 or more would fall back to the misread.
  - `low` `patch` (blind 3) No test merchant contains a dot, so loosening the `\.\s+Avl\s+Limit\b` ending (which lets `PVT. LTD` stay whole) passes every test.
  - `maybe-false` `reject` (edge 2) A merchant group of only whitespace gives the bank's name at 0.95. That needs a card alert with no merchant, which no source shows exists. If it were true it would only be low.
  - `low` `reject` (edge 3) A sentence between the merchant and "Avl Limit" would end up in the merchant. That wording is unobserved and the effect is cosmetic, and the proposed guard (no `. ` inside the merchant) would break `PVT. LTD`.
  - `false` `reject` (edge 4) A refund would be booked as a debit. A body the row matches says "INR … spent using ICICI Bank Card", which is a debit by its own wording, while a refund alert uses other wording and never reaches the row. The guard would also edit `parse_sms.dart`, which the intent forbids.
  - `low` `reject` (edge 5) The AC says the card case fails "on its merchant", but it fails on its band first. The fix would edit this spec's AC, and Implementation Notes already record it.
  - `low` `reject` (blind 4) `withoutRows` returns the registry unchanged for an unknown bank id. That only matters if `icici`'s stable id were renamed and the row regressed at the same time, and the guard adds complexity.
  - `medium` `defer` (blind 5) Card spends now count automatically, and a card bill paid from a captured account is another debit, so `totalsFor` (every counted debit, any category) counts the spending twice. This predates the change, because the v1 model has no transfers (the spine defers "account transfers, an accounts entity"). Approving card spends by hand gives the same result.

## Design Notes

Redacted bodies:

- card: `INR 163.64 spent using ICICI Bank Card XX4417 on 03-Nov-26 on ZOMATO LIMITED. Avl Limit: INR 2,14,580.40. If not you, call 1800 2662/SMS BLOCK 4417 to 9215676766.`
- UPI: `ICICI Bank Acct XX581 debited for Rs 108.00 on 03-Nov-26; Blinkit credited. UPI:628512345602. Call 18002662 for dispute. SMS BLOCK 581 to 9215676766.`

The row, checked in a scratch run: the real and redacted card bodies give `Zomato Limited`, the card digits and `food`, also with doubled spaces. The UPI bodies, the `generic.yaml` ICICI bodies and a USD card spend are unchanged.

```dart
pattern:
    r'\b(INR)\s*(\d[\d,]*(?:\.\d+)?)\s+spent\s+using\s+ICICI\s+Bank\s+Card'
    r'\s+XX(\d+)\s+on\s+\S+\s+on\s+(.+?)\.\s+Avl\s+Limit\b',
// currency 1, amount 2, account 3, merchant 4
```

## Verification

**Commands:**
- `flutter test test/domain/parsing` -- expected: all pass; `bank fixtures` runs `icici.yaml` with three cases
- `flutter analyze` -- expected: No issues found
- `flutter test` -- expected: all pass (Flutter's `bin/cache/dart-sdk/bin` first on PATH)

**Manual checks:**
- Compare each new fixture body with its message in the conversation: only the redacted tokens differ.
