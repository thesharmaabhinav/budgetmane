---
title: 'Story 3.12: Promote banks to verified'
type: 'feature'
created: '2026-10-22'
status: 'done'
baseline_revision: 'd311c0339a104d9f8791a73907b4233706561561'
review_loop_iteration: 0
followup_review_recommended: false
context: []
warnings: ['oversized']
deferred:
  - summary: >-
      HDFC and two BOB cases parse correctly but below 0.9, so verified HDFC alerts still land in review.
    evidence: |-
      hdfc.yaml cases 0-2 (confidence 0.45, 0.68, 0.84) and bob.yaml cases 1-2 (0.45) expect band review. The generic confidence scoring is pre-existing; the story allows rows only for misses. A follow-up could add bank rows or tune confidence so verified banks reach auto.
    location: >-
      test/fixtures/sms/hdfc.yaml, test/fixtures/sms/bob.yaml
    severity: low
  - summary: >-
      Generic merchant extraction is poor on some verified-bank messages.
    evidence: |-
      sbi.yaml case 1 parses the merchant as "Rohan Mehtar Ref No 628512340412 -Sbi", and hdfc.yaml case 1 as "Hdfc Bank Card X3074 At Idbi Xyz Market Sitapur". This is pre-existing generic parsing, and the bank fixtures assert no merchant.
    location: >-
      lib/domain/parsing/rules/parse_sms.dart
    severity: low
---

<intent-contract>

## Intent

**Problem:** Every bank in the registry is `coverage: generic`. No parser behaviour is proven against a real message from any named bank. Story 3.12 waited on bank SMS samples from Shiva. The user has instead asked for samples to be found online.

**Approach:** Use real, publicly published alerts whose licence allows copying them into this GPLv3 repo, from senders the registry already lists. Redact the personal data and add them as `test/fixtures/sms/<bankId>.yaml`. Promote the banks they cover to `verified`, adding a format row only where the generic patterns miss.

## Boundaries & Constraints

**Always:**
- **Banks promoted:** exactly `sbi`, `hdfc`, `bob` and `union_bank`. These are the banks with at least one real debit and one real credit from a licence-compatible source, each sent from a `-S` header whose core is already in the bank's `senderKeys`.
- **Samples:** use only the source records in Design Notes, all from GPL-3.0 sources. Each fixture `body` is the source body with only the redactions below applied. Keep the wording, punctuation, spacing (including double spaces), `\n` line breaks, trailing newlines, amounts, dates and bank helpline numbers exactly. Each case's `sender` is the source header exactly (all `-S`), so `suffixes: [S]`.
- **Redaction** (AC: account numbers, names and balances):
  - masked account or card digits: replace with other digits of the same length (`X1111` → `X4321`, `*2222` → `*5821`);
  - UPI/IMPS/ATM/bank reference numbers: replace with other digits of the same length;
  - person names: a different made-up name with the same word count and casing;
  - private merchant, shop or place names that could locate the person: a made-up name of the same shape. Large public merchants (for example `amazonsellerservices…@hdfcbank`) stay, with their digits replaced;
  - VPAs built from a phone number or a person's name: same shape, made up (`9800000000@ybl` → `9000012345@ybl`);
  - balances (`Avl Bal`, `Bal`, `Avlbl Amt`, `Total Bal`): a different value in the same format;
  - ATM terminal ids: same shape, made up.
- **Fixture header:** each file starts with a comment block. It says the bodies are real messages redacted per this story, and lists each case's source permalink and licence (GPL-3.0).
- **Expectations:** `amountMinor`, `currency`, `direction` and `band` are the truth of the message: the amount and direction it states. `band` is what the parser yields, which is `auto` when confidence ≥ `autoAddThreshold`.
- **Format rows:** add a `FormatRow` to a promoted bank only when the generic patterns miss a case, meaning `parseSms` returns null, the wrong amount, the wrong currency or the wrong direction. A row must not change any other bank fixture or any `generic.yaml` case.
- **Registry:** set `coverage: BankCoverage.verified` for the four banks. Rewrite the header line "Every bank starts at BankCoverage.generic with no format rows." to name the verified banks and point at `test/fixtures/sms/`. Sender keys are unchanged.
- **Credits:** `CREDITS.md` gets a "Bank SMS fixtures" section. It names mhsuhail00/Filtrix (GPL-3.0) at commit `181605f682db85aaf16a7f027c58a60b8ba51908`, the files used, and that the messages were redacted.

**Never:**
- copying a body from a source that is AGPL, unlicensed or of unknown licence (pennywise, PennyTrace, zenmoney, shivarya, TxnVault, Metis, monex, Money-Management), or inventing a body;
- unredacted personal data in any committed file, this spec included;
- a header suffix the source did not show;
- new sender keys;
- changes to the parser code, `generic.yaml` expectations or the coverage test logic;
- touching `sprint-status.yaml` or other `BudgetBmad/` files.

## I/O & Edge-Case Matrix

| Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----------|--------------|---------------------------|----------------|
| Verified bank fixture | each case in `sbi.yaml`, `hdfc.yaml`, `bob.yaml`, `union_bank.yaml` | `parseSms(normalizeSender(sender), body, banks)` gives the stated amount, currency, direction and band | the `bank fixtures` group fails, naming the case |
| Coverage rules | the four banks are `verified` | `coverageProblems` is empty for each (bankId, `[S]` suffix, debit and credit, senders in the keys) | `has fixtures for every verified bank` fails |
| Multi-line HDFC body | `hdfc-debit-15` and `hdfc-credit-21` keep `\n` and the trailing newline | parsed as the stated amount and direction | — |
| Generic miss | a case where generic parsing is null or wrong | a bank `FormatRow` makes it pass; `formatRowProblems` is empty | — |
| No regression | every other fixture and generic case | unchanged results | — |

</intent-contract>

## Code Map

- `lib/domain/parsing/model/banks.dart` -- the registry: header comment (lines 1-53, "Every bank starts at…", "Entries: 95"), and the `sbi` (`SBIUPI`), `hdfc` (`HDFCBK`), `bob` (`BOBTXN`, `BOBSMS`) and `union_bank` (`UNIONB`) entries. Flip `coverage` there, and add `formats` only if needed.
- `lib/domain/parsing/model/format_row.dart` -- the `FormatRow` fields (1-based groups, case-insensitive pattern).
- `lib/domain/parsing/rules/parse_sms.dart:206` -- bank rows are tried before the generic patterns; `autoAddThreshold = 0.9` (line 15).
- `test/fixtures/sms/README.md` -- the bank-fixture schema: `bankId`, `suffixes`, `cases: [{sender, body, amountMinor, currency, direction, band}]`.
- `test/fixtures/sms/generic.yaml` -- an example of the YAML style. Multi-line bodies need a YAML double-quoted string with `\n` escapes to keep exact newlines and the trailing newline.
- `test/domain/parsing/parse_sms_test.dart:92-105` -- the `bank fixtures` group runs `expectCase` on every case (amount, currency, direction, band). No change.
- `test/domain/parsing/bank_coverage_test.dart:719` -- `has fixtures for every verified bank` (`coverageProblems`). No change.
- `CREDITS.md` -- add the section (match the existing sections' style).

## Tasks & Acceptance

**Execution:**
- [x] `test/fixtures/sms/sbi.yaml`, `hdfc.yaml`, `bob.yaml`, `union_bank.yaml` -- create the files from the Design Notes records, redacted as in Boundaries, with the header comment -- the verified evidence.
- [x] `lib/domain/parsing/model/banks.dart` -- flip the four banks to `verified`, update the header comment, and add a format row only for a generic miss -- the promotion.
- [x] `CREDITS.md` -- the Bank SMS fixtures credit -- GPL-3.0 attribution.

**Acceptance Criteria:**
- Given the four fixture files, when `flutter test test/domain/parsing` runs, then every case asserts amount, direction and band and passes, and `coverageProblems` reports nothing.
- Given the committed fixtures, when they are compared with the source records, then every account fragment, reference, person name, private merchant or place, personal VPA and balance differs from the source, and everything else is identical.
- Given `flutter analyze` and `flutter test`, when they run, then there are zero issues and every test passes.

## Spec Change Log

## Review Triage Log

### 2026-10-22 — Review pass
- verdicts: 25 findings — high 2, medium 0, low 17, false 6, maybe-false 0
- findings:
  - `high` `patch` (blind 1) The spec's redaction examples quoted three real source tokens: two account fragments and a phone-number VPA. Fixed: replaced with made-up tokens. A scan of the spec, the fixtures, `CREDITS.md` and `lib/` finds no source token. This changes example values inside the intent contract, not its meaning; it was done so personal data is not committed.
  - `low` `reject` (blind 2) The line permalinks make the redaction reversible. The source is a public GPL-3.0 repo whose licence requires attribution. Redaction keeps personal data out of this repo; it cannot unpublish the original.
  - `low` `reject` (blind 3) The source of truth is a temp scratch file. The GitHub permalinks pinned to a commit are the canonical source, and the scratch file only mirrors them.
  - `low` `reject` (blind 4) Verified rests on one sender key per bank. The coverage rule requires fixtures per declared suffix, not per key, and the extra keys parse through the same rows and patterns.
  - `low` `defer` (blind 5) HDFC is verified but never reaches auto. Pre-existing generic confidence; the story adds rows only for misses (deferred).
  - `false` `reject` (blind 6) The spec bookkeeping is stale. The task boxes and status are set at finalize; the fix would edit this spec.
  - `low` `reject` (blind 7) The format rows have no negative tests. Each row is anchored on bank-specific phrasing (`Your account is credited with … UPI Ref No`, `A/c *N Debited|Credited for Rs:`), and the full generic and reject suites pass unchanged.
  - `low` `reject` (blind 8) The two Union rows are near-copies. Rows are data by design (AD-9: no per-bank functions); two literal rows are clearer than a shared fragment.
  - `low` `reject` (blind 9) The banks.dart header lists the verified banks. The spec requires the header to name them.
  - `low` `reject` (blind 10) The fixture headers say "case N", not record ids. Cosmetic; the permalinks identify each source.
  - `low` `reject` (blind 11) The licence is not consent from the account holder. The data is already public under GPL-3.0, and the AC answers privacy by redaction, which was verified.
  - `low` `reject` (blind 12) Redaction realism (the `XYZ` placeholder, shared reference prefix, balances that don't agree). Nothing reads these, and privacy is met.
  - `low` `reject` (edge 1) A hypothetical BOB "debited with" variant. No such message was observed; rows are added only for observed misses.
  - `low` `reject` (edge 2) A BOB credit without `UPI Ref No` would miss the row. Not observed; the same rule.
  - `low` `reject` (edge 3) Union variants without `A/c *` or `ref no` would miss the row. Not observed; the same rule.
  - `low` `reject` (edge 4) The Union account group can exceed 4 digits. `accountLast4` only feeds confidence (`parse_sms.dart:405-412`), and Union masks show 4 digits.
  - `high` `patch` (edge 5) Real tokens in the spec. The same as blind 1, fixed.
  - `low` `defer` (verification-gap other) Poor generic merchants on the SBI credit and HDFC ATM cases. Pre-existing (deferred).
  - `low` `defer` (intent 1) Six cases recorded at review. The same root cause as blind 5 (deferred).
  - `false` `reject` (intent 2) Verified changes no runtime behaviour. By design (AD-9), coverage is a test obligation; the user-visible gain is the three rows.
  - `false` `reject` (intent 3) There are no `-T` headers. The epic says "where used"; the sources show only `-S`, and inventing a suffix is forbidden.
  - `false` `reject` (intent 4) Only 4 of 95 banks. The licence rule limits it, as documented in Design Notes.
  - `low` `reject` (intent 5) There is a single source repo. It is the only licence-compatible source with suffixed headers for these banks.
  - `false` `reject` (intent 6) The `BudgetBmad/` spec write. This run is the BMAD build workflow.
  - `false` `reject` (intent 7) The redaction is unverified. The edge-case layer compared every body with its source: only the redacted tokens differ.

## Design Notes

**Source records.** The research scratch file is `C:\Users\abhin\AppData\Local\Temp\claude\d--budgetmane\12bce596-3ad6-4ece-8440-282945fd5fa6\scratchpad\sms-samples.md`. Records are found by their `#### <id>` heading, which holds the verbatim JSON-escaped body. The permalinks below are the canonical source; all are under `https://github.com/mhsuhail00/Filtrix/blob/181605f682db85aaf16a7f027c58a60b8ba51908/`, GPL-3.0.

| id | bank | dir | sender | permalink |
|---|---|---|---|---|
| sbi-debit-3 | sbi | debit | `JD-SBIUPI-S` | `sms-20250724144910.xml#L9057` |
| sbi-credit-8 | sbi | credit | `JK-SBIUPI-S` | `sms-20250722210237.xml#L42` |
| hdfc-debit-15 | hdfc | debit | `VM-HDFCBK-S` | `sms-20250722210237.xml#L128` |
| hdfc-debit-16 | hdfc | debit (ATM) | `JD-HDFCBK-S` | `sms-20250722210237.xml#L101` |
| hdfc-credit-21 | hdfc | credit | `VM-HDFCBK-S` | `sms-20250722210237.xml#L69` |
| bob-debit-50 | bob | debit | `JK-BOBSMS-S` | `sms-20250724144910.xml#L8861` |
| bob-debit-51 | bob | debit (ATM) | `JX-BOBTXN-S` | `sms-20250724144910.xml#L8602` |
| bob-credit-53 | bob | credit | `JM-BOBTXN-S` | `sms-20250724144910.xml#L8278` |
| bob-credit-54 | bob | credit | `JK-BOBSMS-S` | `sms-20250724144910.xml#L8818` |
| union_bank-debit-62 | union_bank | debit | `VA-UNIONB-S` | `sms-20250722210237.xml#L14` |
| union_bank-debit-63 | union_bank | debit | `JD-UNIONB-S` | `sms-20250722210237.xml#L103` |
| union_bank-credit-66 | union_bank | credit | `JX-UNIONB-S` | `sms-20250722210237.xml#L35` |
| union_bank-credit-67 | union_bank | credit | `VK-UNIONB-S` | `sms-20250722210237.xml#L113` |

The fixture header lists each case's full permalink.

**Why only these four banks.**
- The other licence-compatible samples (narada and NeramEcoApps, both MIT) fail one of the rules:
  - ICICI's only debit comes from an unsuffixed header.
  - Yes Bank's debits are unsuffixed, and its credit is a card-payment receipt.
  - RBL has credit-card messages only.
  - KVB sends from `KVBUPI`, which isn't a registry key. Adding it needs two independent sources (Tier B), and only one source shows it.
- Every other bank's samples are AGPL or unlicensed.
- These banks stay `generic` until compatible samples exist.

**Band is observed, not forced.** The story adds format rows only for misses. So a correct parse below 0.9 confidence is recorded as `review`, not lifted by a new row.

## Verification

**Commands:**
- `flutter --version` -- expected: 3.47.7 (put `C:\Users\abhin\flutter\bin\cache\dart-sdk\bin` first on PATH)
- `flutter test test/domain/parsing` -- expected: all pass, including the `bank fixtures` group showing the four new files
- `flutter analyze` -- expected: No issues found
- `flutter test` -- expected: all pass

**Manual checks:**
- Diff each fixture body against its scratch record: only the redacted tokens differ.

## Auto Run Result

Status: done

**Summary:** SBI, HDFC, Bank of Baroda and Union Bank are promoted to `verified`. They are backed by 13 real bank alerts found online, from mhsuhail00/Filtrix (GPL-3.0), with account digits, references, names, private merchants and places, personal VPAs, the ATM terminal id and balances redacted. Three format rows were added where the generic patterns returned null: a BOB "credited with … UPI Ref No" credit, and the Union Bank `Rs:` debit and credit.

**Files changed:**
- `test/fixtures/sms/sbi.yaml`, `hdfc.yaml`, `bob.yaml`, `union_bank.yaml` -- the redacted fixtures, with source permalinks.
- `lib/domain/parsing/model/banks.dart` -- the four banks set to `verified`, the header comment, and the BOB and Union format rows.
- `CREDITS.md` -- the Bank SMS fixtures credit (Filtrix, GPL-3.0).

**Review findings:** 25 in total.
- 1 high patched: the spec quoted real tokens; they are now made-up (2 findings).
- 3 low deferred: review-band HDFC and BOB cases, and poor generic merchants.
- 19 rejected, with reasons in the Review Triage Log.

**Follow-up review recommended:** false (patched: high 1, medium 0, low 0). The patch is a text swap, verified by a token scan; there is no unverified risk.

**Verification:** Flutter 3.47.7.
- `flutter analyze`: No issues found.
- `flutter test`: all 1431 pass.
- The `bank fixtures` group ran all four files.
- The edge-case reviewer compared each body with its source: only the redacted tokens differ.
- Without its row, each Union case and BOB case 3 parses to null.

**Residual risks:**
- Six cases (all HDFC, two BOB) are verified at review band, so those alerts still need review.
- Only `-S` headers are covered.
- Banks without licence-compatible samples stay generic: ICICI, Yes, RBL, KVB (key `KVBUPI` is not in the registry), and the rest.
- Story 3.12 stays `backlog` in `sprint-status.yaml` (not touched).
