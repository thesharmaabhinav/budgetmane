---
title: 'Story 3.0: Captured time and game time'
type: 'feature'
created: '2026-10-21'
status: 'done'
baseline_revision: '099edcaed7c0505e65b464e2f3ab4f57a323db9e'
review_loop_iteration: 0
followup_review_recommended: false
context:
  - '{project-root}/_bmad-output/implementation-artifacts/epic-3-context.md'
  - '{project-root}/_bmad-output/planning-artifacts/epics/epic-3-import-from-bank-sms.md'
warnings: ['oversized']
deferred: []
---

<intent-contract>

## Intent

**Problem:** Survival is judged on `createdAt`. A bank SMS captured during a period but imported after its grace window would therefore be dropped from that period's survival ledger. Skipping app opens could then turn an overspent period into a survived one. The ledger has no record of when a message arrived.

**Approach:** Add an immutable, nullable `Transaction.capturedAt` (UTC epoch ms, schema v1 → v2 through `make-migrations`). Define `gameTime(t) = t.capturedAt ?? t.createdAt` once in `terms.dart` and build the survival ledger on it. Make the "pending until `graceEnd`" contract of `periodStatus`, `isSurvived` and `periodStreak` explicit in doc comments and tests (AD-8, AD-12, AD-2). The story ACs in `epic-3-import-from-bank-sms.md` are the acceptance contract.

## Boundaries & Constraints

**Always:**
- The `capturedAt` column is `INTEGER NULL` with no default. Existing rows keep null. No table is dropped or recreated, and the migration is a single `addColumn`.
- `capturedAt` is immutable like `createdAt` and `origin`. `updateManual` never writes it and copies it from the stored row. `restore` re-inserts it as given.
- `gameTime` is the only definition of game time. "Day logged" stays on `createdAt`, and the `terms.dart` header says so.
- Domain stays pure (AD-1). Generated files are regenerated, never hand-edited.

**Never:**
- No code path in this story sets `capturedAt` to non-null in production. `addManual` stores null, and Stories 3.5 and 3.9 set it later. There are no import, paste or claim paths here.
- Don't change HP, `netSpend`, `maxHp` or `carriedPenalty`, which still use `occurredAt` and the full ledger. Only the survival-ledger filter changes.
- No new `PeriodStatus` value. `inGrace` is the pending state.
- Don't touch `BudgetBmad/` (except this spec), `android/` or l10n.

## I/O & Edge-Case Matrix

| Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----------|--------------|---------------------------|----------------|
| Late-drained SMS | March limit 8000; debit 7000 (manual) + SMS debit 2000 with `occurredAt`/`capturedAt` = Mar 31, `createdAt` = Apr 10 (after `graceEnd` Apr 4) | `survivalHp(march)` = −1000; `isSurvived` at Apr 15 is false | none |
| Back-dated manual | debit 9000 Mar 15 + manual credit 2000 `occurredAt` Mar 20, `createdAt` Apr 10, `capturedAt` null | live HP 1000; `survivalHp` −1000; not survived (existing test still passes) | none |
| `capturedAt` at `graceEnd` | `capturedAt == graceEnd(march)` | excluded from survival ledger (strict `<`) | none |
| Status at the boundary | any March ledger, `now = graceEnd − 1` vs `now = graceEnd` | `inGrace` vs not `inGrace` | none |
| v1 → v2 upgrade | v1 DB with a transactions row | row intact, `captured_at` null, `user_version` 2 | none |
| Edit an imported row | stored row with `capturedAt` X, `createdAt` Y, `origin` sms; `updateManual` changes amount | returned and stored row keep X, Y, sms | none |

</intent-contract>

## Code Map

- `lib/data/db/tables/transactions.dart` -- add `IntColumn get capturedAt => integer().nullable()();` after `createdAt`; mention it in the class doc as immutable.
- `lib/data/db/app_database.dart:38` -- `schemaVersion => 1`. Bump to 2 and add `onUpgrade: stepByStep(from1To2: (m, schema) async => m.addColumn(schema.transactions, schema.transactions.capturedAt))`, importing the generated `app_database.steps.dart`. Keep `onCreate` and `beforeOpen`.
- `build.yaml` -- drift_dev options are already set: `schema_dir: drift_schemas/`, `test_dir: test/drift/`, database `default`. `make-migrations` writes `drift_schemas/default/drift_schema_v2.json`, `lib/data/db/app_database.steps.dart`, `test/drift/default/migration_test.dart` and `test/drift/default/generated/schema_v2.dart`, and refreshes `generated/schema.dart`.
- `test/drift/default/schema_v1_test.dart` -- its header says it stands in only "until a second schema version exists", and `migrateAndValidate(db, 1)` fails once `schemaVersion` is 2. Deletions are blocked by policy, so replace its body with a v1 → v2 data test: insert a row with `generated/schema_v1.dart`'s `DatabaseAtV1`, migrate, and assert the row is intact with `capturedAt` null. Do not edit the generated `migration_test.dart`.
- `test/data/db/schema_test.dart` -- expects `user_version` 1 and `schemaVersion` 1 ("fresh open"), and `_expectedColumns['transactions']`. Update to 2 and add `'captured_at': ('INTEGER', false, 0)`.
- `lib/domain/ledger/model/transaction.dart` -- add optional `this.capturedAt` (`int?`) to the constructor, field, `==`, `hashCode` and the doc comment. `Object.hash` takes at most 20 arguments, and 15 fits.
- `lib/data/repositories/transaction_repository.dart` -- `_toCompanion` (~L160) and `_toModel` (~L176) map `capturedAt`. `updateManual` (~L87) passes `capturedAt: existing.capturedAt` and leaves it out of the update companion. Update its doc to list `capturedAt` with the kept fields. `addManual` leaves it null.
- `lib/domain/game/rules/terms.dart` -- the header gains "game time" and a line that "day logged" uses `createdAt`, not game time. Add `int gameTime(Transaction t)` above `survivalHp`. `survivalHp` L112-115 filters `gameTime(t) < cutoff`, and its doc at L94 changes to "game time". The `isFinal` doc (L37-40) says "rows whose game time is at or after", and pending wording goes on `isFinal`, `isSurvived` and `periodStreak`.
- `lib/domain/game/rules/period_status.dart:23` and `lib/domain/budget/model/period_status.dart:15` -- doc for `inGrace` says the period's survival is "pending" (AD-8).
- `lib/domain/game/model/game_snapshot.dart:32` -- doc lists the non-money attributes. Add `capturedAt`.
- Tests: `test/domain/game/terms_test.dart` (helper `tx` at L43 gains `int? capturedAt` and `TransactionOrigin origin`; reuse the `march`, `limits` and `istMs` fixtures), `test/domain/game/period_status_test.dart` (the inGrace group at L94), `test/domain/ledger/transaction_test.dart` (`make()` and the equality test at L82), `test/data/repositories/transaction_repository_test.dart` ("keeps the import fields" at L258; `add()` for the null check), `test/state/game_snapshot_provider_test.dart` (the `sms` row at L167).

## Tasks & Acceptance

**Execution:**
- `lib/data/db/tables/transactions.dart`, `lib/data/db/app_database.dart` -- add the column, bump to v2 and run `dart run drift_dev make-migrations`, then `dart run build_runner build --delete-conflicting-outputs`. Wire `stepByStep` from the generated steps file and commit every generated output. This is the AD-12 migration path.
- `test/drift/default/schema_v1_test.dart`, `test/data/db/schema_test.dart` -- repurpose as the v1 → v2 data-preservation test and update to v2 expectations. Keeps the suite green and proves existing rows keep null.
- `lib/domain/ledger/model/transaction.dart` + `test/domain/ledger/transaction_test.dart` -- add the field. The equality test asserts `make(capturedAt: 1) != make()` and that the hash codes match for equal values.
- `lib/data/repositories/transaction_repository.dart` + its test -- map the field and keep it on update. Extend "keeps the import fields" with `capturedAt: 1500` on the imported row, then assert the returned and stored row keep `capturedAt`, `createdAt` and `origin`. Assert `addManual` stores `capturedAt` null.
- `lib/domain/game/rules/terms.dart` + `test/domain/game/terms_test.dart` -- `gameTime` and the survival filter. Tests: `gameTime` returns `capturedAt` when set and `createdAt` otherwise; the late-drained SMS row from the matrix; `capturedAt` exactly at `graceEnd` is excluded. The existing back-dated-credit test stays.
- `lib/domain/game/rules/period_status.dart`, `lib/domain/budget/model/period_status.dart` + `test/domain/game/period_status_test.dart` -- update the pending docs. Add a test asserting `inGrace` at `graceEnd(march) − 1` and not `inGrace` at `graceEnd(march)`.
- `lib/domain/game/model/game_snapshot.dart` + `test/state/game_snapshot_provider_test.dart` -- update the doc. Give the `sms` row `capturedAt` and assert `storedSms.capturedAt`.

**Acceptance Criteria:**
- Given a fresh install, when the database opens, then `user_version` is 2 and `transactions.captured_at` is a nullable INTEGER with no default.
- Given the generated `migration_test.dart`, when `flutter test` runs, then the v1 → v2 step migration validates against both committed snapshots.
- Given a manual entry, when `addManual` stores it, then `capturedAt` is null.
- Given `periodStreak` with the most recent period still before `graceEnd`, when it runs, then that period is skipped (the existing "skips a period still in grace" test still passes).

## Spec Change Log

## Review Triage Log

### 2026-10-21 — Review pass
- verdicts: 24 findings — high 0, medium 0, low 16, false 8, maybe-false 0
- findings:
  - `low` `reject` (verification-gap) The generated `migration_test.dart` data-integrity test has empty lists, so it checks no data — drift's own template says add-column migrations need no data test, and real v1 → v2 data survival is asserted in `schema_v1_test.dart`. The spec keeps the generated file untouched.
  - `low` `patch` (intent) The epic asks for a manual back-dated debit test, but only a credit test existed — added "back-dated debit created after grace changes HP but not survival" in `terms_test.dart`.
  - `false` `reject` (intent) The paste half of "manual entry or paste → null" is unexercised — no paste path exists yet (Story 3.5). Nothing can set it, so nothing can be wrong.
  - `false` `reject` (intent) The `isSurvived` and `periodStreak` pending checks rely on existing tests — those tests ("a period still in grace is not survived yet", "skips a period still in grace") run the unchanged code paths. There is no gap.
  - `low` `patch` (intent) No test drives game time through `periodStatus` — added a `period_status_test.dart` case where a late-drained SMS turns March into `debt`. Grouped with blind #6.
  - `low` `reject` (intent) Same empty migration template as the first finding — same reason.
  - `false` `reject` (intent) Restore with a non-null `capturedAt` is untested — "keeps the import fields" inserts the row through `restore()` and then asserts the stored `capturedAt` is 1500. `updateManual` never writes it, so the value can only come from `restore`.
  - `false` `reject` (intent) `epic-3-context.md` was edited inside `BudgetBmad/` — this build-auto run's step-01 recompiled it through the sanctioned compile-epic-context subagent, which is a BMAD workflow write. Its `min(receivedAtMs, createdAt)` matches spine AD-9 line 206.
  - `low` `reject` (edge) The constructor accepts `capturedAt > createdAt` or a negative value — no code path sets `capturedAt` in this story. The guard needs a new `DomainError` type (new public surface), and the clamp belongs to Story 3.9's import.
  - `low` `reject` (edge) A manual-origin row can carry `capturedAt` — this is unreachable, because `addManual` never sets it and `updateManual` copies the stored value. A guard adds new surface for a state no caller can produce.
  - `low` `reject` (edge) Empty migration data template — duplicate of the first finding, same reason.
  - `false` `reject` (blind #1) `epic-3-context.md` was edited as app work — same refutation as the intent finding above.
  - `false` `reject` (blind #2) The spec is missing from the diff — it was deliberately left out as the claims file, and it is committed with the change.
  - `low` `reject` (blind #3) Empty migration data template — duplicate, same reason.
  - `low` `patch` (blind #4) The `gameTime` "is capturedAt when set" test could not tell `capturedAt` from `occurredAt` — gave the row three distinct times (occurred Mar 20, captured Mar 31, created Apr 10).
  - `low` `patch` (blind #5) The "captured exactly at graceEnd" test also had `createdAt = graceEnd`, so it passed under the old filter — moved `createdAt` to Apr 10 and added the `graceEnd − 1` included case.
  - `low` `patch` (blind #6) No end-to-end `periodStatus` test, and the boundary test only asserted not-inGrace — the boundary now asserts `survived`, plus the late-SMS `debt` case (grouped with the intent finding above).
  - `low` `reject` (blind #7) Constructor has no `capturedAt` invariant — duplicate of the edge finding, same reason.
  - `low` `patch` (blind #8) The `TransactionsNotifier.edit` doc omitted `capturedAt` from the fields that never change — added it.
  - `low` `reject` (blind #9) `toString` doesn't print `capturedAt` — this is pre-existing design: `toString` omits every timestamp (`occurredAt`, `createdAt`). It is a debugging nicety, not a defect from this change.
  - `false` `reject` (blind #10) `schema_test` never checks that `captured_at` has no default — the existing test "no column has a database default" iterates every column of every table in `_expectedColumns`, including `captured_at`.
  - `low` `patch` (blind #11) The column doc had an awkward parenthetical about who sets `capturedAt` — reworded `transactions.dart` to name SMS import, including a claimed paste row.
  - `low` `patch` (blind #12) Duplicate `select` query in the `addManual` test — dropped it and asserted `row.capturedAt` instead. The rename of `schema_v1_test.dart` was rejected: policy blocks moves and deletes, and its header explains its role.
  - `false` `reject` (blind #13) Delete/restore of a captured row is untested — same refutation as the restore finding above.

## Design Notes

`gameTime` is defined next to `graceEnd`, so survival, and later Epic 4's unlock and XP dating, all share one cutoff:

```dart
/// A transaction's game time (AD-8): when it arrived, if captured from an
/// SMS, else when it was created. Never `occurredAt`.
int gameTime(Transaction t) => t.capturedAt ?? t.createdAt;
```

`schema_v1_test.dart` is repurposed instead of deleted because the agent policy blocks deletions. Its name still fits, because it tests what happens to v1 data.

## Verification

**Commands:**
- `flutter --version` -- expected: 3.47.7
- `dart run drift_dev make-migrations` -- expected: writes the v2 snapshot, steps file and migration test without errors
- `flutter analyze` -- expected: No issues found
- `flutter test` -- expected: all tests pass, including `test/drift/default/migration_test.dart`
- `git status` -- expected: generated files (`app_database.g.dart`, `app_database.steps.dart`, `drift_schema_v2.json`, `test/drift/default/generated/*`, `migration_test.dart`) are all staged with the change

## Auto Run Result

Status: done

**Summary:** `Transaction.capturedAt` (nullable, immutable, UTC epoch ms) now exists end to end, with schema v1 → v2 through `make-migrations` (a single `addColumn` step). `gameTime(t) = capturedAt ?? createdAt` is defined once in `terms.dart`, and `survivalHp` builds its survival ledger on it. The pending-until-`graceEnd` contract is documented on `isFinal`, `isSurvived`, `periodStreak`, `periodStatus` and `PeriodStatus.inGrace`. No production path sets `capturedAt` yet (Stories 3.5 and 3.9 will).

**Files changed:**
- `lib/data/db/tables/transactions.dart` — new `capturedAt` column and doc.
- `lib/data/db/app_database.dart` — `schemaVersion` 2, `stepByStep(from1To2: addColumn)`.
- `lib/data/db/app_database.g.dart`, `lib/data/db/app_database.steps.dart`, `drift_schemas/default/drift_schema_v2.json`, `test/drift/default/generated/schema.dart`, `test/drift/default/generated/schema_v2.dart`, `test/drift/default/migration_test.dart` — generated by drift_dev / build_runner.
- `lib/domain/ledger/model/transaction.dart` — `capturedAt` field, equality, hash, doc.
- `lib/data/repositories/transaction_repository.dart` — maps `capturedAt` both ways; `updateManual` keeps the stored value.
- `lib/domain/game/rules/terms.dart` — `gameTime`, survival filter, game-time and pending docs.
- `lib/domain/game/rules/period_status.dart`, `lib/domain/budget/model/period_status.dart`, `lib/domain/game/model/game_snapshot.dart`, `lib/state/transactions/transactions_provider.dart` — doc updates.
- `test/drift/default/schema_v1_test.dart` — repurposed as the v1 → v2 data-preservation test.
- `test/data/db/schema_test.dart`, `test/data/repositories/transaction_repository_test.dart`, `test/domain/ledger/transaction_test.dart`, `test/domain/game/terms_test.dart`, `test/domain/game/period_status_test.dart`, `test/state/game_snapshot_provider_test.dart` — v2 expectations and new game-time, boundary and immutability tests.
- `BudgetBmad/_bmad-output/implementation-artifacts/epic-3-context.md` — recompiled by this run's step-01 (it was stale relative to the planning artifacts).

**Review findings:** 24 findings: 8 patches applied, all `low` (7 entries); 0 deferred; 16 rejected (8 `false`, 8 `low`). Every reason is recorded in the Review Triage Log above.

**Follow-up review recommended:** false. The patched entries were 0 high, 0 medium and 7 low.

**Verification:**
- `flutter --version` → 3.47.7.
- Re-running `dart run drift_dev make-migrations` produced no diff.
- `flutter analyze` → No issues found.
- `flutter test` → 998 passed after the patches. Before them, 995 passed in the orchestrator run; the subagent's parallel run had one timing flake in `budget_views_benchmark_test.dart`, which passed on rerun.

**Residual risks:**
- `Transaction` does not enforce `capturedAt ≤ createdAt` or null-on-manual. Story 3.9's import must apply the `min(receivedAtMs, createdAt)` clamp from AD-9.
- The generated `migration_test.dart` data-integrity test still has empty lists. Data survival is covered by `schema_v1_test.dart`.
