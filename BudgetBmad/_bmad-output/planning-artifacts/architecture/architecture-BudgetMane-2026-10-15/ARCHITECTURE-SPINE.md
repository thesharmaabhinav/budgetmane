---
name: 'BudgetMane'
type: architecture-spine
purpose: build-substrate
altitude: initiative
paradigm: 'functional core / imperative shell (pure-Dart domain; data + state + ui + platform shells)'
scope: 'BudgetMane: an offline Android Flutter app with Kharcha''s ledger, SMS import, budgets and insights, rendered with GymMane''s gamified UX (budgets as health bars, XP, levels, streaks, awards)'
status: final
created: '2026-10-15'
updated: '2026-10-15'
binds: [all]
sources:
  - 'kharcha (MIT): mobile/src/lib/{model,parser,sms,database}.ts, mobile/modules/kharcha-sms'
  - 'GymMane (GPLv3 code, CC BY-SA 4.0 art): lib/{screens,catalog,state/awards_state.dart,services/backup_zip.dart}, .github/workflows/build-apk.yml'
companions:
  - '../../../specs/spec-budgetmane/game-catalog.md'
---

# Architecture Spine: BudgetMane

## Design Paradigm

**Functional core, imperative shell.** Every rule that decides money or game state is a pure Dart function. The shells only do I/O.

| Layer | Directory | Holds | May import |
| --- | --- | --- | --- |
| Core types | `lib/domain/**/model/` | `Money`, entities, value objects, `AppSettings` | Dart SDK, `meta`, `collection` |
| Core rules | `lib/domain/**/rules/` | period math, HP / carry / `hpRatio`, ledger aggregates, game terms and rules, SMS parser, sender normalisation | `domain/**/model/`, Dart SDK, `collection`, `crypto` |
| Data shell | `lib/data/` | drift database, repositories, SMS channel client, backup service | `domain/`, drift, `path_provider`, `archive`, `file_picker`, `share_plus` |
| State | `lib/state/` | Riverpod providers / notifiers, `gameSnapshotProvider`, `AwardEvaluator`, commands | `domain/`, `data/`, Riverpod |
| UI shell | `lib/ui/` | GymMane-derived screens, widgets, health-bar art, theme | `domain/**/model/` only, `state/`, Flutter, `l10n/` |
| Platform | `android/app/src/sms/kotlin/` | `SmsChannel` (raw inbox read) | Android SDK |

```mermaid
flowchart TD
  ui[ui/] --> state[state/]
  ui -. model types only .-> model[domain/**/model]
  state --> data[data/]
  state --> rules[domain/**/rules]
  data --> rules
  rules --> model
  data --> sms[[Kotlin SmsChannel]]
  data --> db[(SQLite via drift)]
```

## Invariants & Rules

### AD-1: Layer boundaries [ADOPTED]

- **Binds:** all
- **Prevents:** budget or game maths leaking into widgets or SQL, so two screens compute the same bar differently.
- **Rule:** follow the import table above. Nothing in `domain/` imports Flutter, drift, Riverpod or `dart:io`. `ui/` imports only `domain/**/model/`, and never `domain/**/rules/`, `data/` or drift. Any computation of HP, ratio, totals, XP, level, streak, carry or award eligibility lives only in `domain/**/rules/`. `test/architecture_test.dart` enforces this by scanning imports.

### AD-2: Ledger is the single source of truth; game state is derived [ADOPTED]

- **Binds:** budgets, health bars, totals, insights, XP, levels, streaks, penalty carry
- **Prevents:** stored HP, XP or totals drifting from the ledger after an edit, delete, recategorise or import; add-then-delete XP farming.
- **Rule:** only these facts are persisted: transactions, categories, budgets and their limit versions, budget resets, sender rules, settings and award unlocks (AD-8). Everything else is recomputed by pure `domain/**/rules/` functions and is **never** persisted (no columns, cache tables or `shared_preferences`): HP, max HP, ratio, carry, totals, XP, level and streaks. Providers may memoize in memory only. **The single exception** is the home-screen widget snapshot (if a widget ships). `WidgetBridge` writes it only from domain output, nothing reads it back, and it can be thrown away at any time.

### AD-3: Single writer per table; commands for multi-table writes

- **Binds:** all persisted entities
- **Prevents:** two features writing the same table with different validation, or writes spanning two repositories with no atomic home.
- **Rule:** every table has exactly one owning repository in `data/` (see Structural Seed), and only that repository writes it. UI mutates state only by calling a notifier command in `state/`. When a write spans tables owned by different repositories, it is one command in `state/commands/` (onboarding is one: `settings` + `sender_rules`) that opens a single `db.transaction` and calls each owning repository inside it. Repositories never call each other. **The single exception** is `BackupService` import (AD-11).

### AD-4: Money and currency [ADOPTED]

- **Binds:** transactions, budgets, parser, formatting, totals, backup
- **Prevents:** float rounding, mixed-currency sums, a converted amount read in the wrong currency, and game balance depending on currency.
- **Rule:**
  - **Representation:** money is `Money(int amountMinor, String currency)`, with an ISO-4217 code and minor units per that currency's exponent. It is never a `double` or a bare `int`. Arithmetic on `Money` across currencies throws.
  - **Budgets:** every budget has exactly one currency, which can't be changed.
  - **Transactions:** a transaction has `amount: Money` and an optional `converted: Money?` that the user enters (as a rate or as the charged amount; there are no FX lookups). It counts toward a budget only when `amount` or `converted` is in that budget's currency. Otherwise it deals 0 damage and is `needsRate`, a value derived on read and never stored.
  - **Entry default:** new entries default to `AppSettings.defaultCurrency`.

### AD-5: The counted rule and ledger aggregates

- **Binds:** HP, Home summary, Insights, budget summaries, review flow
- **Prevents:** HP, Home and Insights each choosing different status filters, credit handling or ranges; unreviewed SMS guesses draining bars.
- **Rule:**
  - **Counted:** one predicate `isCounted(t)` in `domain/ledger/rules/counted.dart` is true iff `status ∈ {auto, manual}` (`review` and `ignored` never count). Every aggregate uses it.
  - **HP:** `netSpend(budget, period) = Σ debits − Σ credits` of counted transactions in the budget's category with `period.start ≤ occurredAt < period.end`, converted per AD-4 and floored at 0. `hp = maxHp − netSpend`, which may go negative (debt HP).
  - **Totals:** totals and insights report **debits and credits separately**. They are per-currency lists of `Money`, never summed across currencies, over the named ranges in `domain/time/rules/ranges.dart`:
    - `week`: starts Monday, local time
    - `period`: the budget period, AD-6 (Insights "Month" means this)
    - `year`: calendar year
  - **Overall health:** the only cross-budget number is `overallHealth(snapshot)`, the mean of `hpRatio` over active budgets.

### AD-6: Budget lifecycle, periods, resets and limit versions

- **Binds:** budgets, HP, carry, streaks, history screens
- **Prevents:** features disagreeing on when a month starts, what a reset clears, which limit applies to a past period, or what deleting or moving a budget does to history.
- **Rule:**
  - **Budget shape:** `Budget{id, categoryId, currency, carryPenalty, startedAt, endedAt?}`. `categoryId` and `currency` can't be changed. "Delete" sets `endedAt`, and the history keeps feeding XP. "Move to another category" means ending the budget and creating a new one. A partial unique index allows at most one budget with `endedAt IS NULL` per category, and that budget is the category's active budget.
  - **Calendar boundaries:** they come from `AppSettings.periodStartDay` (1–31, default 1), clamped to the last day of the month and evaluated in device-local time. `occurredAt` and `createdAt` are UTC epoch milliseconds.
  - **Periods:** a budget's period starts at the latest of {last calendar boundary, last `BudgetReset.at`, `startedAt`} and ends at the earliest of {next calendar boundary, `endedAt`}.
  - **Resets:** a manual reset inserts `BudgetReset(budgetId, at = now)` and nothing else. Back-dating is not allowed. Earlier spends stay in the ledger but leave the new period, and the reset clears any carried penalty.
  - **Limits:** limits are versioned as `BudgetLimit(budgetId, Money limit, effectiveFrom = now)`, with the limit in the budget's currency and insert-only. A period uses the latest version with `effectiveFrom < period.end`.
  - **Recomputation:** changing `periodStartDay` re-derives all history, following AD-2.

### AD-7: Penalty carry is live and debt-only; one ratio function [ADOPTED]

- **Binds:** budgets with `carryPenalty = true`, health-bar rendering, game rules
- **Prevents:** frozen penalties diverging from corrected ledgers, surplus treated as a buff, and divide-by-zero or negative-max being handled differently in UI and game.
- **Rule:**
  - **Max HP:** `maxHp(Pₙ) = max(0, limit(Pₙ) − max(0, −hp(Pₙ₋₁)))` when `carryPenalty`, else `limit(Pₙ)`. It is computed recursively from the ledger on every read and never stored. The recursion stops at `startedAt` and at any period that began with a reset. Positive leftover HP never carries.
  - **Ratio:** `hpRatio(hp, maxHp)` in `domain/budget/rules/hp_ratio.dart` is the only ratio. When `maxHp > 0` it returns `clamp(hp / maxHp, −1, 1)`. When `maxHp == 0` it returns `−1` if `hp < 0`, else `0`. Health-bar UI and game rules both use it.

### AD-8: Game rules: ratio-only, deterministic, sticky unlocks, one evaluator [ADOPTED]

- **Binds:** XP, levels, streaks, achievements / awards / medals / badges
- **Prevents:**
  - game balance depending on currency size, and reset-, back-date- or new-budget-farming;
  - two features defining "survived", "day under budget" or "streak" differently;
  - writers forgetting to evaluate awards, and awards flickering or re-celebrating.
- **Rule:**
  - **Inputs:** every game rule is a pure function in `domain/game/rules/` over one `GameSnapshot` (counted transactions, active and ended budgets, periods, resets, limits, settings) plus `now`. Rules read `hpRatio`, counts, dates and non-money transaction attributes (`origin`, `status`, `createdAt`), never absolute `Money`.
  - **Immutable inputs:** `Transaction.createdAt` and `Transaction.origin` (`manual | sms | paste`) are set once and never edited. Manual entries have a null `sourceHash`.
  - **Grace:** a closed period is judged for game purposes only on transactions created before `period.end + 3 days`. A later back-dated edit still changes HP (AD-5) but never survival, streaks or unlocks for that period.
  - **Terms:** game terms are defined once in `domain/game/rules/terms.dart`. The catalog sets thresholds and XP formulas over these terms, never new terms:
    - **survived period:** a period that ended on a calendar boundary (not a reset or `endedAt`), started on a calendar boundary (so a budget's partial first period doesn't count), and closed with `hp ≥ 0`.
    - **day under budget** (per budget, local date d in a period): cumulative `netSpend` at the end of d is at most `maxHp × elapsedDays / periodDays`.
    - **day logged** (global): a local date on which at least one transaction was **created** (`createdAt`, never `occurredAt`).
    - **streaks:** `periodStreak` (per budget) counts consecutive survived periods, and any non-survived period breaks it, including one ended by a reset. `logStreak` (global) counts consecutive days logged.
    - **window:** the span between two consecutive calendar boundaries (AD-6).
    - **eligible budget** (per window): active at the window's start, with that period starting on the boundary, and with at least one counted debit in its category during the window. It stays in the denominator for the whole window. A reset or `endedAt` inside the window makes it "not under budget" for every remaining day and "not survived" at close. XP rules scale by the *share* of eligible budgets, never their count.
    - **isImported:** `origin ∈ {sms, paste}`.
    - **XP dating:** period-close XP is dated to the first local day of the new window. Day-under-budget XP for d is final only after d ends.
  - **XP and level** are derived and may go down when the ledger is corrected.
  - **Snapshot:** `gameSnapshotProvider` is the only snapshot. It is fed by the drift watch streams plus a clock tick at local midnight and at every period boundary while the app is open.
  - **AwardEvaluator** is the single listener on that provider. It inserts `AwardUnlock(awardId UNIQUE, unlockedAt, seenAt?)` for newly satisfied awards. Notifiers never call it.
  - **Unlocks:** they are never deleted or revoked, except by a backup import (AD-11). `seenAt` drives the celebration queue and "new" badge, and only `AwardRepository` writes it.
  - **Catalog:** award ids, XP sources and the level curve live in a versioned `domain/game/model/catalog.dart`. The spec companion `game-catalog.md` is the authority, and `test/domain/game/catalog_test.dart` asserts every id and number listed there. An id is never reused. A test asserts that no reset, end or new budget ever increases total XP.

### AD-9: SMS and paste ingestion pipeline

- **Binds:** SMS reader, paste SMS, parser, sender rules, import, review queue, flavors
- **Prevents:** parsing or normalisation split between Kotlin and Dart; duplicate or resurrected imports; scan logic in three places; READ_SMS leaking into builds that must not have it.
- **Rule:**
  - **Normalisation:** `normalizeSender` lives in `domain/parsing/rules/sender.dart`. It trims, uppercases, strips the operator prefix `^[A-Z]{2}-` and the TRAI category suffix `-[PSTG]$` (so `VM-HDFCBK-T` → `HDFCBK`). The result is the `senderKey`, and a valid one matches `^[A-Z0-9-]{3,25}$` (a defensive cap; header length is not fixed by TRAI). A message whose `senderKey` is invalid (for example a phone number) is ignored, and paste is the fallback. Dart drops headers ending in `-P` (promotional) before parsing. Any change to `normalizeSender` ships with a migration that re-normalises and merges `sender_rules`.
  - **Shared vector:** `test/fixtures/sender_normalisation.yaml` holds the normalisation cases (including `HDFCBK`, `VM-HDFCBK-T`, `JM-SBIINB-S`, `VM-123456-P`, `+919876543210`). A Dart test and a Kotlin JVM test both run it in CI.
  - **Kotlin channel:** `SmsChannel` (MethodChannel `budgetmane/sms`) takes `{senderKeys, sinceMs}`. It matches addresses loosely (prefix and suffix stripped per the shared vector) and returns raw `{id, address, body, receivedAtMs}` in ascending `receivedAtMs`, at most 1500 per call, plus a `truncated` flag. It skips bodies over 4000 characters. It contains no parsing and does no `-P` filtering.
  - **Parsing:** `parseSms(senderKey, body, registry)` is one pure function in `domain/parsing/rules/` (ported from Kharcha `parser.ts`). It tries the sender's bank format rows first, then the generic patterns, and the first match wins. It returns a `ParsedSms` with a category **slug** and a confidence. `autoAddThreshold = 0.9` lives there. `FormatRow` is defined once in `domain/parsing/model/format_row.dart`. Bank formats are data rows, never per-bank functions.
  - **Bank registry:** `domain/parsing/model/banks.dart` is the only list of supported Indian banks (`bankId`, name, one or more `senderKey`s, `coverage: verified | generic`, optional format rows). Every `verified` bank has at least one debit and one credit fixture in `test/fixtures/sms/<bankId>.yaml`, covering both `-T` and `-S` headers where the bank uses both. Each fixture asserts the amount, direction and confidence band, and the test fails for a `verified` bank without them. `generic` banks rely on the generic patterns until samples exist.
  - **Sender rules:** `SenderRule{senderKey UNIQUE, bankId?, origin: registry | user, disabledAt?}`. Removing a rule sets `disabledAt`, so it never returns. A pure `reconcileSenderRules(registry, rules)` in `domain/parsing/rules/` computes the additions. Only `SenderRepository.applyRegistry()` writes them, and it runs at app start, in the onboarding command and after backup import (AD-11 step 5). Registry changes never ship as drift migrations.
  - **Scanning:** only `SmsImportNotifier.scan(full: bool)` scans. It owns the single-flight lock, the window (`full` covers 90 days, incremental starts at `lastScanAt − 120 s`) and the `lastScanAt` update. It loops while `truncated`, and sets `lastScanAt` to the largest `receivedAtMs` returned, never to `now`. It is triggered at onboarding, on app resume and by the manual "Read new SMS" action.
  - **Importing:** `TransactionRepository.importSms` is idempotent on a UNIQUE `sourceHash`.
    - Inbox messages (`origin = sms`) hash `sha256(utf8(address) + "\n" + utf8(body) + "\n" + receivedAtMs)`, and their `status` is `auto` when `autoAdd && confidence ≥ 0.9`, else `review`.
    - Paste messages (`origin = paste`) hash `sha256("paste\n" + trimmedUppercasedRawSender + "\n" + body)`, always get `status = review`, and default `occurredAt` to the paste time (editable).
    - Both store `rawBody`, the raw `sender` and its `senderKey` (string copies, not foreign keys). All grouping and joins use `senderKey`.
    - Approving a review item sets `status = manual`.
  - **Tombstones:** rows with a `sourceHash` are never hard-deleted. Deleting one sets `status = ignored`, which keeps it as a tombstone.
  - **Flavors:** the inbox reader and the `READ_SMS` permission live in a shared `src/sms/` source set that a flavor opts into. v1 declares only `fdroid`, which opts in. A later `play` flavor is additive and opts in only after Google approval. Dart reads availability only from `smsInboxAvailableProvider` (`unavailable | available | denied | restricted`), which is derived from `appFlavor` and the permission state. `restricted` covers sideloaded APKs on Android 13+, where SMS is a restricted setting. Onboarding then shows localized "Allow restricted settings" steps and falls back to paste. Paste SMS is always available in every flavor.

### AD-10: No network, ever [ADOPTED]

- **Binds:** all release builds, dependencies
- **Prevents:** accidental telemetry, FX lookups, crash reporters or fonts fetched at runtime.
- **Rule:**
  - **Manifests:** no merged **release** manifest of any flavor declares `INTERNET`. Debug and profile builds keep the Flutter default for tooling.
  - **Dependencies:** no dependency that needs network at runtime is added. Fonts and art are bundled assets.
  - **CI:** CI fails the build when a merged release manifest contains `INTERNET`, or when `READ_SMS` appears in a flavor that has not opted into `src/sms/` (AD-13).

### AD-11: Backup is one offline file, replace-all

- **Binds:** backup / restore, schema migrations, award unlocks
- **Prevents:** partial or merged restores corrupting derived state, the evaluator writing while the database is swapped, archives from a newer app version being half-read, and restored flags lying about permissions.
- **Rule:**
  - **Export:** writes `budgetmane-backup-<yyyyMMdd-HHmm>.zip` containing `manifest.json {format: 1, schemaVersion, appVersion, exportedAt}` and `budgetmane.sqlite` (made with `VACUUM INTO`). The file is unencrypted and is shared via the share sheet or saved through the file picker.
  - **Import:** this is the only exception to AD-3 and to AD-8's never-revoked rule. It refuses an archive whose `schemaVersion` is newer than the app's. Steps, in fixed order:
    1. pause `AwardEvaluator`
    2. close the database
    3. swap the file
    4. open and migrate
    5. reconcile `readSms` with the actual permission and flavor, clear `lastScanAt`, and run `SenderRepository.applyRegistry()` (AD-9)
    6. invalidate all providers
    7. resume the evaluator, which runs once

### AD-12: Every schema change is a drift migration

- **Binds:** `data/db/`
- **Prevents:** independently built features editing the schema without migrations, and restored backups failing to open.
- **Rule:** every table change bumps drift `schemaVersion` and goes through `dart run drift_dev make-migrations`. That command produces a step migration, a committed schema snapshot and a generated migration test. Tables are never dropped or recreated in place in a released version. Generated `*.g.dart` files are committed so that F-Droid builds are reproducible.

### AD-13: CI, signing and release follow GymMane's pipeline

- **Binds:** builds, distribution, versioning
- **Prevents:** unreproducible F-Droid builds, toolchain drift between machines, and flavors or keys that block switching between F-Droid and Play.
- **Rule:**
  - **Pipeline:** GitHub Actions, modelled on GymMane's `build-apk.yml`. Flutter is pinned to one exact version (`FLUTTER_VERSION` in the workflow, which matches the Stack), with `pub get --enforce-lockfile`, a fixed `PUB_CACHE`, `--split-debug-info` and `--split-per-abi`.
  - **Jobs:** analyze, test (including `architecture_test`, the drift migration tests, the AD-9 bank fixture and shared-vector tests, and the Kotlin JVM test), building every declared flavor, and the AD-10 manifest checks. A step regenerates the committed `*.g.dart` files and fails on any diff.
  - **Build:** `flutter build apk --release --flavor fdroid --split-per-abi --split-debug-info=build/symbols`, with `default-flavor: fdroid` in `pubspec.yaml`. The F-Droid recipe matches `app-<abi>-fdroid-release.apk`. Native plugins in `pubspec.lock` get GymMane's `--build-id=none` treatment where needed.
  - **Signing:** done in CI from GitHub Secrets. `key.properties` and keystores are never committed. There is one `applicationId` and one signing key, and any later flavor reuses both.
  - **Distribution:** v1 ships only through F-Droid (reproducible build) and GitHub Releases APKs.
  - **Versioning:** `versionCode = flutter.versionCode × 10 + abi`. A release is triggered by a `v<semver>` tag.

## Consistency Conventions

| Concern | Convention |
| --- | --- |
| Entity names | `Transaction`, `Category`, `Budget`, `BudgetLimit`, `BudgetReset`, `SenderRule`, `AwardUnlock`, and `AppSettings` (a value object). Kharcha's names are kept (`direction: debit\|credit`, `status: auto\|review\|ignored\|manual`, `sourceHash`, `rawBody`). |
| IDs | UUID v4 strings for entity ids. `Category.slug` is UNIQUE and stable. `awardId` is a stable slug from the catalog. |
| Categories | Seeded from Kharcha's eight with stable slugs. Users may add, rename or archive (`archivedAt`), but never hard-delete while a category is referenced. `Transaction.categoryId` is non-null. The parser's slug resolves through `CategoryRepository`, and an unknown or archived slug falls back to `transfers`. Colours and icons live with the category in the seed and in `ui/theme`. |
| Settings | `AppSettings` in `domain/settings/model/` is the only shape: `periodStartDay`, `defaultCurrency` (default `INR`), `autoAdd`, `readSms`, `lastScanAt`, `onboardingDone`, theme. Each field has a default and a codec. The table is `settings(key TEXT PK, valueJson TEXT)`. `SettingsRepository` alone maps between them, and `settingsProvider` exposes `AppSettings`, never raw keys. A new setting means a new field. |
| Validation | Entry validation (amount > 0, merchant required, currency valid) lives in the domain model constructors. Repositories reject invalid models. |
| Time | `Clock` is injected from `domain/time/model/clock.dart`, and tests use a fixed clock. Local-time conversion happens only in `domain/time/rules/`. |
| Files | `snake_case.dart`, one public type per file in `domain/`. Providers are named `<thing>Provider` and notifiers `<Thing>Notifier`. |
| User-facing text | Only through `AppLocalizations` (gen-l10n, `lib/l10n/app_en.arb`). There are no string literals in `ui/`. Money uses `intl` `NumberFormat.currency(name: money.currency)`, and dates use `intl` `DateFormat`. |
| Errors | Domain functions return values or throw typed `DomainError` subclasses. Repositories rethrow drift exceptions as `DataError`. The UI shows localized messages, never raw exceptions. |
| Data at rest | The drift database relies on Android device encryption. No app-level encryption (no SQLCipher). |
| Logging | `debugPrint`, debug builds only. No log files and no remote logging (AD-10). |
| UI toolkit | The Material library that ships with the pinned Flutter SDK, styled with a GymMane-derived theme in `ui/theme/`. |
| Licensing | GPLv3. Reused GymMane code keeps its headers. GymMane art (CC BY-SA 4.0) and Kharcha code (MIT) are attributed in `CREDITS.md`. |
| Tests | Every `domain/**/rules/` function has unit tests that use a fixed `Clock`. Repositories are tested against an in-memory drift database. |

## Stack

| Name | Version |
| --- | --- |
| Flutter (stable, pinned in CI) | 3.47.7 |
| Dart | bundled with Flutter 3.47.7 (`sdk: ^3.13.0`) |
| drift / drift_dev / drift_flutter | ^2.35.2 / ^2.35.1 / ^0.3.1 (`sqlite3_flutter_libs` is EOL and not used) |
| build_runner | ^2.16.1 |
| flutter_riverpod | ^3.4.3 |
| intl / flutter_localizations | ^0.20.3 / SDK |
| archive / path_provider | ^4.5.2 / ^2.1.6 |
| file_picker / share_plus | ^13.1.0 / ^13.3.1 (newer APIs than GymMane's, so port the backup code rather than copy it) |
| uuid / crypto | ^4.6.0 / ^3.0.7 |
| Android minSdk / targetSdk | 24 / 36 |
| Kotlin (SmsChannel) | as bundled by the Flutter 3.47.7 template |

## Structural Seed

```mermaid
erDiagram
  CATEGORY ||--o{ BUDGET : "one active (endedAt null)"
  CATEGORY ||--o{ TRANSACTION : classifies
  BUDGET ||--|{ BUDGET_LIMIT : "insert-only versions"
  BUDGET ||--o{ BUDGET_RESET : "manual resets"
  AWARD_UNLOCK }o--|| AWARD_CATALOG : "id from domain catalog"
```

```mermaid
flowchart LR
  inbox[(Android SMS inbox)] --> ch[SmsChannel Kotlin: raw only]
  ch --> scan[SmsImportNotifier.scan]
  paste[Paste SMS] --> repo
  manual[Manual entry] --> repo
  scan --> repo[TransactionRepository<br/>dedupe on sourceHash]
  parse[domain parseSms] --> scan
  parse --> paste
  repo --> db[(drift DB)]
  db -- watch streams --> snap[gameSnapshotProvider]
  clock[midnight / boundary tick] --> snap
  snap --> hp[domain: hp, carry, hpRatio] --> bars[ui: health bars]
  snap --> game[domain/game: xp, level, streaks] --> hud[ui: XP / level]
  snap --> ev[AwardEvaluator] --> unlock[(AwardUnlock)]
```

```text
lib/
  main.dart
  domain/      # <area>/{model,rules}/ for money, time, ledger, budget, game, parsing, settings
  data/        # db/ (drift tables, migrations, schema snapshots), repositories/, sms/, backup/
  state/       # providers, notifiers, commands/, award_evaluator.dart
  ui/          # screens/, widgets/ (health_bar, xp_bar, award_medal), theme/
  l10n/        # app_en.arb (gen-l10n)
android/app/src/sms/      # SmsChannel + READ_SMS manifest; opted into by flavors
android/app/src/fdroid/   # the only v1 flavor overlay (includes sms)
.github/workflows/        # build.yml per AD-13
test/                     # architecture_test.dart, domain/, data/, drift schema tests, fixtures/sms/<bankId>.yaml
```

**Repository ownership:**
- `TransactionRepository`: transactions
- `CategoryRepository`: categories
- `BudgetRepository`: budgets, budget_limits, budget_resets
- `SenderRepository`: sender_rules
- `SettingsRepository`: settings
- `AwardRepository`: award_unlocks
- `BackupService`: whole-database export and import, under AD-11

**Environments:** there is no server, so the only environments are debug and release builds. The only v1 flavor is `fdroid` (F-Droid reproducible builds, plus GitHub Releases APKs), which includes SMS. Fastlane metadata follows GymMane's layout.

**Bootstrap:** the current repository is a `dart create` console template. It gets replaced with `flutter create --platforms=android --org <org>` before the first story.

## Deferred

| Item | Why it can wait |
| --- | --- |
| Bank format rows and fixtures per bank | Data in AD-9's registry. The coverage test fixes what "covered" means, so the banks can be added in any order. |
| Encrypted backup | AD-11's `format` field allows a `format: 2` later. |
| Home-screen widget, budget alert notifications | Optional features. A widget must use AD-2's single disposable-snapshot exception. Background alerts must compute through `domain/` rules, never stored HP. |
| Migration to `material_ui` 1.0 (out of the SDK) | Stays on the SDK Material of pinned 3.47.7. Revisit when the Flutter pin moves to a release that deprecates the SDK library. |
| Additional languages | gen-l10n is in place, so translations are additive. |
| RCS bank messages | Stored by Google Messages and invisible to `READ_SMS`. Paste covers them. Revisit if banks move alerts to RCS. |
| Google developer verification | Enforcement covers sideloaded and F-Droid installs and reaches India in 2027. Decide on registering the `applicationId` and key before then. |
| Timezone travel edge cases | Local-time period math is the v1 rule (AD-6). Revisit if bars shift while users travel. |
| Recurring transactions, account transfers, an accounts entity | Not in Kharcha v1. If added, they must feed AD-5 through `Transaction` rows. |
| Google Play distribution (`play` flavor, READ_SMS declaration) | Post-v1. It is additive under AD-9 and AD-13: a new flavor that opts into `src/sms/` only after approval and reuses the `applicationId` and key. |
