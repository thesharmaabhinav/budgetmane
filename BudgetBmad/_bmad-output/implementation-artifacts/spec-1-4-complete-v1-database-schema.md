---
title: 'Story 1.4: Complete v1 database schema'
type: 'feature'
created: '2026-10-17'
status: 'done'
route: 'dispatch'
baseline_commit: '13095b7c322f477ced27ffed69660d7aa39e6922'
review_loop_iteration: 0
context:
  - '{project-root}/_bmad-output/implementation-artifacts/epic-1-context.md'
  - '{project-root}/_bmad-output/planning-artifacts/architecture/architecture-BudgetMane-2026-10-15/ARCHITECTURE-SPINE.md'
---

<frozen-after-approval reason="human-owned intent — do not modify unless human renegotiates">

## Intent

**Problem:** Both dev lanes need one fixed v1 schema before they start, or they will write competing drift migrations during `v0.x`.

**Approach:** Create the drift `AppDatabase` in `lib/data/db/` with exactly the eight spine tables at `schemaVersion = 1`. Commit the generated code, the `make-migrations` v1 snapshot and its generated schema test, and add an in-memory database helper and schema tests. There are no repositories, providers or seed data yet (seeding is Story 1.9).

**Decisions (human, 2026-10-17):** (1) Turn Android Auto Backup off in this story with `android:allowBackup="false"` in the main manifest, which closes the Story 1.1 deferred item. (2) Add a CI step that re-runs `make-migrations` before the existing fail-on-diff check. (3) Keep the full spec (~2000 tokens): it is one goal, with no part that ships separately.

## Boundaries & Constraints

**Always:** Columns and constraints match the epic's table and the spine exactly (AD-6, AD-8, AD-9, conventions). Timestamps are `integer` UTC epoch ms. Money is a pair of columns (`…Minor` integer + 3-letter currency). Entity ids are UUID v4 text supplied by callers (no DB default). `PRAGMA foreign_keys = ON` is set on every open. Generated files are produced by tools, never hand-edited.

**Never:** Persist derived state (HP, max HP, ratio, carry amount, totals, XP, level, streaks — AD-2). Add a direct `sqlite3`/`sqlite3_flutter_libs` dependency or any network dependency. Touch `domain/`, `state/`, `ui/`, l10n, `BudgetBmad/`, `.claude/`, `graphify-out/` or the workspace file.

## I/O & Edge-Case Matrix

| Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----------|--------------|---------------------------|----------------|
| Fresh open | in-memory DB | `user_version = 1`; `sqlite_master` lists exactly the 8 tables | N/A |
| Duplicate `sourceHash` | two transactions with the same non-null hash | second insert rejected; two null hashes allowed | `SqliteException` (UNIQUE) |
| Duplicate slug / senderKey / awardId | second row with the same value | rejected | UNIQUE violation |
| Active budgets | two budgets in one category with `endedAt` null | second rejected; any number of ended budgets allowed | UNIQUE (partial index) |
| Unknown category | transaction or budget with a missing `categoryId` | rejected | FOREIGN KEY violation |
| Bad enum text | `direction='spend'`, `status='new'`, `origin='import'`, sender `origin='bank'` | rejected | CHECK violation |

</frozen-after-approval>

## Code Map

- `pubspec.yaml` -- drift 2.35.2, drift_flutter 0.3.1, drift_dev 2.35.1, build_runner 2.16.2 are already present; no pubspec change is needed. `drift/native.dart` (`NativeDatabase.memory()`) ships with drift.
- `lib/data/` -- holds only `.gitkeep` (leave it; deletions are blocked).
- `test/architecture_test.dart` L85-87 -- `data/` must not import `state/` or `ui/`; otherwise free. Scans only `lib/`. Do not edit.
- `.github/workflows/build.yml` L49-56 -- runs `build_runner build` then fails on any diff, so committed `*.g.dart` must match regeneration.
- `android/app/src/main/AndroidManifest.xml` L2-5 -- `<application>` has no `allowBackup`, so Auto Backup is on by default.
- `analysis_options.yaml` -- no generated-file excludes; generated code must still give zero issues (add an `exclude` only for generated test files if they produce lints).
- `test/support/fixed_clock.dart` -- existing helper; put the DB helper beside it.
- GymMane uses no drift, so there is nothing to port and no `CREDITS.md` change.

## Tasks & Acceptance

**Execution:**
- [x] `build.yaml` -- `drift_dev` options: `databases: {default: lib/data/db/app_database.dart}`, `schema_dir: drift_schemas/`, `test_dir: test/drift/`.
- [x] `lib/data/db/tables/*.dart` -- one file per table (`transactions`, `categories`, `budgets`, `budget_limits`, `budget_resets`, `sender_rules`, `settings`, `award_unlocks`) per the Design Notes.
- [x] `lib/data/db/app_database.dart` -- `@DriftDatabase(tables: [...])` `AppDatabase(QueryExecutor e)`, `schemaVersion => 1`, a `MigrationStrategy` with `onCreate: m.createAll()` and `beforeOpen` enabling foreign keys, and `factory AppDatabase.open()` using `driftDatabase(name: 'budgetmane')`. Commit `app_database.g.dart`.
- [x] Run `dart run build_runner build --delete-conflicting-outputs`, then `dart run drift_dev make-migrations`; commit `drift_schemas/default/drift_schema_v1.json` and everything generated under `test/drift/`.
- [x] `.github/workflows/build.yml` -- in the regenerate step, run `dart run drift_dev make-migrations` after `build_runner build` and before the diff check.
- [x] `android/app/src/main/AndroidManifest.xml` -- add `android:allowBackup="false"` to `<application>`; the debug and profile manifests stay as they are.
- [x] `test/support/test_database.dart` -- `AppDatabase openTestDatabase()` over `DatabaseConnection(NativeDatabase.memory(), closeStreamsSynchronously: true)`.
- [x] `test/data/db/schema_test.dart` -- cover every matrix row. Assert each table's columns via `PRAGMA table_info` against an expected map, and that no column name matches the AD-2 derived-state list (`carry_penalty` is the allowed flag).

**Acceptance Criteria:**
- Given `flutter test`, when it runs, then the new schema tests, the generated `test/drift/` tests and `architecture_test.dart` pass.
- Given a clean checkout, when `build_runner build` and `make-migrations` are re-run, then `git status` shows no changes.
- Given `flutter analyze`, when it runs, then it reports no issues.
- Given the PR, when it is opened, then its description has the schema checklist: every spine entity column, the 12 `AppSettings` storage keys, every UNIQUE and the partial index, each ticked.

## Implementation Notes

- **Implemented by a subagent** and verified here: `flutter analyze` reports no issues, `flutter test` passes 93 tests, and re-running the generators leaves every file byte-identical.
- **Schema test at v1:** drift_dev 2.35.1's `make-migrations` writes only `drift_schemas/default/drift_schema_v1.json` until a second version exists; it does not yet write `migration_test.dart` or the `test/drift/` helpers.
  - The helpers in `test/drift/default/generated/` therefore came from `dart run drift_dev schema generate --data-classes --companions drift_schemas/default/ test/drift/default/generated/`, the same command `make-migrations` uses from v2 on.
  - `test/drift/default/schema_v1_test.dart` was written by hand. It runs `SchemaVerifier.migrateAndValidate(db, 1)` against the snapshot. It is deliberately not named `migration_test.dart`, so `make-migrations` will still write its own template at v2.
- **Lint:** `transactions.dart` and `sender_rules.dart` carry `// ignore_for_file: recursive_getters`, because a drift CHECK constraint refers to its own column getter.
- **Currency length** is enforced by drift's companion validation, not by a SQL CHECK. Raw SQL inserts bypass it; repositories go through companions.
- **Review patches (triage #1–8)** were applied by the same subagent.
  - The v1 snapshot was overwritten in place (`drift_dev schema dump`) to add `transactions_sender_key`, because the schema is unreleased.
  - CI now also runs `drift_dev schema generate` for `test/drift/default/generated/`.
  - `.gitattributes` pins `drift_schemas/**` to LF.
  - `CheckReleaseManifestTask` fails without `allowBackup="false"`. Verified locally with the Android Studio JBR: `:app:verifyFdroidReleasePermissions` passes, and fails with the attribute removed.
  - After the patches, the generators leave every file byte-identical, `flutter analyze` reports no issues, and `flutter test` passes 100 tests.
- **CI:** `build_runner` 2.16 warns that `--delete-conflicting-outputs` is now ignored. The flag is harmless and was left in place.

## Spec Change Log

## Review Triage Log

| # | Layer | Finding | Verdict | Route | Evidence |
|---|---|---|---|---|---|
| 1 | verification-gap | Nothing checks `allowBackup="false"` in the merged release manifest | medium | patch | `CheckReleaseManifestTask` reads only `uses-permission` nodes, so dropping the attribute or merging `true` passes every check. Extend the task. |
| 2 | verification-gap, blind | Currency-length rule (`withLength(3,3)`) untested | medium | patch | Every insert uses `'INR'`, and `PRAGMA table_info` and the snapshot can't see a companion-side validator, so removing it passes. Add a test. |
| 3 | blind, edge, verification-gap | CI doesn't regenerate `test/drift/default/generated/`; the workflow comment overclaims | medium | patch | At v1, `make-migrations` writes only the JSON (`make_migrations.dart:145`), so stale helpers pass the diff gate. Add the `schema generate` command and reword the comment. |
| 4 | edge | Snapshot breaks `make-migrations` after a Windows CRLF checkout | medium | patch | `core.autocrlf=true`, no `.gitattributes`, and `make_migrations.dart:356` compares the string exactly, so it exits "already exists and differs". Add `drift_schemas/** text eol=lf`. |
| 5 | blind | No `transactions(sender_key)` index for AD-9 content matching | low | patch | Contradicts the Design Notes claim that lanes won't need an index migration; a one-line `@TableIndex` while v1 is unreleased. |
| 6 | blind | Referenced-row delete covered only for transactions→categories | low | patch | Direct test additions: budgets→categories, and limits/resets→budgets. |
| 7 | verification-gap | Columns test ignores `dflt_value` | low | patch | A DB default on an id (the spec says callers supply ids) would pass. Assert `dflt_value` is null. |
| 8 | edge | `schema_v1_test` leaks the db when validation throws | low | patch | Direct correction: `addTearDown(db.close)`. |
| 9 | blind, edge | No SQL CHECK for currency length/case | low | reject | All writes go through companions (repositories), and the spine puts validation in domain constructors; raw SQL writes aren't reachable. It would add guards. |
| 10 | blind, edge | No CHECKs tying the converted pair, manual⇔null `sourceHash`, `amount > 0`, `ended ≥ started`, `seen ≥ unlocked`, `json_valid` | low | reject | Spine conventions put entry validation in domain models, and repositories reject invalid models. Each is a new guard for a state no caller reaches. |
| 11 | blind, edge | `budget_limits.currency` not tied to the budget's currency | low | reject | The column is required by the epic's table. `BudgetRepository` (Epic 2) owns both tables and writes the limit in the budget's currency; a composite FK adds surface. |
| 12 | blind, edge | `allowBackup=false` still allows Android 12+ device-to-device transfer | false | reject | The human decision was `allowBackup="false"` so the ledger never reaches Drive. D2D is a local transfer to the user's own new phone, not a Drive backup. |
| 13 | blind, edge | No `onUpgrade` or downgrade guard | low | reject | Unreachable at v1; Android refuses downgrade installs, and the v2 author adds the step migration through `make-migrations`. |
| 14 | blind | `AppDatabase.open()` untested | low | reject | It needs the platform plugin (path_provider) and is one line; repository tests use the in-memory helper by design. |
| 15 | blind | AD-2 guard misses plurals and compounds | low | reject | `_expectedColumns` already pins every column exactly, so a new column fails the columns test first. |
| 16 | blind | PR schema checklist and the 12 settings keys aren't in the diff | false | reject | The checklist is a PR-description AC, written when the PR opens; the Design Notes fix the keys as `AppSettings` field names, and the model arrives in Story 1.8. |
| 17 | blind | Redundant import; global `dontWarnAboutMultipleDatabases` | false | reject | `drift/native.dart` supplies `SqliteException`, which is used. Each `flutter test` file runs in its own isolate, so the flag doesn't leak. |
| 18 | edge | Spec claims a tool-generated schema test | false | reject | Implementation Notes record the hand-written test, and the fix would edit the spec. |

## Design Notes

- **Names:** Dart getters are camelCase as in the spine; SQL names are drift's default snake_case (`amount_minor`). Use `@DataClassName('<Entity>Row')` (`TransactionRow`, `CategoryRow`, …) so generated classes never clash with future domain entities.
- **Enums** are `text()` with `check(col.isIn([...]))`, not `textEnum`, because no domain enums exist yet; repositories map them later. Currencies are `text().withLength(min: 3, max: 3)`.
- **Keys:** `transactions`, `categories` and `budgets` use `id` text PKs. `settings` PK `key`, `sender_rules` PK `senderKey`, and `award_unlocks` PK `awardId` (a PK gives the required UNIQUE). `budget_limits` PK `(budgetId, effectiveFrom)` and `budget_resets` PK `(budgetId, at)` make "latest version" deterministic without inventing id columns.
- **FKs:** `transactions.categoryId` and `budgets.categoryId` → `categories.id`; `budget_limits.budgetId` and `budget_resets.budgetId` → `budgets.id`; all default NO ACTION, so a referenced category can't be hard-deleted.
- **Indexes:** `@TableIndex.sql('CREATE UNIQUE INDEX budgets_one_active ON budgets (category_id) WHERE ended_at IS NULL')`, plus plain indexes on `transactions(occurred_at)` and `transactions(category_id)` for the ledger, so the lanes don't need a migration for them later.
- **Settings keys** are the `AppSettings` field names verbatim (`periodStartDay`, …, `awardsShelfOpenedAt`); only `SettingsRepository` (Story 1.8) writes them.

## Verification

**Commands:**
- `dart run build_runner build --delete-conflicting-outputs; dart run drift_dev make-migrations; git status --porcelain` -- expected: only intended new files, and none on a second run
- `flutter analyze` -- expected: "No issues found!"
- `flutter test` -- expected: all pass
