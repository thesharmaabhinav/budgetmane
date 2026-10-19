---
title: 'Story 2.1: Budget model and repository'
type: 'feature'
created: '2026-10-19'
status: 'done'
baseline_commit: '9fdb552a94cf0a1ff1c5e0afa110bc2dff6f5f57'
review_loop_iteration: 0
followup_review_recommended: false
context:
  - '{project-root}/_bmad-output/implementation-artifacts/epic-2-context.md'
warnings: ['oversized']
deferred:
  - summary: >-
      If the device clock is set back, updateLimit, reset and end store "now" below startedAt or below the budget's latest effectiveFrom.
    evidence: |-
      BudgetRepository writes clock.nowUtcMs() as specified, with no monotonic check. Whether this is a defect depends on Story 2.2's rules.
      If 2.2 picks "the latest version with effectiveFrom < period.end" by timestamp, a limit written after the clock goes back sorts before older versions. It then changes past periods' limits and is ignored for the current one.
      An end before startedAt would also leave the budget with no period.
      To settle it, Story 2.2 should define how a timestamp going backwards is handled, either by insertion order or by clamping, and test it.
    location: >-
      lib/data/repositories/budget_repository.dart (updateLimit, reset, end)
    severity: medium (unverified)
---

<intent-contract>

## Intent

**Problem:** The v1 schema already has `budgets`, `budget_limits` and `budget_resets`, but there is no domain model for them and nothing writes them. Stories 2.2–2.5 (periods, HP, carry, snapshot) need one consistent, ordered budget history to read.

**Approach:** Add `Budget`, `BudgetLimit` and `BudgetReset` models in `lib/domain/budget/model/`, and `BudgetRepository` as the only writer of the three tables. It takes "now" from an injected `Clock`, never from callers, and exposes watch streams that return limits and resets in a deterministic order.

## Boundaries & Constraints

**Always:**
- A budget's `currency` comes from its first limit and never changes. `categoryId` never changes. There is no hard delete; "delete" is `end`.
- Every write runs in one `db.transaction` inside a `_guard` like `CategoryRepository`'s: `DomainError`s and `DataError`s pass through, and other `Exception`s become a `DataError`. A refused call writes nothing.
- `effectiveFrom`, `at`, `startedAt` and `endedAt` all equal `clock.nowUtcMs()` at call time.
- Limits are read ordered by `(effectiveFrom, rowid)` and resets by `(at, rowid)`, both ascending.
- Follow AD-1 (domain imports only `domain/`), AD-3 (the repository reads `categories` but never writes it and never calls another repository) and AD-4 (`Money`, never a bare int).

**Never:**
- No schema change, no `schemaVersion` bump, no new tables or columns.
- No method that changes `categoryId` or `currency`, no delete method, and no parameter that takes a timestamp.
- No HP, period or carry maths (that is Story 2.2+). No Riverpod providers or UI.
- Don't update or delete an existing `budget_limits` or `budget_resets` row.

## I/O & Edge-Case Matrix

| Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----------|--------------|---------------------------|----------------|
| Create | active category `c`, `Money(800000,'INR')`, carry false, now=T | budget `{currency INR, startedAt T, endedAt null}` plus limit `(800000 INR, effectiveFrom T)` | none |
| Second active budget | `c` already has an active budget | nothing written | `DataError(BudgetAlreadyActive(c))` |
| Unknown or archived category | `categoryId` missing, or `archivedAt != null` | nothing written | `DataError(CategoryNotFound)` / `DataError(CategoryArchived)` |
| Invalid limit | limit ≤ 0 on `create` or `updateLimit` | nothing written | `InvalidAmountError` |
| Wrong currency | `updateLimit` with USD on an INR budget | nothing written | `CurrencyMismatchError` |
| Update limit | active budget, new limit, now=T2 | new limit row at T2; earlier rows unchanged | none |
| Reset | active budget, now=T3 | one `budget_resets` row `(id, T3)`; no other table changes | none |
| End | active budget, now=T4 | `endedAt = T4`; a new budget can then be created for the same category | none |
| Ended budget | any of `updateLimit`/`reset`/`end`/`setCarryPenalty` | nothing written; `endedAt` unchanged | `DataError(BudgetEnded(id))` |
| Unknown budget id | any mutator | nothing written | `DataError(BudgetNotFound(id))` |
| Same-ms tie | `updateLimit` then `reset` at the same T | both stored; the read order is stable across reads | none |
| Same-ms duplicate | a second `updateLimit` on the same budget at the same T | the first version is kept | `DataError` (primary key) |

</intent-contract>

## Code Map

- `lib/data/db/tables/budgets.dart`, `budget_limits.dart`, `budget_resets.dart` -- read-only. `budget_limits` has primary key `(budgetId, effectiveFrom)` and `budget_resets` has `(budgetId, at)`. The partial unique index `budgets_one_active` backs the one-active-budget rule. Generated row classes are `BudgetRow`, `BudgetLimitRow` and `BudgetResetRow` in `app_database.g.dart`.
- `lib/data/db/app_database.dart` -- read-only. `PRAGMA foreign_keys = ON`; `schemaVersion` is 1.
- `lib/data/repositories/category_repository.dart` -- pattern to copy: constructor injection, `_guard`, `DataError(CategoryNotFound(id))`, and `customSelect` reads of other tables.
- `lib/data/errors/category_errors.dart` -- `CategoryNotFound` is reused as the `DataError` cause for an unknown category.
- `lib/data/errors/data_error.dart` -- `DataError(cause)`.
- `lib/domain/errors/model/` -- reuse `InvalidAmountError(String input)`, `CurrencyMismatchError(left, right)` and `InvalidCurrencyError` (all `DomainError`).
- `lib/domain/money/model/money.dart` -- `Money(amountMinor, currency)`, which validates ISO codes.
- `lib/domain/time/model/clock.dart` -- `Clock.nowUtcMs()`. `test/support/fixed_clock.dart` provides `FixedClock(ms)`, but it is immutable, so the tests need a mutable clock.
- `test/support/test_database.dart` -- `openTestDatabase()` opens the in-memory drift DB.
- `test/data/repositories/category_repository_test.dart` -- test style, plus `failCategoryWrites`-style temporary triggers for fault injection.

## Tasks & Acceptance

**Execution:**
- `lib/domain/budget/model/budget.dart` -- `final class Budget{id, categoryId, currency, carryPenalty, startedAt, int? endedAt}` with an `isActive` getter, value equality and `toString`. Throws `InvalidCurrencyError` for a non-ISO currency.
- `lib/domain/budget/model/budget_limit.dart` -- `final class BudgetLimit{budgetId, Money limit, int effectiveFrom}`. The constructor takes a required `budgetCurrency` (not stored) and throws `CurrencyMismatchError(budgetCurrency, limit.currency)` when they differ, or `InvalidAmountError('${limit.amountMinor}')` when `amountMinor <= 0`. Value equality.
- `lib/domain/budget/model/budget_reset.dart` -- `final class BudgetReset{budgetId, int at}` with value equality.
- `lib/data/errors/budget_errors.dart` -- `DataError` causes `BudgetNotFound(id)`, `BudgetEnded(id)`, `BudgetAlreadyActive(categoryId)` and `CategoryArchived(id)`, in the style of `category_errors.dart`.
- `lib/data/repositories/budget_repository.dart` -- `BudgetRepository(AppDatabase, Uuid, Clock)` with these methods:
  - `create({categoryId, Money limit, bool carryPenalty}) → Budget`
  - `updateLimit(budgetId, Money limit) → BudgetLimit`
  - `reset(budgetId) → BudgetReset`
  - `end(budgetId) → Budget`
  - `setCarryPenalty(budgetId, bool) → Budget`
  - `watchBudgets()`, ordered by `startedAt`, then id
  - `watchLimits()` and `watchResets()`, using the orders above. Order by `rowid` with a `CustomExpression<int>('rowid')` ordering term.
  - Each mutator constructs the domain model before writing, so domain errors write nothing. Mutators check the target row inside the transaction: missing, ended, archived or already active each give the typed `DataError` cause.
  - A doc comment says the only writer of the three tables (AD-3).
- `test/domain/budget/budget_model_test.dart` -- currency mismatch, zero or negative limit, invalid currency, equality, `isActive`.
- `test/data/repositories/budget_repository_test.dart` -- every matrix row against `openTestDatabase()` with a small mutable test clock. Also a storage fault (temporary trigger) on `budget_limits` during `create`, which must leave no `budgets` row (atomicity).

**Acceptance Criteria:**
- Given a `BudgetRepository`, when its public API is listed, then it has no method that changes `categoryId` or `currency`, no delete, and no parameter typed or named as a timestamp.
- Given a write failure partway through `create`, when it is caught, then neither a `budgets` row nor a `budget_limits` row exists.
- Given the change, when `flutter analyze` and `flutter test` run, then there are zero issues and every test passes, including `test/architecture_test.dart`.

## Spec Change Log

## Review Triage Log

### 2026-10-19 — Review pass
- verdicts: 30 findings — high 0, medium 0, low 17, false 10, maybe-false 3
- findings:
  - `[low]` `[reject]` blind: `_toLimit` validates the stored currency against itself — Only the repository writes these rows, and every write is checked. A real fix needs a join, which adds complexity for a state nothing can produce.
  - `[low]` `[reject]` blind: watch streams surface a raw DomainError or SqliteException, not a DataError — This matches the existing CategoryRepository and TransactionRepository streams. A bad row can't be written through the repository, and the fix would add a `handleError` layer.
  - `[low]` `[patch]` blind: the same-ms duplicate test only asserts `isA<DataError>` — Patched: the test now also asserts the cause is a `SqliteException`.
  - `[false]` `[reject]` blind: the index or FK backstop gives an untyped cause — The pre-checks run in the same write transaction as the insert, so the constraint can't fire first.
  - `[low]` `[reject]` blind: fault injection only covers `create` — The other mutators are single statements through the same `_guard`, and the extra tests would add bulk with little to gain.
  - `[false]` `[reject]` blind: mutators don't re-check an archived category — The epic only asks `create` to refuse archived categories. The archive guard belongs to Story 2.9.
  - `[maybe-false]` `[defer]` blind: Budget doesn't enforce `endedAt >= startedAt` — Grouped with the clock-set-back entry. To settle it, Story 2.2's period rules need to define how a timestamp going backwards is handled.
  - `[low]` `[reject]` blind: `end` and `setCarryPenalty` rebuild Budget by hand — No named breakage, and a `copyWith` adds public surface.
  - `[low]` `[patch]` blind: the variable `archivedAt` holds the whole QueryRow — Patched: renamed it to `categoryRow`.
  - `[low]` `[patch]` blind: the ordering tests don't exercise the id or rowid tiebreaks — Patched together with the two verification-gap findings below.
  - `[low]` `[reject]` blind: no test that the streams re-emit after writes — That is drift's built-in behaviour, and Story 2.5's snapshot tests cover re-emission.
  - `[low]` `[reject]` blind: CategoryArchived sits in budget_errors.dart, and the `[DataError]` doc references don't resolve — The existing category_errors.dart uses the same pattern, and no caller is harmed.
  - `[maybe-false]` `[defer]` edge: with the clock set back, `updateLimit` sorts before older versions — Deferred as medium (unverified). It depends on Story 2.2's choice of "latest version".
  - `[maybe-false]` `[defer]` edge: `reset` or `end` before `startedAt` — Same deferred entry.
  - `[low]` `[patch]` edge: a second reset in the same ms gives an undocumented DataError — Patched: `reset`'s doc comment now says it.
  - `[false]` `[reject]` edge: `updateLimit` in the same ms as `create` collides opaquely — `updateLimit`'s doc already says a second version in the same ms fails, the first limit is a version, and the spec intends this.
  - `[low]` `[reject]` edge: watch-stream errors are not wrapped — Duplicate of the blind finding above, rejected for the same reason.
  - `[low]` `[reject]` edge: `_toLimit` self-check — Duplicate of the blind finding above.
  - `[false]` `[reject]` edge: VACUUM or restore can renumber rowids — The primary keys stop limits or resets from tying inside one budget, and rules are computed per budget, so renumbering can't change any result.
  - `[false]` `[reject]` edge: mutators skip the archived-category check — Same refutation as the blind finding: Story 2.9 owns the guard.
  - `[low]` `[patch]` verification-gap: the rowid tiebreak in `watchLimits` isn't pinned by any test — Patched: tied rows now get ids that sort differently from insertion order, and test-only indexes make the test fail when the rowid term is removed (the fixer confirmed this for `watchLimits`).
  - `[low]` `[patch]` verification-gap: the id tiebreak in `watchBudgets` isn't tested — Patched: added two budgets at the same `startedAt`, inserted in reverse id order.
  - `[low]` `[patch]` verification-gap (other): the reset same-ms duplicate is undocumented — Patched together with the edge finding (doc comment).
  - `[false]` `[reject]` intent: two limit versions in the same ms are refused instead of stored — The v1 primary key makes that state impossible, and reads stay deterministic, which is the purpose of the AC. The Design Notes record this.
  - `[false]` `[reject]` intent: no combined limit-and-reset order — AD-6's period and limit formulas never compare a limit with a reset by rowid, and each stream's order is deterministic.
  - `[false]` `[reject]` intent: the partial unique index never fires in these tests — `test/data/db/schema_test.dart` ("allow only one budget with endedAt null per category") already exercises it.
  - `[low]` `[reject]` intent: the API-shape AC isn't covered by a test — The AC is phrased as an inspection, and the inspection was done (no timestamp parameters, no delete, no category or currency change).
  - `[low]` `[reject]` intent: the read path skips the currency check — Duplicate of the blind `_toLimit` finding.
  - `[false]` `[reject]` intent: three independent streams with no combined consistent view — Building that combined view is Story 2.5's `gameSnapshotProvider` job, and each stream is consistent with the database.
  - `[false]` `[reject]` intent: no evidence of verification — `flutter analyze` (no issues) and `flutter test` (583 passed) ran after implementation and again after the patches.

## Design Notes

**Same-millisecond ties.** The epic asks for rowid ordering on ties. The v1 primary keys `(budgetId, effectiveFrom)` and `(budgetId, at)` already make two limit versions (or two resets) for one budget at the same millisecond impossible, so a second same-ms `updateLimit` fails with a `DataError` and writes nothing. That is unreachable from the UI and needs no schema change. The ties that remain are a limit and a reset at the same millisecond, and rows across budgets. The repository's `(timestamp, rowid)` ordering keeps every read deterministic, and Story 2.2's rules consume the lists in that order. The repository doesn't bump timestamps, since that would break `effectiveFrom = now`.

**Explicit checks plus constraints.** The repository checks for an active duplicate or an archived or missing category inside the transaction, to return typed causes. The partial unique index and the foreign key remain the final guarantee.

## Verification

**Commands:**
- `flutter analyze` -- expected: No issues found
- `flutter test` -- expected: all tests pass

## Auto Run Result

Status: done

**Summary:** This adds the `Budget`, `BudgetLimit` and `BudgetReset` domain models and `BudgetRepository`, the only writer of `budgets`, `budget_limits` and `budget_resets`.
- Every timestamp comes from an injected `Clock`. Limits and resets are insert-only, and there is no delete.
- Refusals are typed: `DomainError` for an invalid limit, and `DataError` causes `BudgetNotFound`, `BudgetEnded`, `BudgetAlreadyActive`, `CategoryArchived` and `CategoryNotFound`.
- The read streams are ordered deterministically, by `(timestamp, rowid)` for limits and resets and by `(startedAt, id)` for budgets.
- No schema change.

**Files changed:**
- `lib/domain/budget/model/budget.dart` -- `Budget` model with ISO currency validation and `isActive`.
- `lib/domain/budget/model/budget_limit.dart` -- `BudgetLimit` model. Throws `CurrencyMismatchError` or `InvalidAmountError`.
- `lib/domain/budget/model/budget_reset.dart` -- `BudgetReset` value.
- `lib/data/errors/budget_errors.dart` -- `DataError` causes for budgets.
- `lib/data/repositories/budget_repository.dart` -- the repository: create, updateLimit, reset, end, setCarryPenalty, and the watch streams.
- `test/domain/budget/budget_model_test.dart` -- model tests.
- `test/data/repositories/budget_repository_test.dart` -- repository tests covering every matrix row, atomicity, and the tiebreak orders.

**Review findings:**
- 30 findings in total. 6 were patched; together they cover 7 rows of the triage log above, where each rejected finding also has its reason.
  - Tests: a cause assertion on the same-millisecond duplicate, a pinned rowid tiebreak, and a pinned id tiebreak.
  - Code: the `categoryRow` rename and the documented reset duplicate.
- 1 entry deferred: the clock-set-back ordering (medium, unverified), handed to Story 2.2.
- 10 findings were false and 13 low findings were rejected.

**Follow-up review recommendation:** false. Every patched entry was low: 6 low, 0 medium and 0 high.

**Verification:**
- `flutter analyze`: No issues found.
- `flutter test`: all 583 passed, both after implementation and after the patches.
- PATH caveat: `test/tool/release_tag_test.dart` fails if a separate WinGet Dart SDK comes before Flutter's bundled `dart` on PATH (Invalid SDK hash). This is a machine-setup problem, not caused by this story. With `C:\Users\abhin\flutter\bin` first on PATH, everything passes.

**Residual risks:**
- If the clock goes backwards, timestamps stored after that can sort before older ones (deferred to Story 2.2).
- Watch streams don't wrap errors as `DataError`, which matches the existing repositories.
- No Riverpod provider for `BudgetRepository` yet. Story 2.5 or 2.6 will wire it.
