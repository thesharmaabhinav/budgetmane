---
title: 'Investments category and investment-merchant keywords'
type: 'feature'
created: '2026-11-12'
status: 'done'
baseline_commit: '9100e1892ec3e37592ca3ee347914c9bb0ee5516'
route: 'dispatch'
review_loop_iteration: 1
context:
  - '{project-root}/_bmad-output/implementation-artifacts/epic-3-context.md'
---

<frozen-after-approval reason="human-owned intent — do not modify unless human renegotiates">

## Intent

**Problem:** SMS from investment platforms (Groww, Zerodha, Angel One, INDmoney and others) and SIP or mutual-fund debits match no parser keyword. They fall back to Transfers, and no built-in Investments category exists. A user's Investments budget never sees these debits unless every card is fixed by hand.

**Approach:** Seed a built-in Investments category for fresh installs, and add it to existing databases through a drift data migration (v3 → v4) that reuses an existing Investments category instead of duplicating it. Add two parser keyword rules: investment platform names map to the `investments` slug ahead of every other rule, and SIP, mutual-fund, exchange and clearing wording maps to it after every other rule. On upgrade, move the waiting review cards that these rules match.

## Boundaries & Constraints

**Always:**
- **Seed:** append `CategorySeed('investments', 'Investments', 'piggyBank', 'cat-emerald')` to `kCategorySeeds`, after Transfers. It reuses an existing icon and the existing emerald extra swatch (`cat-emerald`, the form `CategoryPalette` resolves), so no new design token or icon is added. A fresh install's `seedIfEmpty` inserts nine categories.
- **Migration (AD-12):** bump `schemaVersion` 3 → 4 through `dart run drift_dev make-migrations` (the v4 snapshot equals v3), and commit the snapshot, the steps and the generated test files. `from3To4` runs in this order:
  0. **Decision (2026-11-12):** if the `categories` table is empty, do nothing. `seedIfEmpty` then seeds all nine.
  1. If any category has slug `investments` (archived or not), use it.
  2. Otherwise, if a category's trimmed name equals the seed name `Investments` ignoring case:
     - **Decision (2026-11-12):** if that row's slug is `transfers`, do nothing more. There is no slug change, no insert and no backfill: investment SMS already reach it through the Transfers fallback, and Transfers must keep its slug.
     - Otherwise set its slug to `investments` and use it.
  3. Otherwise, insert the seed with a new UUID v4.
- **Decision (2026-11-12): move waiting reviews.** In the same `from3To4`, after the category step, and only when the Investments category is unarchived, move every row where all of these hold to Investments:
  - `status = 'review'` and `sourceHash` is not null;
  - its category is `transfers`;
  - `categorySlugFor(merchant, rawBody ?? '')` is `investments`;
  - no `merchant_rules` row has `merchantKey(merchant)`.

  `auto`, `manual` and `ignored` rows are never touched, so past totals and HP do not change.
- **Decision (2026-11-12): brands first, words last.** There are two rules in `_categoryRules` in `parse_sms.dart`. Both match case-insensitively on `merchant + body`, with word boundaries.
  - **Platforms rule (first entry),** so a broker name wins over a generic word later in the body: groww, nextbillion, zerodha, angel one or angel broking (with or without a space), indmoney or ind money, upstox, rksv, kuvera, paytm money, et money, smallcase. Dhan is not matched; merchant memory learns it after one pick.
  - **Wording rule (last entry, after entertainment),** so a café, store or other merchant keyword wins: mutual fund(s), sip, bse star, nse, bse, iccl, indian clearing, nse clearing.
- A merchant rule still beats the slug (`resolveImportCategoryId`, unchanged).

**Never:**
- Change the other keyword rules or `resolveImportCategoryId`.
- Recategorize non-review rows, touch merchant rules, or unarchive a category.
- Add `cat-investments` to the palette or theme.
- Edit `ARCHITECTURE-SPINE.md`, or hand-edit generated files.

## I/O & Edge-Case Matrix

| Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----------|--------------|---------------------------|----------------|
| Broker debit | merchant `GROWW`, or body "...to Zerodha Broking..." | slug `investments` | N/A |
| SIP wording | merchant `BSE`, or body "SIP of ICICI Prudential Mutual Fund" | `investments` | N/A |
| Look-alike | merchant `Dhanlaxmi Store` / `Swiggy` / `Sip N Bite Cafe` / `DHAN SINGH` | `shopping` / `food` / `food` / `transfers` | N/A |
| Word after merchant | merchant `Swiggy`, body "...invest in mutual funds..." | `food` | N/A |
| Broker before word | merchant `Swiggy`, body "paid via Zerodha" | `investments` | N/A |
| Upgrade, none present | v3 db with eight seeds | `investments` row inserted, nine categories | N/A |
| Upgrade, empty table | v3 db with no categories | still no categories; next launch's `seedIfEmpty` adds nine | N/A |
| Upgrade, Transfers renamed | slug `transfers` named "Investments" | no slug change, no insert, no rows moved | N/A |
| Upgrade, user's own | v3 db with user "Investments" (slug `investments`) | no insert; the user row is kept as is | N/A |
| Upgrade, renamed | name "investments ", slug `invest` | that row's slug becomes `investments`; no insert | N/A |
| Upgrade, archived | slug `investments` archived | no insert, no unarchive, no rows moved | N/A |
| Backfill | review/Transfers Groww row; auto Groww row; review Groww row with a merchant rule; review Swiggy row | only the first moves | N/A |

</frozen-after-approval>

## Code Map

- `lib/domain/ledger/model/category_seed.dart` -- `kCategorySeeds` (eight Kharcha seeds); append Investments and update the doc comment.
- `lib/domain/parsing/rules/parse_sms.dart:150-187` -- `_categoryRules` and `categorySlugFor`; add the platforms rule first and the wording rule last. The doc comment says "Kharcha's keyword table"; mention the BudgetMane additions.
- `lib/ui/theme/category_palette.dart` -- `_lookup` resolves only `cat-` tokens, hence `cat-emerald`.
- `lib/domain/ledger/rules/category_rules.dart:49` -- only archiving Transfers is refused; renaming it is allowed, hence the Transfers-renamed guard.
- `lib/data/db/app_database.dart` -- `schemaVersion`, `stepByStep` (`from2To3` creates `merchant_rules`); add `from3To4`. Use `customSelect` and `customStatement`, or the `schema` versioned tables. Import `merchantKey` (`lib/domain/ledger/rules/merchant_key.dart`), `categorySlugFor`, and `Uuid` (`package:uuid`, already a dependency).
- `lib/data/repositories/category_repository.dart:31` -- `seedIfEmpty` iterates `kCategorySeeds`; no change.
- `lib/data/backup/backup_service.dart` -- restore accepts an older `schemaVersion` and migrates on open, so a v3 backup gets Investments too; no change.
- `test/domain/parsing/parse_sms_test.dart:609` -- "returns only seeded slugs"; add investment cases.
- `test/domain/ledger/category_rules_test.dart:46-76` -- pins the eight seeds and `cat-<slug>` tokens; extend to nine and keep the token check for the first eight.
- `test/ui/theme/category_icons_test.dart:9-12` -- `keys.take(8)` against all seeds; compare to the first eight seeds.
- `test/drift/default/migration_test.dart` -- v2→v3 test as the pattern; add v3→v4.
- Tests that pin `schemaVersion` 3 or eight categories (`grep -rn "schemaVersion\|kCategorySeeds.length\|hasLength(8)" test`) -- update to the new truth.

## Tasks & Acceptance

**Execution:**
- [x] `lib/domain/ledger/model/category_seed.dart` -- append the Investments seed -- fresh installs get it.
- [x] `lib/domain/parsing/rules/parse_sms.dart` -- add the platforms rule first and the wording rule last -- broker and SIP SMS map to Investments without catching cafés and names.
- [x] `lib/data/db/app_database.dart` + generated files -- `schemaVersion` 4, `from3To4` category step (with the empty-table and Transfers-renamed guards) and backfill; run `make-migrations` -- existing users get it.
- [x] `test/domain/parsing/parse_sms_test.dart` -- the parser matrix rows, each listed platform and wording, and a full `parseSms` of a Groww UPI debit giving `investments`.
- [x] `test/drift/default/migration_test.dart` -- the upgrade and backfill matrix rows, and every other table's rows kept.
- [x] `test/domain/ledger/category_rules_test.dart`, `test/ui/theme/category_icons_test.dart`, `test/ui/theme/category_palette_test.dart`, backup restore tests, others found by grep -- update.

**Acceptance Criteria:**
- Given a v3 database, when the app opens, then it migrates to v4 with exactly one category whose slug is `investments`, and no other table's rows change except the moved review rows' `categoryId`.
- Given an Investments budget, when a Groww debit SMS imports with no merchant rule, then the row lands in Investments (as auto or review per AD-9), and once counted it reduces that budget.

## Spec Change Log

- **Review loop 1 (2026-11-12), intent_gap.**
  - **Findings:**
    - One investments rule placed first, with whole-word `sip`, `nse`, `bse` and `dhan`, misfiled "Sip N Bite Cafe", "Dhan Laxmi", payee "DHAN SINGH", "Jan Dhan" wording, and promo tails.
    - The name step could take the `transfers` slug from a Transfers category renamed "Investments", so imports would throw `No transfers category`.
    - An empty v3 `categories` table got only Investments, so `seedIfEmpty` never seeded Transfers.
  - **Amended (human decisions):**
    - Split the rule into platforms first and wording last, and drop Dhan.
    - Step 0: an empty table means no-op.
    - Step 2: a Transfers row named "Investments" means no-op.
    - The seed token is written as `cat-emerald`.
  - **Known-bad state avoided:** ordinary spending filed as Investments, and a v4 database with no `transfers` slug.
  - **KEEP from the first pass:**
    - Raw-SQL `_ensureInvestmentsCategory` and `_moveInvestmentReviews` in `app_database.dart`.
    - `kInvestmentsSlug`.
    - A palette test that every seed token resolves to itself.
    - Migration tests that compare every table row by row.
    - The backup restore tests: v4, a v3 backup gets Investments, and a v5 "newer" backup.
    - Tests that added a user category named "Investments" now use the seeded one (`recategorize_command_test`, `inbox_screen_test`) or "Brokers" (`merchant_rule_repository_test`).
    - A taller surface in the `budgets_screen_test` "every category budgeted" test.
    - Restore the CRLF-only rewrites of `schema_v1.dart` and `schema_v2.dart` after `make-migrations`.

## Design Notes

```dart
// first entry of _categoryRules
(
  RegExp(r'\b(?:groww|nextbillion|zerodha|angel\s*(?:one|broking)|ind\s*money|'
      r'upstox|rksv|kuvera|paytm\s*money|et\s*money|smallcase)'),
  kInvestmentsSlug,
),
// ...Kharcha's rules unchanged...
// last entry
(
  RegExp(r'\b(?:mutual\s*funds?|sip\b|bse\s*star|nse\b|bse\b|iccl\b|'
      r'indian\s*clearing|nse\s*clearing)'),
  kInvestmentsSlug,
),
```

Credits from these platforms (redemptions) also land in Investments and net against it (AD-5), as merchant rules already do.

## Verification

**Commands:**
- `dart run drift_dev make-migrations` -- expected: v4 snapshot, steps and `schema_v4.dart` generated.
- `flutter analyze` -- expected: 0 issues.
- `flutter test` (Flutter's dart first on PATH) -- expected: all pass.

## Implementation Notes

- **Colour token deviation:** the seed uses `cat-emerald`, not `emerald`. `CategoryPalette` resolves only `cat-` tokens, so a bare `emerald` would draw the Transfers grey. It is still the existing emerald extra swatch; no token was added. A palette test checks that every seed token resolves to itself.
- **Seed and rule:** added `kInvestmentsSlug` in `category_seed.dart`; the parser rule uses it.
- **Migration:** `from3To4` uses raw SQL: `_ensureInvestmentsCategory` (slug, then name, then insert) and `_moveInvestmentReviews`, which run `categorySlugFor` and `merchantKey` from the domain. `make-migrations` produced a v4 snapshot that equals v3. The CRLF-only rewrites of `schema_v1.dart` and `schema_v2.dart` were restored.
- **Tests:** three tests used to add a user category named "Investments", which now clashes with the seed. `recategorize_command_test` and `inbox_screen_test` now use the seeded category; `merchant_rule_repository_test` uses "Brokers". `budgets_screen_test` "every category budgeted" needs a taller surface for nine cards. The backup restore tests expect v4, a v3 backup restore gets Investments, and the newer-backup test uses v5.
- **Verification:** `flutter analyze` reports 0 issues and `flutter test` passes 2092 tests. The first full run hit one `release_tag_test` CLI failure; it passed alone and on the full re-run, so it is timing under load.
- Pass 1 code was reverted for review loop 1 (see Spec Change Log); the notes above describe pass 1.
- **Pass 2 (loop 1):**
  - **`_ensureInvestmentsCategory`:** returns the id only when the category is unarchived, and null for an empty table, an archived category, or Transfers renamed "Investments". The name match compares against the seed's name.
  - **`_moveInvestmentReviews`:** finds Transfers by slug and returns when there is none.
  - **Platforms and wording:** the platforms rule is first and the wording rule last; Dhan is not matched.
  - **New tests:**
    - Migration: empty table, Transfers renamed, null raw body.
    - Parser: "Sip N Bite Cafe", "DHAN SINGH", a mutual-fund promo tail.
    - `paste_sms_command_test`: a Groww paste lands in Investments.
  - **Kept from pass 1:** the other pass-1 test changes.
  - **Verification:** `flutter analyze` reports 0 issues and `flutter test` passes 2094 tests.
- **Review pass 2 patches:**
  - Migration tests: a body-only `Unknown` + SIP row moves, and a table with no Transfers slug migrates and moves nothing.
  - `CategoryPalette.seed` doc and the `category_icons_test` title corrected.
  - Final: `flutter analyze` reports 0 issues and `flutter test` passes 2095 tests.

## Review Triage Log

Pass 1 (blind, edge-case, verification-gap):

| # | Finding | Verdict | Evidence / route |
|---|---------|---------|------------------|
| 1 | Short whole-word `sip`/`nse`/`bse`/`dhan` first in the rules misfile cafés, "Dhan Laxmi", "DHAN SINGH", "Jan Dhan" (blind 7, edge 4, edge 5, gap other 2) | medium | Real: `categorySlugFor` checks the first rule on `merchant + body`. Routed to intent_gap; human chose brands first, words last, no Dhan. |
| 2 | Name step can take the `transfers` slug from a renamed Transfers (edge 1) | high | Real: `category_rules.dart:49` refuses only archiving Transfers, so renaming it is allowed; `resolveImportCategoryId` then throws. intent_gap; human chose a no-op. |
| 3 | Empty v3 `categories` table gets only Investments, so no Transfers (edge 2, gap other 1) | medium | Real but rare (first-run seeding failed): `seedIfEmpty` skips a non-empty table. intent_gap; human chose a no-op. |
| 4 | Migration calls live `categorySlugFor`, not a frozen copy (blind 1) | low | Later keyword changes only widen which review rows move, still only from Transfers; the migration test flags a change. Rejected: low, and the fix adds a duplicate table. |
| 5 | Backfill can move a review card the user picked as Transfers when the merchant isn't learnable (blind 2) | low | Needs an Unknown or bank-named review card set to Transfers by hand and still unapproved during the v3 window. Rejected: unlikely, and the fix needs new state. |
| 6 | An archived `investments` slug wins over an active "Investments" with another slug (blind 3) | low | Needs the archived row renamed and a new "Investments" created (names are unique, archived included). Rejected: unlikely. |
| 7 | "Investment"/"Stocks"/"SIP" user categories get a second, seeded Investments (blind 4) | false | The intent reuses only an Investments category; similar names are out of scope by design. |
| 8 | Name check compares against the slug, not the seed name (blind 5) | low | Same spelling today. Folded into the re-derivation: step 2 now names the seed name. |
| 9 | Migration classifies the display merchant, while import classifies the raw merchant (blind 6) | low | The body is passed too, and the display merchant differs only when the SMS names no merchant. Rejected: low. |
| 10 | Credits land in Investments (blind 8) | false | Intended; the Design Notes and AD-5 net credits within a category, as merchant rules already do. |
| 11 | Redundant `nse\s*clearing` and `bse\s*star`; `iccl` lacks `\b` (blind 9) | low | Cosmetic; the re-derived wording rule writes `iccl\b`. |
| 12 | Patch omits `schema_v4.dart`, `schema.dart` and the v4 JSON (blind 10) | false | Generated files were left out of the review diff on purpose; they exist and came from `make-migrations`. |
| 13 | No chained v1/v2→v4 migration test or null-`raw_body` test (blind 11) | low | The simple migration loop covers every version to v4, and the restore tests run v1/v2→v4. Rejected: low. |
| 14 | Brittle test updates: `take(8)`, a taller surface, hard-coded 9 (blind 12) | low | Developer-only friction when the next seed comes. Rejected: low. |
| 15 | A merchant rule whose category is archived still blocks the backfill (edge 3) | low | Needs a rule to an archived category made within the v3 window; the spec says any rule. Rejected: unlikely. |
| 16 | Review cards in non-Transfers categories are not re-evaluated (edge 6) | false | The human decision limits the backfill to Transfers. |
| 17 | Verification-gap layer: no gaps | — | Each branch had a test that ran. |

Pass 2 (loop 1; blind, edge-case, verification-gap):

| # | Finding | Verdict | Evidence / route |
|---|---------|---------|------------------|
| 1 | No backfill test moves a row on its raw body alone (gap 1) | medium | Pre-verified: every moved row matches on its merchant. Patch: add an `Unknown` + SIP-body row. |
| 2 | `_moveInvestmentReviews`' no-Transfers early return is untested (blind 5) | low | Real branch with no test. Patch: add one test. |
| 3 | `CategoryPalette.seed` doc and the `category_icons_test` title are stale (blind 11) | low | Direct corrections. Patch. |
| 4 | A merchant rule to an archived category still blocks the backfill (gap other, edge 3) | low | carried: pass 1 #15, rejected. |
| 5 | Backfill overrides a Transfers chip pick on a non-learnable merchant (edge 2) | low | carried: pass 1 #5, rejected. |
| 6 | A user category "Investment"/"Stocks" with a budget gets a second, seeded category (edge 5) | false | carried: pass 1 #7. |
| 7 | Renaming another seed (e.g. Shopping) to "Investments" takes its slug (edge 1) | low | The user repurposed it, and before v4 shopping SMS already landed in that "Investments" category. Rejected. |
| 8 | AC 1 says exactly one `investments` slug; the empty-table and Transfers-renamed decisions leave none (edge 4) | false | The frozen decisions (loop 1) override the older AC wording; fixing it means editing the spec. Rejected. |
| 9 | Person-to-person payee plus a bank promo tail ("Invest in Mutual Funds") goes to Investments (blind 1) | maybe-false | Depends on whether transactional bank SMS carry MF promo tails; the TRAI transactional route mostly forbids it. Deferred as medium (unverified). "Chai Sip" names: low, rejected. |
| 10 | Emerald is close to Health's teal (blind 2) | low | Cosmetic; the user can recolour, and the swatch is a frozen human decision. Rejected. |
| 11 | The migration writes `categories`/`transactions` outside their repositories; AD-3 lists one exception (blind 3) | medium | Real documentation drift for the spine. Deferred (spine edit). |
| 12 | `from3To4` runs without an explicit transaction (blind 4) | low | Each statement is idempotent on a rerun (the slug step finds the slug, and moved rows leave Transfers), so a crash mid-step recovers. Rejected. |
| 13 | Category row order differs between fresh and upgraded installs (blind 6) | false | `CategoryRepository` sorts by name; tests compare rows they inserted. |
| 14 | Missing BSEMF/NSEMFSS, MF, CAMS, KFintech and other brokers (blind 7) | medium | Real recall gap, outside the frozen list. Deferred. |
| 15 | The platforms rule has no closing `\b` ("Smallcases", "Angel Onestop") (blind 8) | low | Prefix matching keeps run-together payees like "ZERODHABROKINGLTD"; the false matches are rare. Rejected. |
| 16 | AC 2's budget reduction is not tested end to end (blind 9) | low | Net spend by category is unchanged and already tested; the paste test pins the category. Rejected. |
| 17 | v3 restore test checks no review move (blind 10) | low | Same `from3To4` as the migration tests. Rejected. |
| 18 | Duplicated setup in `migration_test.dart` (blind 12) | low | Developer-only. Rejected. |
