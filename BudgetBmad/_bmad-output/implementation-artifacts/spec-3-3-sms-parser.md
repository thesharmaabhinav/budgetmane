---
title: 'Story 3.3: SMS parser'
type: 'feature'
created: '2026-10-21'
status: 'done'
baseline_commit: '7bfdd552cd12a8093189366ccc0270a1661c8c64'
baseline_revision: '7bfdd552cd12a8093189366ccc0270a1661c8c64'
review_loop_iteration: 0
followup_review_recommended: true
context:
  - '{project-root}/_bmad-output/implementation-artifacts/epic-3-context.md'
warnings: ['oversized']
deferred:
  - summary: >-
      The bank-fixtures group in parse_sms_test.dart runs zero tests, and no bank format row is exercised by a real fixture.
    evidence: |-
      test/fixtures/sms holds only README.md and generic.yaml, and every bank in banks.dart has formats: [].
      A broken file filter would make the group silently run nothing. Close it when the first bank is verified (Story 3.12):
      assert the group is non-empty whenever any bank is verified, and that each case is parsed through the bank's rows.
    location: >-
      test/domain/parsing/parse_sms_test.dart (bank fixtures group)
    severity: low
---

<intent-contract>

## Intent

**Problem:** Nothing turns a bank SMS body into a transaction. Paste (Story 3.5) and capture (Story 3.9) both need one pure parser that gives the amount as exact `Money`, the direction, the merchant, a category slug and a confidence, and returns null for anything that isn't a transaction.

**Approach:** Port Kharcha's `parser.ts` (MIT) to one pure `parseSms(senderKey, body, registry)` in `domain/parsing/rules/`. It tries the sender's bank `FormatRow`s first, then the generic patterns, and the first match wins. Extend the generic patterns to cover UPI, card, NEFT/IMPS and ATM, debit and credit, with currency tokens and exact minor units. Prove it with YAML fixtures. Build Story 3.3 as written in `epic-3-import-from-bank-sms.md`; the spine wins on conflict.

## Boundaries & Constraints

**Always:**
- **The function:** `ParsedSms? parseSms(String? senderKey, String body, List<Bank> registry)` in `lib/domain/parsing/rules/parse_sms.dart`. It is pure, never throws, and catches any `DomainError` from `parseMoney` or `Money` as null. It imports only the Dart SDK and `domain/`.
- **The model:** `ParsedSms` in `lib/domain/parsing/model/parsed_sms.dart`, a `final class` with value equality, holding:
  - `Money amount`;
  - `TransactionDirection direction`;
  - `String merchant`;
  - `String categorySlug`, one of `kCategorySeeds`' slugs;
  - `double confidence`, between 0 and 1;
  - `String? accountLast4` and `String? reference`.
- **The threshold:** `const double autoAddThreshold = 0.9;` is defined once, in `parse_sms.dart`.
- **Order:**
  1. Reject non-transactions first: a body longer than 4000 characters, OTP wording or promotional wording (Kharcha's `otpPattern` and `promoPattern`).
  2. If `senderKey` is non-null and belongs to a bank in `registry`, try that bank's `formats` in order. Each is compiled as `RegExp(row.pattern, caseSensitive: false)`, as `FormatRow` documents. On the first match, read the groups the row names and use `row.direction` and `row.confidence`.
  3. Otherwise use the generic patterns.
- **Generic patterns:** Kharcha's logic ported faithfully, keeping its direction rule (debit words XOR credit words), contextual amounts over the balance, merchant extraction, account and reference patterns, `titleCase` and the confidence scoring (0.95 / 0.84 / 0.68 / 0.45, capped at 0.68 without a contextual amount). Extend it only as far as the fixture floor needs: NEFT/IMPS, ATM withdrawal, card spend and UPI wording.
- **Amounts:**
  - Strip the commas, then convert with `parseMoney`, so the result is exact and never goes through a `double`.
  - Accept up to the currency's exponent in decimals; more decimals means null.
  - A zero amount is null. An amount above 10,000,000 major units is null (Kharcha's cap).
- **Currency:**
  - No token means INR.
  - The aliases `₹`, `Rs`, `Rs.` and `INR` mean INR, and `US$` means USD. Matching is case-insensitive.
  - An uppercase three-letter code right before the amount in a contextual amount phrase (`spent USD 12.50`) is a currency when it is valid in `Iso4217`.
  - **Decision (Shiva, 2026-10-21, review):** an uppercase three-letter word that is not a valid code makes that phrase not-an-amount. The parser keeps looking for another valid amount, and returns null only when none is found. So `debited by XYZ 500.00` with no other amount is null, while `A/c XXX 4521 debited for Rs 640` parses Rs 640.
  - Words like `Ref`, `A/c` and `VPA` are never read as currencies.
- **Merchant:** an empty merchant becomes the name of the bank that owns `senderKey`, or `Unknown` when no bank matches. A non-empty merchant is title-cased as in Kharcha.
- **Category:** Kharcha's `categoryFor` keyword table, returning slugs: `food`, `groceries`, `travel`, `bills`, `shopping`, `health`, `entertainment`, or `kTransfersSlug` as the fallback.
- **Credit:** `CREDITS.md`'s existing Kharcha section names the parser port (`parse_sms.dart`) next to the categories. Ported files carry a one-line origin comment.

**Never:** `normalizeBody`, hashing, import, status or `autoAdd` decisions (Story 3.9); adding bank format rows or marking banks `verified`; a `double` anywhere on the money path; per-bank functions; changing `FormatRow`, `Bank` or `banks.dart`.

## I/O & Edge-Case Matrix

| Scenario | Input | Expected |
|---|---|---|
| Kharcha full debit | `A/C X3381 debited by INR 2,480.00 to VPA zomato@pay Ref 123456789012 on 04-10-2026` | INR 248000, debit, merchant `Zomato@Pay`, `food`, account `3381`, ref `123456789012`, 0.95 |
| Kharcha bare spend | `Rs. 92.50 was spent on your card` | INR 9250, debit, 0.45, merchant `Unknown` (no sender) |
| Paise and comma | `Rs.1,23,456.78 debited ...` | INR 12345678 |
| ₹ prefix | `₹500 credited to A/c XX12 ...` | INR 50000, credit |
| Foreign currency | `spent USD 12.50 on card XX1234 at AMAZON` | USD 1250, debit |
| Unknown currency | `debited by XYZ 500.00 ...` | null |
| Zero or too large | `INR 0 debited`, `INR 999999999 debited` | null |
| Ambiguous | `Rs 500 debited and then credited ...` | null |
| OTP, promo, balance-only | Kharcha's OTP and promo bodies; `Avl bal INR 8,000.00 in A/c XX12` | null |
| Bank row first | synthetic registry bank with key `TESTBK`, one row matching the body; `senderKey: 'TESTBK'` | the row's direction and confidence, even when the generic patterns would also match |
| Unknown sender with no merchant | `senderKey: 'ZZZZZZ'`, no merchant in the body | merchant `Unknown`, generic patterns used |
| Known bank with no merchant | `senderKey: 'HDFCBK'`, no merchant | merchant `HDFC Bank Limited` |
| Bad row | a synthetic row whose pattern doesn't compile, or whose group is out of range | skipped, no throw; falls through to the generic patterns |

</intent-contract>

## Code Map

- `D:\kharcha\mobile\src\lib\parser.ts` -- the source to port: the regexes (l.13-26), `titleCase`, `categoryFor` (Kharcha category names map to the slugs in `category_seed.dart`), `transactionDirection`, `isTransactionMessage`, `transactionAmount`, `transactionMerchant`, `transactionConfidence` and `parseBankSms`. Its JS `\b`, `/i` and `\p{L}` usage needs Dart's `unicode: true` where it uses `\p{…}`.
- `D:\kharcha\mobile\test\parser.test.mjs` -- the seven tests to port into fixtures, with the same amounts and directions, plus confidence and merchant where they assert them.
- `lib/domain/money/rules/parse_money.dart` -- `parseMoney(text, currency)`; it throws `InvalidAmountError`, `TooManyDecimalsError` or `InvalidCurrencyError`, all `DomainError`s.
- `lib/domain/money/model/iso4217.dart` -- `Iso4217.isValid` and `minorUnits`.
- `lib/domain/ledger/model/category_seed.dart` -- the slugs and `kTransfersSlug`.
- `lib/domain/parsing/model/bank.dart`, `banks.dart`, `format_row.dart` (Story 3.2) -- the registry; `FormatRow.pattern` is compiled case-insensitive, and its group indices are 1-based.
- `lib/domain/parsing/model/capture_status.dart` -- model style.
- `test/domain/parsing/bank_coverage_test.dart`, `test/fixtures/sms/README.md` -- YAML-loading style and the `<bankId>.yaml` schema (`sender, body, amountMinor, currency, direction, band`).
- `CREDITS.md` "Kharcha code" section (l.66-69) -- extend the sentence that names what was ported.

## Tasks & Acceptance

**Execution:**
- [x] `lib/domain/parsing/model/parsed_sms.dart` -- `ParsedSms` as in Always.
- [x] `lib/domain/parsing/rules/parse_sms.dart` -- `parseSms`, `autoAddThreshold` and the private ported helpers, with `categoryFor` exposed as `categorySlugFor(merchant, body)` for tests. Patterns are compiled once, as top-level `final`s.
- [x] `test/fixtures/sms/generic.yaml` -- `cases`: a list of `{name, format: upi|card|neft_imps|atm|other, sender?, body, amountMinor, currency, direction, band: auto|review, merchant?, category?}`; and `rejects`: a list of `{name, body}`.
  - At least one debit and one credit case each for `upi`, `card`, `neft_imps` and `atm`.
  - Cases covering commas, `Rs.`, `INR`, `₹` and paise.
  - The seven Kharcha tests ported as cases or rejects, with a `# Ported from Kharcha parser.test.mjs (MIT)` comment.
  - Rejects covering OTP, balance-only and promotional messages.
  - Write bodies in realistic Indian bank wording, with no real account numbers.
- [x] `test/domain/parsing/parse_sms_test.dart`:
  - Run every `generic.yaml` case through `parseSms(normalizeSender(sender) or null, body, banks)`. Assert `amountMinor`, `currency`, `direction` and `band` (`auto` iff confidence ≥ `autoAddThreshold`), plus `merchant` and `category` when given. Assert every reject is null.
  - Assert the fixture floor: per format, at least one debit and one credit.
  - Run every `test/fixtures/sms/<bankId>.yaml` (every `.yaml` except `generic.yaml`) the same way, with the bank's own sender.
  - Direct tests for each matrix row, including a synthetic `Bank` registry for the bank-row and bad-row cases.
  - A no-throw sweep over odd bodies (empty, 4001 characters, emoji, only digits, `Rs.`, `INR ,,,`).
  - `categorySlugFor` returns only seeded slugs.
- [x] `test/fixtures/sms/README.md` -- one line saying `generic.yaml` holds the generic-pattern fixtures and its schema.
- [x] `CREDITS.md` -- name the parser port in the Kharcha section.

**Acceptance Criteria:**
- Given `flutter test test/domain/parsing/parse_sms_test.dart`, when it runs, then every `generic.yaml` case and reject passes, and the floor check passes for UPI, card, NEFT/IMPS and ATM.
- Given `autoAddThreshold`, when `lib/` is searched, then it is defined exactly once, as 0.9.
- Given `lib/domain/parsing/rules/parse_sms.dart`, when `test/architecture_test.dart` runs, then it reports no violation.

## Spec Change Log

- **2026-10-21, review pass 1 (human decision, Shiva):**
  - **Trigger:** blind 1 and edge 2. The spec's rule "an uppercase three-letter code that is not ISO makes the result null" dropped real all-caps alerts, such as `A/c XXX 4521 debited for Rs 640` and `CHQ 004512 DEBITED … INR 5,000.00`; a probe confirmed both return null.
  - **Amended (intent-contract Currency bullets, by human decision):** such a word now makes only that phrase not-an-amount, and the parser keeps looking.
  - **Avoided:** silently dropping genuine bank alerts.
  - **KEEP:** everything else in the implementation. The change was applied as a patch, not a re-derivation, because the code otherwise matches the spec.

## Review Triage Log

### 2026-10-21 — Review pass
- verdicts: 34 findings — high 0, medium 8, low 21, false 5, maybe-false 0
- findings:
  - `false` `reject` (intent R3) Sprint status, the commit and spec `done` are missing. Finalize commits and sets `done`; sprint status is updated after the PR, as for 3.0–3.2.
  - `false` `reject` (intent R4) Nothing in `lib/` calls `parseSms`. Its consumers are Stories 3.5 and 3.9, as the story states.
  - `low` `defer` (intent) The bank-row path is exercised only through the synthetic TESTBK registry, and bank fixtures run nothing. Grouped with verification-gap 3.
  - `low` `patch` (intent) Kharcha's exact confidences are not pinned. Fixed: an optional `confidence:` fixture key, set on the seven ported cases.
  - `false` `reject` (intent) The extensions go beyond a literal port. The spec allows extending "as far as the fixture floor needs", and each extension is tied to floor fixtures.
  - `false` `reject` (intent) The fixtures are hand-written. The spec allows synthetic generic fixtures; real samples belong to `<bankId>.yaml` (Story 3.12).
  - `false` `reject` (intent) There is no evidence the tests ran. Step-03 ran `flutter analyze` (0 issues) and `flutter test` (1098 pass).
  - `low` `patch` (verification-gap 1) The 4000-character cap is untested. Fixed: an over-long body that would parse is asserted null, plus a 4000-character boundary case.
  - `low` `patch` (verification-gap 2) The rejected-row path is untested. Fixed: a TESTBK row with a zero amount on a body the generic patterns would parse returns null.
  - `low` `defer` (verification-gap 3) The bank-fixtures group runs zero tests. No `<bankId>.yaml` or format rows exist yet; it closes when the first bank is verified (Story 3.12).
  - `medium` `patch` (blind 1) A non-ISO uppercase word before a number rejects the whole message. Probe-confirmed. Fixed per the human decision: the phrase is skipped and the parser keeps looking.
  - `medium` `patch` (blind 2) The `at|from` merchant captures "your account XX1234 at AMAZON". Probe-confirmed. Fixed: candidates starting with account wording are skipped.
  - `low` `patch` (blind 3) Category keywords match inside words ("Current" gives bills, "business" gives travel). Probe-confirmed for Current. Fixed: keywords have word boundaries, and fixtures were added.
  - `low` `patch` (blind 4) The confidence tiers are unpinned. Same fix as the intent confidence row.
  - `low` `reject` (blind 5) A bank row's `accountLast4` is not normalised. No format rows exist, and the fix guards an undemonstrated state; it belongs with the first real row.
  - `low` `patch` (blind 6) A bank row with a bad amount rejects instead of falling through, and this is undocumented. Fixed: the `parseSms` doc states it. The row path accepting a lowercase code is consistent, because the row names a currency group explicitly.
  - `low` `patch` (blind 7) The OTP/promo check ahead of bank rows is untested. Fixed: OTP and promo bodies from TESTBK with a matching row return null.
  - `low` `reject` (blind 8) The `Unknown` merchant is an English string that reaches the UI. The story's AC mandates it as a stored value; how the review card shows it belongs to Story 3.6.
  - `low` `defer` (blind 9) The bank-fixtures group is vacuous. Same as verification-gap 3.
  - `low` `reject` (blind 10) Merchant length is unbounded. Bodies are capped at 4000 characters, and the merchant is editable in review; a cap adds a new rule with no shown harm.
  - `low` `patch` (blind 11) The cap is untested for other exponents. Fixed: JPY and KWD boundary tests.
  - `low` `patch` (blind 12) The Kharcha credit is incomplete. Fixed: an origin comment on `parsed_sms.dart`, and CREDITS names the ported test cases.
  - `low` `patch` (edge 1) `[\d,]+` matches a bare comma, so "Rs 640 paid, thank you" is null. Probe-confirmed. Fixed: `\d[\d,]*`.
  - `medium` `patch` (edge 2) A non-ISO uppercase token rejects the message. Same as blind 1.
  - `medium` `patch` (edge 3) The fallback reads the balance ("Avl bal Rs 9,800 after debit of Rs 640" gave 9800). Probe-confirmed. Fixed: balance-preceded amounts are skipped.
  - `low` `patch` (edge 4) "hrs 1800" is read as Rs 1800. Probe-confirmed. Fixed: a `\b` before the alias tokens.
  - `medium` `patch` (edge 5) "Do not share your OTP/PIN" boilerplate drops real alerts. Probe-confirmed. Fixed: safety boilerplate is stripped before the OTP check.
  - `low` `patch` (edge 6) `valid for 5 mins` misses the OTP filter. Fixed: `min(?:ute)?s?`.
  - `medium` `patch` (edge 7) A refund that mentions the purchase is null. Probe-confirmed. Fixed: refund wording means credit.
  - `medium` `patch` (edge 8) "sent" UPI alerts are null. Probe-confirmed. Fixed: `sent` and `transferred` are debit words.
  - `medium` `patch` (edge 9) An account phrase is read as the merchant. Same as blind 2.
  - `low` `patch` (edge 10) "Reference No." is not read as a reference. Probe-confirmed. Fixed: `Ref(?:erence)?`.
  - `low` `patch` (edge 11) Category substring matches. Same as blind 3.
  - `low` `patch` (edge 12) The account prefix has no leading `\b`. Fixed.

## Verification

**Commands:**
- `flutter --version` -- expected: 3.47.7 (put `C:\Users\abhin\flutter\bin\cache\dart-sdk\bin` first on PATH)
- `flutter analyze` -- expected: No issues found
- `flutter test` -- expected: all tests pass

## Auto Run Result

Status: done

**Summary:** Ported Kharcha's parser to a pure `parseSms(senderKey, body, registry)`, which returns a `ParsedSms` (exact `Money`, direction, merchant, category slug, confidence, account, reference) or null. It tries the bank's format rows first, then the generic patterns. `autoAddThreshold = 0.9` is defined once. `generic.yaml` has fixtures covering UPI, card, NEFT/IMPS and ATM for both debit and credit, all seven Kharcha tests (with exact confidences pinned) and the rejects.

**Files changed:**
- `lib/domain/parsing/model/parsed_sms.dart` -- new: `ParsedSms`.
- `lib/domain/parsing/rules/parse_sms.dart` -- new: `parseSms`, `autoAddThreshold`, `categorySlugFor` and the ported helpers.
- `test/fixtures/sms/generic.yaml` -- new: generic fixtures and rejects.
- `test/domain/parsing/parse_sms_test.dart` -- new: the fixture runner, the floor check, matrix tests, the cap and no-throw tests, and a bank-fixture runner.
- `test/fixtures/sms/README.md`, `CREDITS.md` -- the `generic.yaml` schema line, and the Kharcha parser and tests credited.

**Review findings:** 34 findings, 1 pass.
- Patched: 26 rows, including 8 medium. One medium came from a human decision on the currency rule: a non-ISO three-letter word is skipped, not rejected. The other mediums: the account phrase read as the merchant, the balance read as the amount, safety boilerplate dropping real alerts, refunds dropped, and `sent` alerts dropped. Plus smaller fixes: a bare-comma amount, the `hrs` alias, category word boundaries, `Reference No.`, the OTP minute wording, and the missing tests (body cap, rejected row, OTP ahead of rows, JPY/KWD cap, pinned confidences).
- Deferred: 1, the vacuous bank-fixtures group (listed twice in the log), until Story 3.12.
- Rejected: 7.
  - Five false: the bookkeeping, no consumer yet, the extensions beyond a literal port, the synthetic fixtures, and test evidence.
  - Three low: normalising a bank row's account, the `Unknown` string (the AC mandates it; Story 3.6 decides how it shows), and merchant length.

**Follow-up review recommended:** true. Patched by verdict: high 0, medium 8, low 18. Named risk: the generic patterns were heavily extended during review (balance skip, boilerplate stripping, refund override, merchant candidate skipping). Those paths are proven only against hand-written fixtures and have had no second review pass; real redacted samples from several banks would settle it.

**Verification:**
- `flutter analyze`: no issues.
- `flutter test`: 1117 pass.
- A probe of the 12 reviewer edge-case bodies after the patches gave the expected results (e.g. `CHQ … INR 5,000.00` gives INR 500000, balance-then-debit gives INR 64000, `24 hrs 1800` gives null).

**Residual risks:**
- A body containing "refund" is always a credit.
- An ISO code that is also an English word (e.g. `ALL`) right before an amount is read as that currency.
- SBI's two-sided IMPS wording ("debited … credited") still gives null under the XOR direction rule; it needs bank format rows.
