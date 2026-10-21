---
title: 'Story 3.4: Sender rules'
type: 'feature'
created: '2026-10-21'
status: 'done'
baseline_commit: 'cb516051bbd211f7d884f51a2bb9c71226423d30'
baseline_revision: 'cb516051bbd211f7d884f51a2bb9c71226423d30'
review_loop_iteration: 0
followup_review_recommended: false
context:
  - '{project-root}/_bmad-output/implementation-artifacts/epic-3-context.md'
warnings: []
deferred: []
---

<intent-contract>

## Intent

**Problem:** The `sender_rules` table exists (v1 schema), but nothing writes it. Capture (Story 3.9), the mirror and the Senders screen (Story 3.7) need rules seeded once from the bank registry, a removed sender that never comes back, and user-added senders, all written by one repository (AD-3, AD-9).

**Approach:** A pure `reconcileSenderRules(registry, rules)` computes the additions. `SenderRepository` is the only writer and offers `applyRegistry()`, `remove(senderKey)` and `addUser(rawSender)`. `bootstrap()` runs `applyRegistry()` at app start. Build Story 3.4 as written in `epic-3-import-from-bank-sms.md`; the spine wins on conflict.

## Boundaries & Constraints

**Always:**
- **Model:** `SenderRule` and `SenderRuleOrigin { registry, user }` in `lib/domain/parsing/model/sender_rule.dart`. `SenderRule` holds `senderKey`, `bankId?`, `origin` and `disabledAt?` (UTC ms), with `isActive => disabledAt == null`, value equality and `copyWith` (with a clear flag for `disabledAt`).
- **Reconcile:** `List<SenderRule> reconcileSenderRules(List<Bank> registry, Iterable<SenderRule> rules)` in `lib/domain/parsing/rules/reconcile_sender_rules.dart`.
  - It returns one rule per registry `senderKey` that has no rule at all, active or disabled.
  - Each returned rule has `origin: registry`, the owning `bankId` and `disabledAt: null`, in registry order.
  - It is pure.
- **Repository:** `SenderRepository(AppDatabase db, Clock clock)` in `lib/data/repositories/sender_repository.dart` is the only writer of `sender_rules`. Every write runs inside one `db.transaction`, and storage failures become `DataError`s (as in `CategoryRepository._guard`).
  - `Future<List<SenderRule>> all()` and `Stream<List<SenderRule>> watchAll()`, sorted by `senderKey`.
  - `Future<int> applyRegistry([List<Bank> registry = banks])` inserts `reconcileSenderRules`' additions and returns how many. It is idempotent.
  - `Future<void> remove(String senderKey)` sets `disabledAt = clock.nowUtcMs()`. A rule that is already disabled keeps its first `disabledAt`, and a missing key throws `DataError(SenderRuleNotFound(senderKey))`.
  - `Future<AddSenderResult> addUser(String rawSender)`:
    - It normalizes the input with `normalizeSender`, and null throws `InvalidSenderError(rawSender)` (a `DomainError` in `lib/domain/errors/model/sender_errors.dart`).
    - No rule for the key: it inserts `origin: user`, with `bankId` from the registry bank owning the key, or null, and returns `added`.
    - A disabled rule: it clears `disabledAt`, keeps the origin and returns `reEnabled`.
    - An active rule: it changes nothing and returns `alreadyAdded`.
    - The UNIQUE key is never hit.
  - `AddSenderResult { added, reEnabled, alreadyAdded }` lives in the `sender_rule.dart` model file.
- **Provider:** `senderRepositoryProvider` in `lib/state/sms/sender_repository_provider.dart`, over `databaseProvider` and `clockProvider`.
- **Startup:** `bootstrap()` in `lib/main.dart` awaits `applyRegistry()` after seeding categories. A `DataError` is logged in debug builds only, the same way as the other startup steps.
- **Registry changes:** they reach users only through `applyRegistry()`; the doc on `applyRegistry` says so. There is no schema change and no `schemaVersion` bump.

**Never:** the mirror (`smsSenderMirrorProvider`), drain or import (Story 3.9); the Senders UI (Story 3.7); the onboarding command's `applyRegistry` call (Story 3.10); any drift migration; another file writing `sender_rules`.

## I/O & Edge-Case Matrix

| Scenario | State / Input | Expected |
|---|---|---|
| First start | empty table | one `registry` rule per registry key (74 today), each with its `bankId` |
| Restart | `applyRegistry()` again | 0 inserted, table unchanged |
| Removed registry key | `remove('HDFCBK')`, then `applyRegistry()` | `HDFCBK` stays disabled with its first `disabledAt`; not returned by reconcile |
| Remove twice | `remove` at t1, then at t2 | `disabledAt` stays t1 |
| Remove unknown | `remove('NOPE01')` | `DataError(SenderRuleNotFound)` |
| Registry grows | synthetic registry adds `NEWBK1` | the next `applyRegistry` inserts only `NEWBK1` |
| User adds new | `addUser(' vm-mybank-t ')` | rule `MYBANK`, `user`, `bankId` null → `added` |
| User adds registry key | `addUser('JD-HDFCBK-S')` while active | `alreadyAdded`, no write |
| User re-adds removed | `remove('HDFCBK')`, then `addUser('HDFCBK')` | `disabledAt` cleared, origin stays `registry` → `reEnabled` |
| Invalid | `addUser('+919876543210')`, `addUser('')` | `InvalidSenderError`, nothing written |

</intent-contract>

## Code Map

- `lib/data/db/tables/sender_rules.dart` -- the table: `senderKey` PK (UNIQUE), `bankId?`, `origin` CHECK `registry|user`, `disabledAt?`; row class `SenderRuleRow`; accessor `_db.senderRules`. No change.
- `lib/data/repositories/category_repository.dart` -- the pattern to copy: constructor injection, `_guard` wrapping drift errors in `DataError`, `db.transaction`, `watch()` streams and the archive "keeps its original time" behaviour.
- `lib/data/errors/category_errors.dart` -- the pattern for `DataError` causes; add `lib/data/errors/sender_errors.dart` with `SenderRuleNotFound`.
- `lib/domain/errors/model/category_errors.dart` -- the `DomainError` subclass style for `InvalidSenderError`.
- `lib/domain/parsing/rules/sender.dart` -- `normalizeSender`.
- `lib/domain/parsing/model/banks.dart`, `bank.dart` -- the registry: `banks`, `Bank.senderKeys`, `Bank.bankId`.
- `lib/state/categories/categories_provider.dart:14` -- the repository provider style. `lib/state/clock_provider.dart` -- `clockProvider`.
- `lib/main.dart` `bootstrap` (l.~44) -- add the `applyRegistry` step after `seedIfEmpty`. `test/main_test.dart` tests bootstrap.
- `test/data/repositories/category_repository_test.dart` -- repository test setup (`openTestDatabase()` from `test/support/test_database.dart`, temp-trigger fault injection). `test/support/fixed_clock.dart` -- a fixed `Clock`.

## Tasks & Acceptance

**Execution:**
- [x] `lib/domain/parsing/model/sender_rule.dart`, `lib/domain/errors/model/sender_errors.dart`, `lib/data/errors/sender_errors.dart` -- the models and errors.
- [x] `lib/domain/parsing/rules/reconcile_sender_rules.dart` + `test/domain/parsing/reconcile_sender_rules_test.dart`:
  - an empty `rules` gives every registry key;
  - active and disabled rules both suppress their key;
  - a user rule for a registry key suppresses it;
  - order and `bankId` are correct;
  - the real `banks` yields 74.
- [x] `lib/data/repositories/sender_repository.dart` + `test/data/repositories/sender_repository_test.dart`:
  - every matrix row;
  - `watchAll` emits after a write;
  - an injected write failure (temp trigger) gives `DataError` and leaves the table unchanged;
  - single writer: a source scan of `lib/` finds `senderRules` writes (`into(…senderRules)`, `update(…senderRules)`, `delete(…senderRules)`) only in `sender_repository.dart`.
- [x] `lib/state/sms/sender_repository_provider.dart` -- the provider.
- [x] `lib/main.dart` + `test/main_test.dart` -- the bootstrap step. Tests: after `bootstrap`, `sender_rules` has the registry rules; a second `bootstrap` on the same database adds none.

**Acceptance Criteria:**
- Given a fresh database, when `bootstrap` runs twice, then `sender_rules` holds exactly one `registry` row per registry key.
- Given `drift_schemas/` and `schemaVersion`, when this change lands, then neither changes.
- Given `test/architecture_test.dart`, when it runs, then it reports no violation.

## Spec Change Log

## Review Triage Log

### 2026-10-21 — Review pass
- verdicts: 27 findings — high 0, medium 0, low 21, false 6, maybe-false 0
- findings:
  - `low` `reject` (blind 1) A user rule's null `bankId` is never backfilled when its key later joins the registry. It's rare, and `parseSms` picks formats by `senderKey`, not `bankId`. The fix adds new reconcile behaviour.
  - `low` `patch` (blind 2) Moved or dropped registry keys are ignored, but the doc implies full sync. This is by design (AD-9 reconcile only adds). Fixed: the `applyRegistry` doc says it only adds missing keys.
  - `low` `reject` (blind 3) `addUser` reads the global `banks`, while `applyRegistry` takes a parameter. Production uses `banks` in both; the parameter exists for tests, and injecting it would change the spec's API.
  - `low` `patch` (blind 4) `remove` doesn't normalize its input. Fixed: it looks the key up through `normalizeSender`, with a test.
  - `low` `patch` (blind 5) The single-writer scan misses `batch.insert`, table-first and manager calls. Fixed: the regex is extended, with self-check strings.
  - `low` `patch` (blind 6) `watchAll` is unguarded. Fixed: stream errors are mapped to `DataError`. `byName` on a bad `origin` was rejected, because the table's CHECK constraint prevents it.
  - `low` `patch` (blind 7) The doc names onboarding and backup-import call sites that don't exist. Fixed: the doc says app start only today, with onboarding in Story 3.10 and backup import in Story 6.4.
  - `low` `patch` (blind 8) The registry size 74 is hard-coded in tests. Fixed: it is derived from `banks`.
  - `low` `patch` (blind 9) Missing edge tests. Fixed: re-enabling a user rule, re-enabling from a raw header, and `watchAll` sorting and re-emitting. The promotional-header part was rejected: `VM-HDFCBK-P` normalizes to the same key, so it adds nothing harmful.
  - `low` `reject` (blind 10) `copyWith` can't clear `bankId`. No caller needs it.
  - `low` `reject` (blind 11) The `SenderRule` constructor doesn't assert that the key is normalized. A model can't import `rules/sender.dart` (AD-1), and every writer normalizes or uses registry keys that `bank_coverage_test` checks.
  - `low` `patch` (edge 1) `watchAll` errors are unwrapped. Same fix as blind 6.
  - `low` `patch` (edge 2) `remove` with a raw header. Same fix as blind 4.
  - `low` `reject` (edge 3) `bankId` backfill. Same as blind 1.
  - `low` `reject` (edge 4) Registry mismatch in `addUser`. Same as blind 3.
  - `false` `reject` (edge 5) Reconcile could store an unnormalized registry key. `bank_coverage_test` already fails any registry key where `normalizeSender(key) != key`.
  - `low` `reject` (edge 6) `copyWith` can't clear `bankId`. Same as blind 10.
  - `low` `patch` (edge 7) The scan misses `batch.insert`. Same fix as blind 5.
  - `low` `patch` (verification-gap) `watchAll`'s sort order is untested. The filed disposition was defer, but the fix is one test line: covered by blind 9's fix.
  - `false` `reject` (intent C) The user-visible outcome isn't reached. The Senders UI and capture are Stories 3.7 and 3.9, as the story states.
  - `false` `reject` (intent D) Bookkeeping is missing. Finalize sets `done`; sprint status follows the PR, as in earlier stories.
  - `low` `patch` (intent E) Only app start is wired for `applyRegistry`. The onboarding and backup-import call sites belong to Stories 3.10 and 6.4. Doc fixed, same as blind 7.
  - `low` `reject` (intent) A registry failure in a release build is silent. This matches every other startup step in `bootstrap`; the next start retries.
  - `false` `reject` (intent) Reading "only writer" as `applyRegistry`. The spine and AD-3 make the repository the single writer, and `remove`/`addUser` must write.
  - `false` `reject` (intent) `addUser` attaches the registry `bankId` to a user rule. The spec specifies it, and Story 3.7 groups by `origin`, which stays `user`.
  - `low` `reject` (intent) No test asserts the schema is unchanged. The diff touches no schema file, and the drift migration test would fail on drift.
  - `false` `reject` (intent) `main()` itself isn't exercised. `main` only calls `bootstrap`, which is tested twice.

## Verification

**Commands:**
- `flutter --version` -- expected: 3.47.7 (put `C:\Users\abhin\flutter\bin\cache\dart-sdk\bin` first on PATH)
- `flutter analyze` -- expected: No issues found
- `flutter test` -- expected: all tests pass

## Auto Run Result

Status: done

**Summary:** Added `SenderRule` (with `SenderRuleOrigin` and `AddSenderResult`), the pure `reconcileSenderRules`, and `SenderRepository`, the only writer of `sender_rules`. Its methods are `all`, `watchAll`, `applyRegistry`, `remove` and `addUser`. Also added `senderRepositoryProvider`, and `bootstrap()` now applies the registry at app start. There is no schema change.

**Files changed:**
- `lib/domain/parsing/model/sender_rule.dart` -- new: the model and enums.
- `lib/domain/parsing/rules/reconcile_sender_rules.dart` -- new: computes the additions.
- `lib/domain/errors/model/sender_errors.dart`, `lib/data/errors/sender_errors.dart` -- new: `InvalidSenderError` and `SenderRuleNotFound`.
- `lib/data/repositories/sender_repository.dart` -- new: the single writer.
- `lib/state/sms/sender_repository_provider.dart` -- new: the provider.
- `lib/main.dart` -- `bootstrap` runs `applyRegistry`.
- Tests: `test/domain/parsing/reconcile_sender_rules_test.dart`, `test/data/repositories/sender_repository_test.dart` (every matrix row, fault injection, the single-writer scan) and `test/main_test.dart` (bootstrap runs twice; settings still load when the registry step fails).

**Review findings:** 27 findings, 1 pass.
- Patched: 13 low rows:
  - `remove` normalizes its input;
  - `watchAll` errors are wrapped as `DataError`;
  - the `applyRegistry` doc is accurate;
  - the single-writer scan is widened;
  - registry counts are derived;
  - the re-enable and `watchAll` ordering tests were added.
- Deferred: none.
- Rejected: 14.
  - The `bankId` backfill, registry injection in `addUser`, and clearing `bankId` in `copyWith`: low, rare, and they would add new surface.
  - The model assert, because AD-1 forbids a model importing rules.
  - The silent release failure, which matches the other startup steps.
  - The unasserted schema check and the promotional header in `addUser`: low.
  - The false intent readings, settled by Stories 3.7, 3.9, 3.10 and 6.4.

**Follow-up review recommended:** false. Patched by verdict: high 0, medium 0, low 13.

**Verification:**
- `flutter analyze`: no issues.
- `flutter test`: 1148 pass.
- `git diff` shows no change under `drift_schemas/` or `lib/data/db/`.

**Residual risks:** a user-added key that a later release adds to the registry keeps a null `bankId`.
