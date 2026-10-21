---
title: 'Story 3.2: Bank registry'
type: 'feature'
created: '2026-10-21'
status: 'done'
baseline_commit: 'c21cd729c6b302b69d552517f3505ecb4100aa3f'
baseline_revision: 'c21cd729c6b302b69d552517f3505ecb4100aa3f'
review_loop_iteration: 0
followup_review_recommended: false
context:
  - '{project-root}/_bmad-output/implementation-artifacts/epic-3-context.md'
warnings: ['oversized']
deferred: []
---

<intent-contract>

## Intent

**Problem:** There is no list of supported banks and no bank format type, so the parser (Story 3.3) has no per-bank rows to try and sender rules (Story 3.4) have nothing to seed from. AD-9 requires one data registry of every RBI scheduled commercial bank, with a coverage test, so that adding or verifying a bank is a data change and never new code.

**Approach:** Add `FormatRow` (the only bank-format shape), the `Bank` model and the `banks` registry of 95 banks, every one at `coverage: generic` with no format rows yet. Add `bank_coverage_test.dart` to enforce the count, unique ids and keys, and the fixture floor for `verified` banks. Build Story 3.2 as written in `epic-3-import-from-bank-sms.md`; the spine wins on conflict.

**Decisions (Shiva, 2026-10-21):**
- **Source list:** RBI "List of Scheduled Commercial Banks (SCBs)", the PDF linked from rbi.org.in/scripts/bs_viewcontent.aspx?Id=3657 (rbidocs.rbi.org.in/rdocs/Content/PDFs/LSCBSC925ABF8A7E04824BA04596DF5C44006.PDF). It prints no date, so its embedded metadata date, **2026-10-13**, is the header date. The PDF has 92 non-RRB entries (12 SBI and nationalised, 21 domestic private, 11 small finance, 4 payments, 44 foreign) plus 28 RRBs.
- **Scope:**
  - Include all 44 foreign banks.
  - Include Jio Payments Bank Limited and the 2 local area banks (Coastal Local Area Bank Ltd. and Krishna Bhima Samruddhi Local Area Bank Limited), from RBI "Banks in India" (rbi.org.in/commonman/English/Scripts/BanksInIndia.aspx).
  - Exclude the RRBs; SPEC.md covers them through generic patterns.
  - That makes 95 entries.
- **Sender-key sources (agent's call, delegated):**
  - Tier A is the bank's own page, and one is enough.
  - Tier B is two independent non-bank sources that agree on which bank owns the header, such as a header directory, real parser test samples or news quoting the bank.
  - Anything weaker gives no key.
  - A header owned by a different legal entity (for example SBI Card's `SBICRD`, BOBCARD's `BOBCRD`, or the slice fintech's `SLCEIT`) is excluded.

## Boundaries & Constraints

**Always:**
- `FormatRow` is defined only in `lib/domain/parsing/model/format_row.dart`. It is `const`-constructible data: `pattern` (a regex source `String`), `direction` (`TransactionDirection`), `amountGroup`, optional `merchantGroup`, `currencyGroup`, `accountGroup` and `referenceGroup` (1-based capture-group indices), and `confidence` (0–1). It has no methods that parse, and there are no per-bank functions anywhere.
- `Bank` (`bankId`, `name`, `sector`, `senderKeys`, `coverage`, `formats`) and the enums `BankCoverage { verified, generic }` and `BankSector { publicSector, privateSector, smallFinance, payments, localArea, foreign }` live in `lib/domain/parsing/model/`. `banks.dart` exposes `const List<Bank> banks`.
- `bankId` matches `^[a-z][a-z0-9_]*$` and is a short common name (`sbi`, `hdfc`, `icici`, `au_sfb`, `hsbc`, ...). `name` is the RBI list's spelling.
- Every `senderKey` is already normalized (`normalizeSender(key) == key`). Each key carries a trailing comment with its tier and source(s). A bank with no qualifying source has `senderKeys: []`.
- The `banks.dart` header comment records:
  - the source document title, URL and metadata date 2026-10-13;
  - the per-sector counts and the RRB exclusion;
  - the two additions from Banks in India;
  - the sender-key source rule;
  - a machine-readable line `// Entries: 95`.
- Model files import only `domain/**/model/` and the Dart SDK (AD-1).

**Never:** parsing logic, `autoAddThreshold` or `ParsedSms` (Story 3.3); `SenderRule`, `reconcileSenderRules` or any database or repository work (Story 3.4); marking any bank `verified`; adding format rows; touching Kotlin or the mirror.

## I/O & Edge-Case Matrix

| Scenario | Input / State | Expected |
|---|---|---|
| Registry as shipped | `banks` | 95 entries matching `// Entries: 95`; per sector 12/21/11/5/2/44; all `generic`; no formats |
| Duplicate key | two banks share a `senderKey` (synthetic) | the duplicate check reports the key and both bankIds |
| Unnormalized key | key `VM-HDFCBK-T` or `hdfcbk` (synthetic) | reported invalid |
| Verified, no fixture file | `verified` bank, no `test/fixtures/sms/<bankId>.yaml` | coverage check fails, naming the bank |
| Verified, debit only | fixture with debits only | fails: needs ≥1 credit |
| Verified, suffix missing | fixture declares `suffixes: [T, S]` and has only `-T` senders | fails: no `-S` case |
| Verified, bad case | case missing `amountMinor`, with `direction` not debit/credit, or `band` not auto/review | fails |
| Verified, complete | ≥1 debit and ≥1 credit, one case per declared suffix, all fields valid | passes |
| Bad FormatRow | `confidence` 1.2, a group index above the pattern's group count, or a pattern that does not compile (synthetic) | reported |

</intent-contract>

## Code Map

- `C:\Users\abhin\AppData\Local\Temp\claude\d--budgetmane\65419737-c8cb-4a11-8430-f35ddb0b2659\scratchpad\rbi\sender_ids.md` -- **data input**: the researched sender keys for all 95 banks, with tier and sources. Use every key listed except `SBICRD` (it belongs to SBI Card, a separate entity). A row with `—` means `senderKeys: []`. Shorten each source in the key comment to tier plus host/repo (e.g. `// Tier A: sbi.bank.in phishing blog` or `// Tier B: PennyWise tests + ClearSMS directory`).
- `C:\Users\abhin\AppData\Local\Temp\claude\d--budgetmane\65419737-c8cb-4a11-8430-f35ddb0b2659\scratchpad\rbi\lscb.pdf` -- the RBI PDF (sha256 `88e5e486…ab94`, XMP CreateDate 2026-10-13T15:49:14+05:30). Copy the bank names exactly from it, in its order (Read the PDF).
- `lib/domain/ledger/model/transaction_direction.dart` -- `enum TransactionDirection { debit, credit }`; reuse it in `FormatRow`.
- `lib/domain/parsing/model/capture_status.dart` -- model style: `final class`, `const` constructor, field docs, `==`, `hashCode`, `toString`.
- `lib/domain/parsing/rules/sender.dart` (Story 3.1) -- `normalizeSender`; the test asserts every key round-trips.
- `test/domain/parsing/sender_test.dart` -- how a test loads a YAML fixture with `package:yaml` (already a dev dependency).
- `test/architecture_test.dart` -- picks up new model files automatically.

## Tasks & Acceptance

**Execution:**
- [x] `lib/domain/parsing/model/format_row.dart` -- `FormatRow` as in Always, with value equality and docs citing AD-9.
- [x] `lib/domain/parsing/model/bank.dart` -- `Bank`, `BankCoverage` and `BankSector`, with value equality (compare list fields with `ListEquality` from `package:collection`, which domain may import).
- [x] `lib/domain/parsing/model/banks.dart` -- the header comment as in Always, then `const List<Bank> banks` grouped by sector in RBI order, with Jio after the RBI payments banks and the local area banks as their own group. All `coverage: BankCoverage.generic`, `formats: []`.
- [x] `test/domain/parsing/bank_coverage_test.dart`:
  - Pure helpers in the test file: `duplicateSenderKeys(banks)`, `invalidSenderKeys(banks)`, `formatRowProblems(row)` and `coverageProblems(bank, fixtureYamlOrNull)`.
  - Unit-test each helper on synthetic data for every matrix row.
  - Then assert on the real registry:
    - the count equals the `// Entries: N` line parsed from `lib/domain/parsing/model/banks.dart`;
    - the per-sector counts are 12/21/11/5/2/44;
    - `bankId`s are unique and match the pattern;
    - no duplicate or invalid keys;
    - every format row is valid;
    - every `verified` bank has no coverage problems, reading `test/fixtures/sms/<bankId>.yaml`;
    - spot checks: `HDFCBK` and `ICICIT` are present, `SBICRD` is absent, and `slice` has no keys.
  - Fixture schema the helper enforces:
    - top-level `bankId` (equal to the file name) and `suffixes`, a non-empty subset of `[T, S]`;
    - `cases`: a list of `{sender, body, amountMinor: int > 0, currency, direction: debit|credit, band: auto|review}`.
- [x] `test/fixtures/sms/README.md` -- the fixture schema above, in five lines, for Stories 3.3 and 3.12.

**Acceptance Criteria:**
- Given `flutter test test/domain/parsing/bank_coverage_test.dart`, when it runs, then it passes, and changing `// Entries: 95` to 94 makes the count test fail.
- Given a bank flipped to `verified` with no fixture file, when the test runs, then it fails naming that `bankId`.
- Given `banks.dart`, when it is read, then every `senderKey` line has a source comment, and every bank whose research row is `—` has no keys.
- Given the registry, when `test/architecture_test.dart` runs, then it reports no violation.

## Spec Change Log

## Review Triage Log

### 2026-10-21 — Review pass
- verdicts: 26 findings — high 0, medium 0, low 20, false 6, maybe-false 0
- findings:
  - `low` `reject` (blind 1) No test asserts the shipped registry is all `generic` with no formats. The story's Never rule is checked at review (the diff has no `verified` bank and no rows), and Stories 3.3 and 3.12 are meant to add rows and flip banks, so a hard assertion would be removed almost at once.
  - `low` `patch` (blind 2) The source-comment AC is not enforced. Fixed: a source scan requires `// Tier A:` or `// Tier B:` on every key line.
  - `low` `patch` (blind 3) Short source names can't be traced once the scratchpad research is gone. Fixed: the `banks.dart` header has a Sources glossary with full URLs and repo paths.
  - `low` `patch` (blind 4) A fixture's sender is never checked against the bank. Fixed: each case's `normalizeSender(sender)` must be in `bank.senderKeys`, and a `verified` bank needs at least one key.
  - `low` `patch` (blind 5) A `-P`, `-G` or bare-header case passes. Fixed: each case's suffix must be one the fixture declares. Grouped with blind 4.
  - `low` `patch` (blind 6) `coverageProblems` branches are untested. Fixed: synthetic tests for invalid YAML, a non-map document, non-list cases, a non-map case, and missing or blank sender, body and currency.
  - `low` `patch` (blind 7) `FormatRow` names no regex flags, so the validator and the parser could disagree. Fixed: `pattern` is documented as compiled with `RegExp(pattern, caseSensitive: false)` (Kharcha's convention), and the validator does the same.
  - `low` `reject` (blind 8) Two fields can share one capture group. No rows exist yet, and the fix adds a new guard rule. A shared group still yields a value, and Story 3.3's fixtures would catch a wrong one.
  - `false` `reject` (blind 9) `CREDITS.md` isn't updated. No code or text was reused: sender headers are cited as facts, not copied, and Story 3.3 credits Kharcha's MIT parser port.
  - `low` `patch` (blind 10) The excluded-header spot check covers only `SBICRD`. Fixed: `BOBCRD` and `SLCEIT` are asserted absent too.
  - `false` `reject` (blind 11) The `*` comment appears only on SBM. The RBI PDF puts `*` (Wholly Owned Subsidiary) on SBM only; DBS's subsidiary status is part of its printed name.
  - `low` `reject` (blind 12) The spec's Always says models import only the SDK and domain, yet `bank.dart` imports `collection`. The fix would edit this spec; AD-1 and `architecture_test.dart` allow `collection` in `domain/`.
  - `low` `patch` (edge 1) A pattern was compiled only inside the `(?:…)|` wrapper, so `x)|(y` passed. Verified: the wrapper makes it balanced. Fixed: it compiles on its own first, and a test covers it.
  - `low` `reject` (edge 2) A pattern that matches the empty string is accepted. The fix adds a new rule, and such a row still needs an amount group to yield anything; Story 3.3's fixtures cover parsing.
  - `low` `patch` (edge 3) The fixture sender isn't checked against the bank's keys. Same fix as blind 4.
  - `low` `patch` (edge 4) A case can use an undeclared suffix. Same fix as blind 5.
  - `low` `reject` (edge 5) Spec contradiction on model imports. Same as blind 12.
  - `low` `reject` (verification-gap 1) The "as shipped" state is unasserted; the filed disposition was defer. Same reasoning as blind 1.
  - `low` `patch` (verification-gap 2) The currency, sender, body and document-shape branches are unexercised. Same fix as blind 6.
  - `low` `patch` (verification-gap other) A fixture sender is not tied to the bank. Same fix as blind 4.
  - `false` `reject` (intent) The header date is metadata, not a printed date. The user chose "the date from the PDF", and the PDF prints none, so its XMP CreateDate 2026-10-13 is the only date it has; the header says so.
  - `false` `reject` (intent) Jio and the local area banks come from Banks in India, not the PDF. The user decided they are in, and the PDF lists only 4 payments banks and no local area banks; the header records where they came from.
  - `false` `reject` (intent) Tier B is wider than the AC's "published sender IDs or a real sample". The user delegated the source rule ("Decide it yourself"), and Tier B needs two independent sources.
  - `low` `reject` (intent) The fixture declares its own `-T`/`-S` suffixes, so it could under-declare. A `Bank` field would add new public surface. The person verifying a bank (Story 3.12) supplies real samples and the reviewer checks them.
  - `false` `reject` (intent) "Asserting" amount, direction and band only declares values. No parser exists until Story 3.3, which runs the fixtures; this story's AC is the fixture floor.
  - `low` `reject` (intent) Data fidelity is untested, and the count tests are circular. Checking against the PDF would mean bundling RBI data. The header records the source, and the counts guard against accidental edits.

## Verification

**Commands:**
- `flutter --version` -- expected: 3.47.7 (put `C:\Users\abhin\flutter\bin\cache\dart-sdk\bin` first on PATH)
- `flutter analyze` -- expected: No issues found
- `flutter test` -- expected: all tests pass

## Auto Run Result

Status: done

**Summary:** Added `FormatRow` (data only, compiled case-insensitive), `Bank` with `BankCoverage` and `BankSector`, and the `banks` registry: 95 RBI scheduled commercial banks (RBI SCB PDF, metadata date 2026-10-13, plus Jio Payments Bank and 2 local area banks), all `generic` with no format rows. 74 sender keys across 57 banks, each with a Tier A/B source comment and a Sources glossary in the header. `bank_coverage_test.dart` enforces the count, the sectors, unique ids and keys, the source comments and the fixture floor for `verified` banks.

**Files changed:**
- `lib/domain/parsing/model/format_row.dart` -- new: the only bank-format shape.
- `lib/domain/parsing/model/bank.dart` -- new: `Bank`, `BankCoverage`, `BankSector`.
- `lib/domain/parsing/model/banks.dart` -- new: the registry with a provenance header and Sources glossary.
- `test/domain/parsing/bank_coverage_test.dart` -- new: helpers, synthetic tests and the real-registry checks.
- `test/fixtures/sms/README.md` -- new: the fixture schema for Stories 3.3 and 3.12.
- `pubspec.yaml`, `pubspec.lock` -- `collection` changes from transitive to a direct dependency (AD-1 allows it in `domain/`).

**Review findings:** 26 findings, 1 pass.
- Patched: 13 low rows (7 fixes). The fixes: a standalone regex compile, a documented case-insensitive flag, fixture senders tied to the bank's keys and declared suffixes, the untested validator branches, the source-comment scan, the extra excluded-header checks and the Sources glossary.
- Deferred: none.
- Rejected:
  - The "as shipped" assertion, because later stories flip banks.
  - Duplicate group indices and empty-matching patterns, which would be new rules covered by Story 3.3's fixtures.
  - Credits, because no code was reused.
  - The DBS `*`, which the PDF puts on SBM only.
  - The spec's import wording, because the fix would edit the spec.
  - The intent readings that the user's answers settle.
  - Suffix under-declaration and data fidelity, which would need new surface or bundled RBI data.

**Follow-up review recommended:** false. Patched by verdict: high 0, medium 0, low 13.

**Verification:**
- `flutter analyze`: no issues.
- `flutter test`: 1040 pass.
- Acceptance checks, run by the implementer: `Entries: 94` fails the count test, and flipping `hdfc` to `verified` fails naming `hdfc`.
- After review, the Kharcha URL in the glossary was corrected to `github.com/EliteOneDev/kharcha` from its git remote.

**Residual risks:**
- Most keys are Tier B: two independent directories agree on ownership, but there is no bank page. `CITIBK` may be stale after Citi's retail business moved to Axis.
- `AMEXIN` may not be the alert header.
