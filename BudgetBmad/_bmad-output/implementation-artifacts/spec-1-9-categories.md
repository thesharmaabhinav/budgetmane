---
title: 'Story 1.9: Categories'
type: 'feature'
created: '2026-10-18'
status: 'done'
route: 'dispatch'
baseline_commit: 'e0b28f52f335457a1d3576e020fc196b173a9082'
review_loop_iteration: 0
context:
  - '{project-root}/_bmad-output/implementation-artifacts/epic-1-context.md'
  - '{project-root}/_bmad-output/planning-artifacts/ux-designs/ux-BudgetMane-2026-10-15/DESIGN.md'
---

<frozen-after-approval reason="human-owned intent — do not modify unless human renegotiates">

## Intent

**Problem:** The `categories` table exists but is empty, and nothing reads or writes it. Story 1.10's transaction sheet needs categories to pick from, and Epic 3's parser needs the `transfers` fallback.

**Approach:**
- Add a `Category` model, pure rules for slugs, names and removal, and `CategoryRepository` as the only writer of `categories`.
- Seed Kharcha's eight categories once, when the table is empty at startup.
- Add a Categories screen, registered as a You section, to add, rename, archive and (when unreferenced) delete categories. Expose an active-categories provider for later pickers.

**Decisions (human, 2026-10-18):**
1. Archived categories are listed in an "Archived" group on the Categories screen. Tapping one offers Restore, which clears `archivedAt`.
2. Keep the full spec (about 2,300 tokens). It is one goal, and splitting it would leave seeds and a repository with no screen.

## Boundaries & Constraints

**Always:**
- Seeds, in this order: `food` "Food & dining", `groceries` "Groceries", `travel` "Travel", `bills` "Bills", `shopping` "Shopping", `health` "Health", `entertainment` "Entertainment", `transfers` "Transfers". Ids are UUID v4. Names are stored data, not l10n keys.
- `colorToken` is `cat-<name>`: `cat-food` … `cat-transfers` for the seeds and `cat-rose` … `cat-slate` for the extra swatches. `iconKey` is a key into a fixed Phosphor icon set in `ui/theme`. An unknown token or key renders the `transfers` color or icon.
- Slug: the trimmed name lowercased, each run of characters outside `[a-z0-9]` becomes `-`, and leading or trailing `-` is trimmed; an empty result becomes `category`. If the slug is taken by any category (archived ones and seeds included), append `-2`, `-3` and so on.
- Name checks: the trimmed name must be non-empty and must not equal another category's name case-insensitively (archived ones included). A rename keeps the slug.
- Archive and delete are both refused for `transfers` and for the last unarchived category. Delete is also refused when any transaction or budget references the category.
- Every check runs inside the repository's `db.transaction`, and each refusal is a typed error that the UI maps to a localized message.
- UI text uses ARB keys prefixed `categories*`, plus `appYouCategories`. Rows and sheets use Phosphor icons and theme tokens, 48dp targets and `Semantics`. A category color always appears next to its name or icon.

**Never:**
- A schema change, or a seed that runs again after the table has rows.
- Editing the shell files beyond one `registerCategories(r)` line in `registrations.dart`.
- A category picker in a transaction sheet (Story 1.10), or sort-order columns.

## I/O & Edge-Case Matrix

| Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----------|--------------|---------------------------|----------------|
| First launch | empty table | `seedIfEmpty` inserts the eight seeds | N/A |
| Relaunch | eight rows, or any rows | `seedIfEmpty` inserts nothing | N/A |
| Slug clash | add "Food" | slug `food-2` (the seed holds `food`); adding "Food!" next gives `food-3` | N/A |
| Non-ASCII name | add "खाना" | slug `category` (then `category-2`) | N/A |
| Empty name | "   " | nothing saved | `EmptyCategoryNameError` |
| Duplicate name | rename Travel to "groceries" | nothing saved | `DuplicateCategoryNameError` |
| Archive transfers | `transfers` | nothing saved | `CategoryRemovalRefusedError(transfers)` |
| Archive last | one unarchived left | nothing saved | `CategoryRemovalRefusedError(lastActive)` |
| Delete referenced | a transaction or budget uses it | row kept | `DataError` |
| Drift failure | the write throws | the state is unchanged; the screen shows `categoriesSaveFailed` | snackbar |

</frozen-after-approval>

## Code Map

- `lib/data/db/tables/categories.dart` -- `id, name, iconKey, colorToken, slug (UNIQUE), archivedAt?`. No change. `transactions.categoryId` and `budgets.categoryId` reference it, and `PRAGMA foreign_keys = ON` (`app_database.dart`) also blocks deleting a referenced row.
- `lib/data/repositories/settings_repository.dart` -- Pattern to copy: `_guard` (domain and data errors pass through, other `Exception`s become `DataError`) and `db.transaction`.
- `lib/state/settings/settings_provider.dart` -- Notifier pattern: validate, save, then update the state.
- `lib/main.dart` `bootstrap(db)` -- Call `CategoryRepository.seedIfEmpty()` before the settings load. Like the settings load, a `DataError` is logged in debug builds only.
- `lib/ui/theme/category_palette.dart` -- `CategoryPalette.seed` (keyed by slug) and `extraSwatches` (rose, amber, olive, emerald, cyan, indigo, plum, slate). Add `resolve(String colorToken)` and an ordered `tokens` list of all sixteen.
- `lib/ui/screens/settings/settings_screen.dart` -- Its private `_BackHeader` moves to `lib/ui/widgets/headers/back_header.dart` so both screens share it. The `commit` snackbar pattern is reused.
- `lib/ui/screens/settings/register_settings.dart`, `settings_sheet_parts.dart`, `lib/ui/widgets/sheets/app_sheet.dart`, `lib/ui/widgets/rows/pref_row.dart` -- Reuse the You-link pattern, `showAppSheet`, `SettingsSheetTitle`, `settingsSheetPadding`, `PrefGroup` and `PrefRow`.
- `lib/ui/shell/registrations.dart` -- `YouOrder.categories = 20` already exists.
- `test/support/test_database.dart`, `test/support/fixed_clock.dart` -- In-memory DB and `FixedClock`. The test DB is not seeded, so `test/data/db/schema_test.dart` (which inserts slug `food`) keeps passing.
- Phosphor 1.1.1 has every glyph named below (checked).

## Tasks & Acceptance

**Execution:**
- [x] `lib/domain/ledger/model/category.dart`, `category_seed.dart` -- `Category{id, name, iconKey, colorToken, slug, archivedAt?}` with `isArchived`, `copyWith`, `==`/`hashCode`, and a constructor that rejects a blank name. `kCategorySeeds`: the eight seeds (slug, name, iconKey, colorToken) and `kTransfersSlug`.
- [x] `lib/domain/errors/model/` -- `EmptyCategoryNameError`, `DuplicateCategoryNameError`, `CategoryRemovalRefusedError(reason)` with `enum CategoryRemovalReason {transfers, lastActive}`.
- [x] `lib/domain/ledger/rules/category_rules.dart` -- `slugFor(name, takenSlugs)`, `checkCategoryName(name, others)`, `checkCanRemove(target, all)`.
- [x] `lib/data/repositories/category_repository.dart` -- `CategoryRepository(db, uuid)`: `watchAll()` (sorted by name, case-insensitive), `seedIfEmpty()`, `add(name, iconKey, colorToken)`, `update(id, name, iconKey, colorToken)`, `archive(id, atUtcMs)`, `restore(id)` (Decision 1), `deletableIds()` (unreferenced ids), `delete(id)`. A referenced delete throws `DataError(CategoryInUse(id))`, with `CategoryInUse` in `lib/data/errors/`.
- [x] `lib/state/clock_provider.dart`, `lib/state/categories/categories_provider.dart` -- `SystemClock` and `clockProvider`. `categoryRepositoryProvider`, `categoriesProvider` (stream of all), `activeCategoriesProvider` (unarchived, for pickers), `deletableCategoryIdsProvider`, and `CategoriesNotifier` with `add`, `rename` (name, icon, color), `archive`, `restore`, `delete`.
- [x] `lib/ui/theme/category_icons.dart`, `category_palette.dart` -- `CategoryIcons`: an ordered map from key to Phosphor Regular/Fill pairs. Seeds use `forkKnife`, `shoppingCart`, `airplaneTilt`, `receipt`, `shoppingBag`, `heartbeat`, `filmSlate`, `arrowsLeftRight`, and the picker adds `house`, `car`, `gasPump`, `coffee`, `gift`, `graduationCap`, `pawPrint`, `barbell`, `wrench`, `lightning`, `phone`, `tShirt`, `bus`, `book`, `gameController`, `piggyBank`. Add `resolve` with the fallback.
- [x] `lib/ui/screens/categories/categories_screen.dart`, `category_sheet.dart`, `register_categories.dart`, and `lib/ui/widgets/headers/back_header.dart`:
  - The screen has a back header, an "Add category" row and the active list (icon in its color, then the name). An "Archived" group follows (Decision 1); tapping an archived row offers Restore.
  - The sheet adds or edits a category: a name field with an inline error, a 16-icon grid, a 16-swatch grid and Save. When editing, it also offers Archive, and Delete (with a confirm dialog) only for deletable ids. A refusal shows inline and keeps the sheet open.
  - `registerCategories` adds the "Categories" (`tag`) You section.
- [x] `lib/l10n/app_en.arb` -- Add `appYouCategories`, `categoriesTitle`, `categoriesAdd`, `categoriesArchivedGroup`, `categoriesName`, `categoriesIcon`, `categoriesColor`, `categoriesSave`, `categoriesArchive`, `categoriesRestore`, `categoriesDelete`, `categoriesDeleteConfirm`, `categoriesNameEmpty`, `categoriesNameDuplicate`, `categoriesRefusedTransfers`, `categoriesRefusedLast`, `categoriesSaveFailed`, and a `categoriesIconName` select for the TalkBack labels. Then run `flutter gen-l10n`.
- [x] `lib/main.dart`, `lib/ui/shell/registrations.dart` -- As in the Code Map.
- [x] Tests: `test/domain/ledger/category_rules_test.dart`, `test/data/repositories/category_repository_test.dart` and `test/state/categories/categories_provider_test.dart` cover every matrix row. `test/ui/screens/categories_screen_test.dart` covers the ACs. `test/main_test.dart` checks that `bootstrap` seeds once.

**Acceptance Criteria:**
- Given a fresh DB, when `bootstrap` runs twice, then exactly the eight seeds exist, each with a resolvable color and icon.
- Given the You tab, when the user taps Categories, adds "Coffee" with the cup icon and the rose swatch, then it is listed and in `activeCategoriesProvider` with slug `coffee`.
- Given Travel, when it is renamed "Trips", then the list shows "Trips" and the slug is still `travel`.
- Given Shopping, when it is archived, then it leaves `activeCategoriesProvider`, keeps its row and gets `archivedAt` from the clock. Restoring it from the "Archived" group returns it to `activeCategoriesProvider`.
- Given a category used by a transaction, when its sheet opens, then no Delete is shown. An unused added category shows Delete, and confirming removes it.
- Given the new screen and sheet, when checked against `androidTapTargetGuideline` and `labeledTapTargetGuideline` and pumped at a text scale of 2.0, then both pass with no overflow.
- Given `flutter analyze` and `flutter test`, when they run, then they report zero issues and all tests pass.

## Implementation Notes

- **Implemented by a subagent** and verified here against the diff:
  - `flutter analyze` reports no issues.
  - `flutter test` passes 316 tests (317 after the review patches).
  - `flutter gen-l10n` leaves the committed output unchanged.
- **Choices the spec left open:**
  - The icon grid shows all 24 glyphs (the 8 seed icons plus the 16 extras), so a seeded category can keep its own icon.
  - An extra ARB key, `categoriesColorName`, is a select of TalkBack names for the 16 swatches. `labeledTapTargetGuideline` needs those labels.
  - `deletableCategoryIdsProvider` also leaves out `transfers` and the last active category, so Delete is never offered for a category that would be refused. `deletableIds()` in the repository stays "unreferenced ids".
  - Archive is still shown for Transfers. Tapping it shows `categoriesRefusedTransfers` inline.
  - A storage failure closes the sheet with `CategorySheetOutcome.failed`, and the screen then shows `categoriesSaveFailed`, so the snackbar isn't hidden behind the modal. Name and removal refusals stay inline with the sheet open.
  - Other small choices:
    - Archiving an already archived category keeps its first `archivedAt`.
    - A new category starts with `house` and `cat-rose`.
    - A row with an unknown icon or color is saved with the fallback value when edited.
  - The row widget is named `CategoryListRow`, because drift already generates `CategoryRow`.
  - Errors: `lib/domain/errors/model/category_errors.dart` holds the three domain errors, and `lib/data/errors/category_errors.dart` holds `CategoryInUse` and `CategoryNotFound`.
- **Review patches (triage #1–2):**
  - `watchDeletableIds` now has subscribe-once tests for a transaction insert and a budget insert, so a table missing from `readsFrom` fails a test.
  - `CREDITS.md` lists `back_header.dart`.
  - After the patches, `flutter analyze` is clean and `flutter test` passes 317 tests.
- **Test quirk:** in widget tests, writes made before the first pump go through `categoryRepositoryProvider`, not the notifier, because the notifier's stream stays loading if it is first opened inside `tester.runAsync`.

## Spec Change Log

## Review Triage Log

| # | Layer | Finding | Verdict | Route | Evidence |
|---|---|---|---|---|---|
| 1 | verification-gap | No test checks that an already-open `watchDeletableIds` stream re-emits after a transaction or budget insert | medium | patch | Filed evidence: each test opens a new stream after the insert, so removing a table from `readsFrom` fails nothing. A stale stream would offer Delete on a used category. |
| 2 | blind | `CREDITS.md` doesn't list `back_header.dart`, which carries a GymMane GPLv3 header | low | patch | Direct correction. AGENTS.md requires reused work to be credited. |
| 3 | verification-gap, blind | No sheet test saves a row with an unknown icon or color | low | reject | Nothing in this story writes unknown keys, `effectiveKey`/`effectiveToken` are unit-tested, and the fix adds a widget test for a path no user can reach today. |
| 4 | blind | The spec status and `sprint-status.yaml` disagree | false | reject | The workflow's sprint sync moves the story to `review` at presentation. |
| 5 | blind, edge | The screen shows an empty list when the categories stream is loading or fails | low | reject | Local drift stream errors are unlikely, and the fix adds a branch and an ARB key. |
| 6 | blind, edge | A delete refused for "in use" because the ids are stale shows the generic save-failed message | low | reject | With patch #1 checking `readsFrom`, ids go stale only in a race with a concurrent write. The fix adds a branch and an ARB key. |
| 7 | blind | A storage failure closes the sheet and loses the input | low | reject | A documented choice (Implementation Notes): storage failures are rare, and an inline failure state adds a branch. |
| 8 | blind | The repository accepts any `iconKey`/`colorToken` | low | reject | The UI offers only valid ones, and rendering falls back. Validating needs the lists in `domain/`, which adds new surface. |
| 9 | blind, edge | No length limit on names | low | reject | Rows use `Expanded` and wrap. A cap adds a constant and a rule. |
| 10 | blind, edge | Duplicate folding doesn't collapse inner whitespace or normalize Unicode | low | reject | Rarely met. NFC normalization needs a new dependency or a helper. |
| 11 | blind | `_unreferenced()` is raw SQL | low | reject | Every repository test runs the query, so a column rename fails the tests, not only at runtime. |
| 12 | blind | `CategoryRepository` reads `transactions` and `budgets` | false | reject | AD-3 limits writes to one owning repository. Reads for a reference check are allowed, and the FK constraint enforces the same rule. |
| 13 | blind | Test helpers are imported from another test file | low | reject | Dart allows it and nothing breaks; Story 1.8 rejected the same finding. |
| 14 | blind | The seeding-failure test uses `DROP TABLE` | low | reject | It mirrors the existing settings test in `main_test.dart` on an in-memory test DB. The AGENTS.md rule covers migrations. |
| 15 | blind | Missing tests for `restore` on an unknown id or under a drift failure, delete of an archived category, and the `failed` outcome for Archive, Restore and Delete | low | reject | The same `_guard`/`_find` paths are tested through `update`, `archive` and `delete`, and the sheet's `_run` is shared by every action. |
| 16 | blind | Small sheet UX gaps: Done doesn't save, Delete isn't styled as destructive, Delete pops in after load | low | reject | Cosmetic. Each fix adds code for little gain. |
| 17 | blind | `_delete` doesn't check `_busy` | false | reject | The Delete button's `onPressed` is null while `_busy`, so the dialog can't open then. |
| 18 | blind | The palette and icon lists are hand-synced in parallel | low | reject | Tests check the lengths and that every token resolves, and refactoring into records touches Story 1.5's palette. |
| 19 | blind | TalkBack doesn't say a row is archived | low | reject | The "Archived" group header is announced before its rows. A per-row label adds an ARB key. |
| 20 | edge | If the first seed fails and the user adds a category, the seeds (and `transfers`) are never inserted | low | reject | It needs a failed local insert on first launch. A fix that re-seeds when slugs are missing would clash with user names and slugs. |
| 21 | edge | Stream errors reach the UI as raw drift exceptions, not `DataError` | low | reject | The UI reads only `.value`, and nothing maps stream errors today. |
| 22 | edge | A stored blank name makes the whole stream throw | low | reject | Only a corrupt DB can hold one, since every write path validates names. |
| 23 | edge | Dismissing the sheet during a failing write loses the snackbar | low | reject | It needs a dismiss within a millisecond write that then fails. |
| 24 | edge | A Dart `Error` from the action leaves `_busy` true | false | reject | An `Error` is a bug and should surface. The sheet can still be dismissed. |
| 25 | edge | The icon grid has 24 icons, but the tasks say 16 | low | reject | The spec lists 24 glyphs itself (8 seed plus 16 extras), and fixing it means editing this build's spec. |

## Design Notes

- **Seeding when empty at startup, not in `onCreate`:** the repository stays the only writer, and the unseeded test DB keeps the schema tests valid. The last unarchived category can't be removed, so a real DB is never empty again and seeding never repeats.
- **Delete guards match archive guards:** `transfers` starts out unreferenced, so without the guard Delete would remove Epic 3's import fallback.

## Verification

**Commands:**
- `flutter gen-l10n` -- expected: regenerates without errors.
- `flutter analyze` -- expected: "No issues found!"
- `flutter test` -- expected: all pass, including `test/architecture_test.dart`.
