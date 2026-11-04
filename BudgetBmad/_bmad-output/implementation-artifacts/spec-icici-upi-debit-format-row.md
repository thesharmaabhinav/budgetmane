---
title: 'ICICI UPI debit format row'
type: 'bugfix'
created: '2026-11-04'
status: 'done'
baseline_commit: 'eecce9d569f57418b42eee05ae76492e3e995c2a'
route: 'dispatch'
review_loop_iteration: 0
context: []
---

<frozen-after-approval reason="human-owned intent — do not modify unless human renegotiates">

## Intent

**Problem:** ICICI's UPI debit alert (`ICICI Bank Acct XX… debited for Rs … on …; <payee> credited. UPI:…`) contains both "debited" and "credited", so the generic direction rule calls it ambiguous and `parseSms` returns null. A real one from `AD-ICICIT-S` (2026-11-02) was dropped by the drain as unparsed, and pasting it showed "Couldn't find a transaction in this message."

**Approach:** Add one ICICI `FormatRow` for this observed shape (AD-9: bank formats are data rows) and lock it in with a redacted fixture of the real message. ICICI stays `generic`: there is no credit sample yet.

## Boundaries & Constraints

**Always:**
- The row lives in the `icici` entry of `banks.dart`: direction debit; groups for account, currency (`Rs` → INR), amount, payee (merchant) and UPI reference; confidence 0.95, like the BOB and Union rows.
- The merchant is the payee as the bank writes it, title-cased (`Mr Arjun Mehra`). No honorific stripping: a business named "MRS …" would lose a word.
- Fixture body = the real message with only these replaced: the account digits (in `Acct XX…` and `SMS BLOCK …`, the same new digits), the UPI reference (12 other digits) and the payee name (made up, same word count and casing, `Mr` kept). Wording, punctuation, amount, date and ICICI's helpline numbers stay exact. Sender `AD-ICICIT-S`, so `suffixes: [S]`.

**Never:**
- the real account digits, reference or payee name in any committed file, this spec included;
- changes to `parse_sms.dart`, the generic patterns, `generic.yaml`, the `ambiguous` tests or the coverage-test logic;
- flipping ICICI to `verified`, new sender keys, or rows for unobserved ICICI variants;
- trying bank rows for a paste whose sender is blank or unknown (decided 2026-11-04: row only; that follow-up is in `deferred-work.md`);
- touching `sprint-status.yaml`.

## I/O & Edge-Case Matrix

| Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----------|--------------|---------------------------|----------------|
| ICICI UPI debit, ICICI sender | `AD-ICICIT-S` (or an `ICICIB` header) + the fixture body | debit, 100 INR minor, merchant `Mr Arjun Mehra`, account `581`, the fixture reference, confidence 0.95 (`auto` band; a paste still stores `review`) | — |
| Paste, sender blank | blank sender + the fixture body | null, as today (decided: row only) | "Couldn't find a transaction in this message." |
| Other ICICI wording | an ICICI body without `; … credited. UPI:` | row skipped; generic result unchanged | — |
| Everything else | every other bank fixture and `generic.yaml` case | unchanged | the existing tests fail |

</frozen-after-approval>

## Code Map

- `lib/domain/parsing/model/banks.dart:315-325` -- `icici` (`ICICIT`, `ICICIB`, `generic`, `formats: []`): add the row in the Union rows' style (`:202-227`): a comment quoting the shape and why generic misses it, `(Rs)` as `currencyGroup`. Header `:51-55` says every non-verified bank has no rows: reword.
- `lib/domain/parsing/rules/parse_sms.dart:202-213` -- rows run before generic; `:328-335` returns null when debit and credit words both appear (the cause). Read only.
- `test/domain/parsing/parse_sms_test.dart:92-105` -- `bank fixtures` runs every `test/fixtures/sms/*.yaml` but `generic.yaml` through `expectCase` (also asserts `merchant` when present). No change.
- `test/domain/parsing/bank_coverage_test.dart` -- checks the row is valid; `coverageProblems` ignores `generic` banks, so ICICI may have a fixture file. No change.
- `test/fixtures/sms/union_bank.yaml` -- fixture header and quoting style to copy.
- `lib/state/sms/paste_sms_command.dart:55`, `sms_import_notifier.dart:336` -- call `parseSms(normalizeSender(…))`; `AD-ICICIT-S` → `ICICIT`. No change.

## Tasks & Acceptance

**Execution:**
- [x] `test/fixtures/sms/icici.yaml` -- new: header comment (a real message a developer received on 2026-11-02 from `AD-ICICIT-S`, redacted per this spec; ICICI stays generic until a credit sample exists), `bankId: icici`, `suffixes: [S]`, one case: the Design Notes body, `amountMinor: 100`, `currency: INR`, `direction: debit`, `band: auto`, `merchant: Mr Arjun Mehra` -- the regression evidence.
- [x] `lib/domain/parsing/model/banks.dart` -- add the row (Design Notes) to `icici` and reword the header -- the fix.
- [x] `test/fixtures/sms/README.md` -- add that a `generic` bank may have a file holding the real messages its rows were added for, and that cases may assert `merchant`, `category` and `confidence` -- keeps the doc true.

**Acceptance Criteria:**
- Given `icici.yaml`, when `flutter test test/domain/parsing` runs, then its case passes, and it fails when the row is removed.
- Given the committed diff, when scanned for the real account digits, UPI reference and payee name (from the conversation, never written down), then none appears.
- Given `flutter analyze` and `flutter test`, when they run, then there are zero issues and every test passes.

## Implementation Notes

- A fresh subagent implemented the three tasks from this spec, fixture first: the `icici.yaml` case failed with null before the row existed.
- `test/fixtures/sms/README.md`: beyond the task, the "needs a debit and a credit case" rule now names `verified` files only, because `icici.yaml` has a debit only.
- Matrix audit: `expectCase` does not assert the account, the reference or the exact confidence, and nothing covered the `ICICIB` header or a blank sender. So a `matrix` test, `ICICI UPI debit row`, was added to `test/domain/parsing/parse_sms_test.dart`, although the Code Map said no change there. The `generic.yaml` ICICI-sender cases (`upi credit from VPA`, `imps debit to a person`) cover "other ICICI wording". `test/state/sms/paste_sms_command_test.dart:66` covers "a paste still stores `review`".
- Redaction: a word-by-word comparison with the real message shows exactly five words differ: the account digits (twice), the two words of the payee name and the UPI reference. A scan of the diff and the working tree finds none of the real values.
- Environment: run `flutter test` with `C:\Users\abhin\flutter\bin\cache\dart-sdk\bin` first on PATH. The WinGet Dart 3.13.4 earlier on PATH fails `test/tool/release_tag_test.dart` ("Invalid SDK hash" in the `objective_c` build hook); this change doesn't cause it.
- Gate (Flutter 3.47.7, Flutter's Dart first on PATH): `flutter analyze` found no issues; `flutter test` passed all 2016 tests. `flutter test test/domain/parsing` passed 157, and the `--reporter expanded` output lists `bank fixtures …icici.yaml`, `matrix ICICI UPI debit row` and both `generic.yaml` ICICI-sender cases.
- Review patches, applied by the same subagent:
  - the row's spaces are now `\s+` (`\s*` after `;`, after `UPI:` and before the amount);
  - `BankCoverage.generic`'s doc in `bank.dart` is reworded;
  - `ICICI UPI debit row` also checks `Rs 1,250.00` and two reflowed bodies;
  - a new matrix test, `ICICI row skipped for a body without its credited UPI tail`, compares against a registry whose `icici` entry has no rows;
  - the deferred entry is rewritten, and two deferred findings are appended.
- Correction: the earlier note that the `generic.yaml` ICICI cases cover "other ICICI wording" was wrong, because they never reach the row's prefix. The new skip test covers that row.
- Residual: a line break inside the payee name still skips the row, because `(.+?)` does not match `\n`.
- Gate after the patches: `dart format` changed nothing; `flutter test test/domain/parsing` passed 158; `flutter analyze` found no issues; `flutter test` passed all 2017. A name-filtered run lists `bank fixtures …icici.yaml`, both ICICI matrix tests and both `generic.yaml` ICICI-sender cases as passed. A rescan of the diff and the working tree finds none of the real message's values.

## Spec Change Log

## Review Triage Log

### 2026-11-04 — Review pass
- verdicts: 15 findings — high 0, medium 3, low 9, false 3, maybe-false 0
- findings:
  - `false` `reject` (blind 1) The spec is cited but not in the diff. It is at the cited path, untracked like every new file in this uncommitted change, and was left out of the review diff on purpose (only the edge-case layer sees it). It is committed with the change.
  - `low` `defer` (blind 2) A blank-sender paste of a bank-row message shows the generic "Couldn't find a transaction" with no hint to add the sender. This predates the change (Story 3.5), and this story's frozen matrix pins that message. The user is told directly.
  - `low` `patch` (blind 3a) `BankCoverage.generic`'s doc (`bank.dart`), "Relies on the generic patterns until samples exist", is now wrong for ICICI, which has a sample and a row.
  - `false` `reject` (blind 3b) The `banks.dart` header "only icici carries a format row" may go stale. It is true today, and it is the registry's maintained summary, updated by each registry change as Story 3.12 did for bob and union_bank.
  - `low` `reject` (blind 4) The body is copied inline, and the account and reference keys are missing from `expectCase`. The matrix test does assert ICICI's account and reference. The suggested rework (new fixture keys, README, YAML-read body) adds complexity for little gain. BOB and Union groups predate this change and only feed confidence.
  - `false` `reject` (blind 5) The blank-sender assertion has no context, and an unknown key is untested. The test comment says why it is null, and `a row is used only for its own bank` already shows an unknown key never reaches another bank's rows.
  - `low` `reject` (blind 6, edge 4; one root cause) Nothing checks a generic bank's fixture structure (`bankId`, `suffixes`, sender keys). The README says the coverage test skips these files, and every case is still parsed (a foreign sender would get null and fail). A new structural test is complexity for a rare mistake.
  - `low` `patch` (blind 7) The new deferred entry leaves out the risks of trying every bank's rows: a rejected row blocks the generic fallback (`parse_sms.dart:209`), registry order picks the winner, a row without a merchant group names its own bank (`:324`), and a blank-sender paste dedupes by `sourceHash` only, so it would duplicate a captured row.
  - `medium` `defer` (blind 8) The drain acks unparsed messages from active bank senders silently (`sms_import_notifier.dart:337-339`), which is how the 2026-11-02 message was lost. This predates the change and is AD-9 by design.
  - `low` `reject` (edge 1) A payee name holding a promo or OTP word (for example DISCOUNT) is rejected before the rows run. That pre-filter predates this change and covers every bank (asserted by `OTP and promo bodies are null even when a row matches`). The frozen intent forbids `parse_sms.dart` changes, and such payees are rare.
  - `medium` `patch` (edge 2) The row's literal spaces miss a body whose whitespace differs (a newline, double space or NBSP). AD-9 says SMS apps reflow notification text (`normalizeBody` exists for that), Story 3.5 tests captures that differ only in whitespace, and the drain parses the raw body, so the debit would be dropped silently.
  - `low` `patch` (edge 3) `_bankFor` matches registry keys only, so a capture from a user-added sender never gets bank rows. The new deferred entry names paste only.
  - `low` `patch` (verification-gap 1, pre-verified) Nothing parses this shape with a comma amount, so narrowing the amount group passes every test.
  - `medium` `patch` (verification-gap 2, pre-verified) The `generic.yaml` ICICI cases never reach the row's `Acct XX… debited for` prefix, so they cannot cover "Other ICICI wording" (the step-3 audit claim was wrong). A mutant that makes the tail optional passes every test.

## Design Notes

Redacted body:

`ICICI Bank Acct XX581 debited for Rs 1.00 on 02-Nov-26; Mr ARJUN MEHRA credited. UPI:628512345501. Call 18002662 for dispute. SMS BLOCK 581 to 9215676766.`

The row, checked in a scratch run against the real body (null before; with it: debit INR 1.00, payee, account, reference, 0.95):

```dart
pattern: r'\bAcct XX(\d+) debited for (Rs) (\d[\d,]*(?:\.\d+)?) on [^;]*; '
    r'(.+?) credited\. UPI:(\d+)',
// account 1, currency 2, amount 3, merchant 4, reference 5
```

The original message was acked as unparsed and is gone from the pending store, so the user re-pastes it once the fix ships.

## Verification

**Commands:**
- `flutter test test/domain/parsing` -- expected: all pass; `bank fixtures` includes `icici.yaml`
- `flutter analyze` -- expected: No issues found
- `flutter test` -- expected: all pass

**Manual checks:**
- Compare the fixture body with the message in the conversation: only the account digits, reference and payee name differ.
