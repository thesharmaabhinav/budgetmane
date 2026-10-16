---
epic: 1
title: 'Log my spending (installable offline ledger)'
lane: 'Gate (both lanes) → Lane A'
status: final
index: ../epics.md
---

# Epic 1: Log my spending (installable offline ledger)

The user installs BudgetMane (a signed release APK), completes basic onboarding, and adds, edits, and deletes transactions in any currency (with converted amounts), manages categories, browses and searches the full ledger, and sees this period's debit and credit totals per currency on Home.

**Release:** `v0.1`

**Story order:** Stories 1.1–1.6 are the foundation gate and end at the **🚦 Lanes-open milestone**. Stories 1.7–1.15 run in Lane A after it. Epic 3's pure-Dart parsing can start once 1.6 merges.

**FRs covered:** FR1, FR2, FR4, FR16, FR17, FR32 (Home totals portion), FR32a, FR36 (core: period start day, default currency, theme), FR37 (core: period start day, default currency, theme)
**UX-DRs covered:** 1–6, 12, 16 (shell), 17, 18 (core steps), 19 (Home shell, totals, recent, FAB), 20, 21, 28 (You shell), 30 (Categories, Settings), 33 (no transactions, validation), 34 (transaction-row swipe), 36–39

**Definition of done for every UI story in this epic:** UX-DR36 (motion), UX-DR38 (voice and l10n — no string literals in `ui/`), UX-DR40 (TalkBack labels), UX-DR42 (`Semantics`), UX-DR43 (color never the only signal), UX-DR44 (200% font scale), UX-DR46 (focus order, sheet focus trap), and UX-DR47 (contrast). l10n keys are prefixed `ledger*` or `app*`.

---

### Story 1.1: Bootstrap the Flutter Android project

As a developer,
I want the repository replaced with a pinned Flutter Android project laid out per the architecture spine,
So that every later story builds on the same toolchain, structure, and licensing.

**Requirements:** Starter template (spine Bootstrap), Stack, NFR3, NFR9, NFR10, AD-13 (flavor)
**Shared files:** `pubspec.yaml`, `pubspec.lock`, `android/`, `lib/main.dart`, `l10n.yaml`, `LICENSE`, `CREDITS.md`

**Acceptance Criteria:**

**Given** the current `dart create` console template
**When** the project is regenerated with `flutter create --platforms=android --org <org>`
**Then** the console template is removed and the app builds and launches on an Android 7.0 (API 24) emulator and an API 36 emulator
**And** `android/app/build.gradle` sets `minSdk 24` and `targetSdk 36`

**Given** the spine's Stack table
**When** `pubspec.yaml` is written
**Then** it pins Flutter 3.47.7 (`sdk: ^3.13.0`), drift ^2.35.2, drift_dev ^2.35.1, drift_flutter ^0.3.1, build_runner ^2.16.1, flutter_riverpod ^3.4.3, intl ^0.20.3, flutter_localizations, archive ^4.5.2, path_provider ^2.1.6, file_picker ^13.1.0, share_plus ^13.3.1, uuid ^4.6.0, and crypto ^3.0.7
**And** `sqlite3_flutter_libs` is not a dependency
**And** `pubspec.lock` is committed

**Given** the spine's Structural Seed
**When** the folders are created
**Then** `lib/domain/`, `lib/data/`, `lib/state/`, `lib/ui/`, `lib/l10n/`, `android/app/src/sms/`, `android/app/src/fdroid/`, `.github/workflows/`, and `test/` exist
**And** a single product flavor `fdroid` is declared and `default-flavor: fdroid` is set in `pubspec.yaml`

**Given** gen-l10n is configured with `lib/l10n/app_en.arb`
**When** the app starts
**Then** the app title is read through `AppLocalizations`, not a string literal

**Given** licensing requirements
**When** the bootstrap is committed
**Then** `LICENSE` is GPLv3 and `CREDITS.md` exists with sections for GymMane art (CC BY-SA 4.0) and Kharcha code (MIT)
**And** Nunito font files and the Phosphor icon font are bundled assets declared in `pubspec.yaml`, with no runtime font fetching

---

### Story 1.2: CI guardrails

As a developer,
I want CI to enforce the architecture's non-negotiable rules on every push,
So that layer leaks, network permissions, and stale generated code can never merge.

**Requirements:** AD-1, AD-10, AD-12 (generated files), AD-13 (pipeline, jobs), NFR1
**Shared files:** `.github/workflows/build.yml`, `test/architecture_test.dart`

**Acceptance Criteria:**

**Given** a push or pull request
**When** the GitHub Actions workflow runs
**Then** it uses `FLUTTER_VERSION: 3.47.7`, `flutter pub get --enforce-lockfile`, and a fixed `PUB_CACHE`
**And** it runs `flutter analyze` and `flutter test`, failing on any error

**Given** `test/architecture_test.dart`
**When** it scans every Dart import under `lib/`
**Then** it fails if any file in `lib/domain/` imports Flutter, drift, Riverpod, or `dart:io`
**And** it fails if any file in `lib/ui/` imports `domain/**/rules/`, `data/`, or drift
**And** it passes on the bootstrap code

**Given** the build job assembles the release variant of every declared flavor
**When** the merged release `AndroidManifest.xml` is inspected
**Then** the job fails if it contains `android.permission.INTERNET`
**And** the job fails if `android.permission.READ_SMS` appears in a flavor that has not opted into `src/sms/`

**Given** committed `*.g.dart` files
**When** CI runs `dart run build_runner build --delete-conflicting-outputs`
**Then** the job fails if `git diff --exit-code` reports any change

---

### Story 1.3: Money and time domain core

As a developer,
I want `Money`, `Clock`, and calendar range rules as pure, tested domain code,
So that every feature handles amounts and dates the same way and never mixes currencies.

**Requirements:** AD-4, AD-5 (ranges), AD-6 (calendar boundaries), NFR6, NFR11; conventions: Time, Errors, Validation
**Shared files:** none outside `lib/domain/money/`, `lib/domain/time/`, `lib/domain/errors/`

**Acceptance Criteria:**

**Given** `Money(int amountMinor, String currency)` in `domain/money/model/`
**When** it is constructed with a code that is not a valid ISO-4217 code
**Then** it throws a typed `DomainError` subclass
**And** a bundled ISO-4217 table supplies the minor-unit exponent per currency (INR 2, JPY 0, KWD 3)

**Given** two `Money` values in different currencies
**When** they are added, subtracted, or compared
**Then** a typed `DomainError` is thrown
**And** same-currency arithmetic returns exact integer results with no `double` anywhere in the type
**And** arithmetic that would overflow a 64-bit integer throws a `DomainError` instead of wrapping

**Given** `convert(Money from, String rate, String targetCurrency)` in `domain/money/rules/`
**When** it runs
**Then** it parses the rate as an exact decimal string (never a `double`), rejects a rate ≤ 0 with a `DomainError`, adjusts for the difference in minor-unit exponents, and rounds half-even to the target's minor unit
**And** unit tests cover JPY→INR, KWD→INR, and USD→INR, including a half-way rounding case

**Given** `Clock` in `domain/time/model/clock.dart`
**When** tests run
**Then** every rule takes an injected `Clock`, and tests use a fixed clock

**Given** `periodStartDay` d (1–31) in `domain/time/rules/`
**When** calendar boundaries are computed for a month shorter than d
**Then** the boundary clamps to the last day of that month (d=31 in February gives 28 or 29 February)
**And** boundaries are evaluated in the device's current local time zone, while stored timestamps are UTC epoch milliseconds
**And** when local 00:00 doesn't exist on a date (a DST transition), the boundary is the first valid local instant after it

**Given** `domain/time/rules/ranges.dart`
**When** the `week`, `period`, and `year` ranges are requested for an instant
**Then** `week` starts Monday 00:00 local time, `period` runs from the last calendar boundary to the next, and `year` is the calendar year
**And** unit tests cover a DST transition (including a date with no local midnight), a leap year, and `periodStartDay` 1, 15, 29, 30, and 31

---

### Story 1.4: Complete v1 database schema

As a developer,
I want the complete v1 drift schema created once and verified against the spine,
So that both lanes build on a fixed schema and never collide on migrations during `v0.x`.

**Requirements:** AD-2, AD-3, AD-6 (budget shape, index), AD-8 (`AwardUnlock`), AD-9 (`SenderRule`, `sourceHash`), AD-12, conventions (Entity names, IDs, Settings, Data at rest)
**Shared files:** `lib/data/db/**`, `drift_schemas/`
**Note:** This deliberately creates all eight tables up front, an approved deviation from "create tables only when needed", so the parallel lanes never write competing migrations.

**Acceptance Criteria:**

**Given** the drift database in `lib/data/db/`
**When** it is generated at `schemaVersion = 1`
**Then** it defines exactly these tables: `transactions`, `categories`, `budgets`, `budget_limits`, `budget_resets`, `sender_rules`, `settings`, and `award_unlocks`
**And** no table or column stores HP, max HP, ratio, carry, totals, XP, level, or streaks (AD-2)

**Given** the `transactions` table
**When** its columns are inspected
**Then** it has `id` (UUID v4 text PK), `direction` (`debit|credit`), `amountMinor`, `currency`, `convertedAmountMinor?`, `convertedCurrency?`, `merchant`, `categoryId` (non-null FK), `occurredAt` and `createdAt` (UTC epoch ms), `origin` (`manual|sms|paste`), `status` (`auto|review|ignored|manual`), `sourceHash?` (UNIQUE), `rawBody?`, `sender?`, and `senderKey?`

**Given** the remaining tables
**When** they are inspected
**Then** they have these columns and constraints:

| Table | Columns | Constraints |
| --- | --- | --- |
| `categories` | `id`, `name`, `iconKey`, `colorToken`, `slug`, `archivedAt?` | UNIQUE `slug` |
| `budgets` | `id`, `categoryId`, `currency`, `carryPenalty`, `startedAt`, `endedAt?` | partial unique index: one row with `endedAt IS NULL` per `categoryId` |
| `budget_limits` | `budgetId`, `limitMinor`, `currency`, `effectiveFrom` | — |
| `budget_resets` | `budgetId`, `at` | — |
| `sender_rules` | `senderKey`, `bankId?`, `origin` (`registry|user`), `disabledAt?` | UNIQUE `senderKey` |
| `settings` | `key` (TEXT PK), `valueJson` (TEXT) | — |
| `award_unlocks` | `awardId`, `unlockedAt`, `seenAt?` | UNIQUE `awardId` |

**Given** the schema checklist in the story's PR description
**When** the PR is reviewed
**Then** every column of every spine entity, every `AppSettings` field's storage key, every UNIQUE constraint, and the partial index is ticked off against the spine's entity definitions

**Given** `dart run drift_dev make-migrations`
**When** it runs
**Then** the v1 schema snapshot and generated schema test are committed
**And** a test helper opens an in-memory drift database for repository tests

---

### Story 1.5: Theme and design tokens

As a user,
I want BudgetMane to look like GymMane's warm, game-forward shell in light, dark, and AMOLED modes,
So that the app feels familiar and readable in any lighting.

**Requirements:** UX-DR1–UX-DR6, UX-DR17, UX-DR47
**Shared files:** `lib/ui/theme/**`, `lib/ui/widgets/buttons/**`

**Acceptance Criteria:**

**Given** `lib/ui/theme/`
**When** the theme is built
**Then** every color token from DESIGN.md frontmatter (surfaces, ink, brand, health, money, eight category colors with light and dark values, plus eight extra user-category swatches) exists for light, dark, and AMOLED modes with the exact hex values
**And** a unit test asserts every light-mode category color and swatch reaches at least 3:1 against `page-bg`, `surface-base`, `surface-raised`, and `surface-raised-2`

**Given** the typography tokens
**When** text styles are created
**Then** `display`, `title`, `headline`, `body`, `meta`, `label-caps`, `money-hero`, `money-row`, and `nav-label` use bundled Nunito with the specified sizes and weights
**And** `money-hero` and `money-row` enable `FontFeature.tabularFigures()`

**Given** the spacing, radius, and motion tokens
**When** they are referenced from widgets
**Then** they are named constants (spacing 4–32, `margin-mobile` 20, `nav-clearance` 96, `fab-clearance` 168, `touch-min` 48; radii xs–full; motion durations from EXPERIENCE.md), with no magic numbers in screens

**Given** the shared button, FAB, and sheet widgets
**When** they are rendered
**Then** `button-primary` is ember, 52px, full pill; `button-secondary` is `surface-raised-2`, 48dp; `fab-add` is ember; sheets use `surface-raised`, `rounded.xl`, and a blurred scrim, entering in 300ms (decelerate) and exiting in 200ms (accelerate)
**And** every tappable widget has a hit area of at least 48dp

**Given** an icon helper
**When** any icon is shown
**Then** it comes from bundled Phosphor at 20, 24, or 32dp (Regular, with Fill only for active or selected), and no emoji is used as an icon

---

### Story 1.6: App shell with extension points 🚦

As a user,
I want a floating nav pill with Home and You and a stable app frame,
So that I can move around the app, and later features slot in without reshuffling it.

**Requirements:** UX-DR16 (shell), UX-DR19 (Home shell), UX-DR28 (You shell), UX-DR39; Epic 1 extension points
**Shared files:** `lib/ui/shell/**`, `lib/state/registries/**`, `lib/main.dart`
**Milestone:** merging this story opens both lanes (🚦 Lanes-open).

**Acceptance Criteria:**

**Given** the tab registry
**When** the app starts
**Then** the floating glass nav pill shows the registered tabs in order, each with a Phosphor icon and `nav-label` text; the active tab shows the filled icon in `ember`, and inactive tabs show the regular icon in `ink-secondary`
**And** in this story only Home and You are registered, and each registration can supply a badge-count stream rendered as a `nav-badge` (TalkBack: "<Tab>, N messages need review" via the tab's label provider)
**And** the badge is hidden at 0, shows "99+" above 99, and its TalkBack label uses an ARB plural ("1 message needs review")

**Given** the Home screen
**When** it renders
**Then** it lays out named section slots in the order EXPERIENCE.md defines: `xpHeader`, `healthCard`, `reviewPrompt`, `totals`, and `recent`; empty slots render nothing
**And** a later epic fills a slot by registering a widget in its own file, without editing `home_screen.dart`

**Given** the You screen
**When** it renders
**Then** it lists registered You sections in a declared order, and later epics add sections without editing the You screen file

**Given** the onboarding-step registry
**When** steps are registered
**Then** each step declares an order, a widget, and an optional write callback
**And** the registry returns the steps sorted by order together with their write callbacks, verified by a unit test with two fake steps registered out of order

**Given** the app frame
**When** the user uses the system back gesture
**Then** an open sheet closes first, then the current tab pops to its root, then a non-Home tab root switches to Home, then the app exits from Home
**And** the app is portrait-only and edge-to-edge, with the nav pill above the gesture area and scrolling content reserving `nav-clearance` plus the gesture inset

---

### Story 1.7: F-Droid reproducibility spike

As a developer,
I want proof that a release APK with drift and native SQLite builds reproducibly without prebuilt binary downloads,
So that the F-Droid path is de-risked before features pile on.

**Requirements:** AD-13 (Build, reproducible), NFR4; assumption audit A6
**Shared files:** `pubspec.yaml` (hook options only), `android/` build config, `docs/spikes/fdroid-repro.md`

**Acceptance Criteria:**

**Given** the bootstrap app opening the v1 drift database
**When** `flutter build apk --release --flavor fdroid --split-per-abi --split-debug-info=build/symbols` runs
**Then** native SQLite is compiled from source (or comes from an F-Droid-acceptable source), with no prebuilt binary fetched during the build
**And** the build log is checked for network fetches of native binaries

**Given** two clean builds from the same commit on different machines or clean containers
**When** their `app-<abi>-fdroid-release.apk` outputs are compared (unsigned, or with `apksigcopier` comparison)
**Then** they are byte-for-byte identical, with `--build-id=none` applied to native plugins where needed

**Given** the spike's result
**When** it is written up in `docs/spikes/fdroid-repro.md`
**Then** it records the exact build flags and hook settings that Story 1.15 must use
**And** if reproducibility cannot be achieved, the story ends by raising a correct-course on the architecture spine instead of shipping a workaround

---

### Story 1.8: Settings and the You tab

As a user,
I want a You tab with a Settings screen where I can set my period start day, default currency, and theme,
So that the app uses my pay cycle, my currency, and my preferred look.

**Requirements:** FR37 (core), UX-DR2, UX-DR28 (You shell), UX-DR30 (Settings); conventions (Settings); AD-3
**Shared files:** `lib/domain/settings/**`, `lib/data/repositories/settings_repository.dart`, `lib/ui/screens/you/**`, `lib/ui/screens/settings/**`

**Acceptance Criteria:**

**Given** `AppSettings` in `domain/settings/model/`
**When** it is defined
**Then** it has fields `periodStartDay` (default 1), `defaultCurrency` (default `INR`), `autoAdd`, `readSms`, `lastScanAt`, `onboardingDone`, `theme` (`system|light|dark|amoled`, default `system`), and `swipeHintSeen` (default false), each with a default and a JSON codec
**And** only `SettingsRepository` reads and writes the `settings` table, and `settingsProvider` exposes `AppSettings`, never raw keys

**Given** the You tab is registered
**When** the user opens it
**Then** it shows a Settings entry registered as a You section

**Given** the Settings screen
**When** the user changes the period start day
**Then** only values 1–31 can be chosen, and the setting persists across restarts

**Given** the Settings screen
**When** the user picks a default currency
**Then** the picker lists valid ISO-4217 codes with names, and the choice persists
**And** when a default currency was already set, the picker shows "Existing budgets and transactions keep their currency." before confirming; no stored amount, converted amount, or budget is rewritten

**Given** the Settings screen
**When** the user picks System, Light, Dark, or AMOLED
**Then** the theme switches immediately with no restart and persists
**And** System follows the device's dark-mode setting

---

### Story 1.9: Categories

As a user,
I want Kharcha's eight categories ready on first launch, and the ability to add, rename, and archive my own,
So that I can classify spending the way I think about it.

**Requirements:** FR16, FR17, UX-DR30 (Categories); conventions (Categories); AD-3
**Shared files:** `lib/domain/ledger/model/category.dart`, `lib/data/repositories/category_repository.dart`, `lib/ui/screens/categories/**`

**Acceptance Criteria:**

**Given** a fresh database
**When** the app first opens it
**Then** exactly eight categories are seeded with stable slugs `food`, `groceries`, `travel`, `bills`, `shopping`, `health`, `entertainment`, and `transfers`, each with its DESIGN.md color and a Phosphor icon
**And** reopening the app does not seed duplicates

**Given** the Categories screen (a You section)
**When** the user adds a category with a name, an icon, and a color from the eight seed colors plus eight extra swatches
**Then** it appears in the list and in category pickers, with a new unique slug derived from the name (a numeric suffix is added when the slug already exists, including seed slugs)

**Given** the user adds or renames a category
**When** the trimmed name is empty, or matches another category's name case-insensitively
**Then** an inline localized message explains why, and nothing is saved

**Given** an existing category
**When** the user renames it
**Then** its name changes everywhere it is shown, and its slug does not change

**Given** a category
**When** the user archives it
**Then** it gets `archivedAt`, disappears from pickers for new entries, and existing transactions keep showing it
**And** archiving `transfers` (the import fallback) or the last unarchived category is refused with a localized message

**Given** a category
**When** it is referenced by no transaction and no budget
**Then** the Categories screen offers Delete, and `CategoryRepository` hard-deletes it

**Given** a category referenced by any transaction or budget
**When** the user looks for a hard-delete action
**Then** none is shown, and `CategoryRepository` rejects such a delete with a `DataError`

---

### Story 1.10: Add a transaction

As a user,
I want to add a debit or credit with an amount, currency, merchant, category, and date from a FAB on Home,
So that I can log spending in seconds, including foreign-currency spends.

**Requirements:** FR1 (add), FR2, FR4, UX-DR12, UX-DR17 (FAB), UX-DR19 (FAB, recent), UX-DR20, UX-DR33 (validation); AD-4; conventions (Validation)
**Shared files:** `lib/domain/ledger/model/transaction.dart`, `lib/data/repositories/transaction_repository.dart` (manual paths), `lib/ui/screens/transaction_sheet/**`, `lib/ui/widgets/transaction_row.dart`, Home `recent` slot

**Acceptance Criteria:**

**Given** Home
**When** the user taps the FAB
**Then** the Transaction sheet opens with Debit selected, the default currency preselected, the date set to now, and focus on the amount field

**Given** the sheet
**When** the user saves with amount ≤ 0, more decimal places than the currency's minor unit allows (for example JPY 12.5), an empty merchant, or an invalid currency
**Then** a localized inline message appears under the offending field, the sheet stays open, and nothing is written
**And** the `Transaction` constructor enforces the same rules, so the repository rejects invalid models

**Given** the date picker
**When** it opens
**Then** dates after today can't be picked

**Given** a currency different from the default currency
**When** the user selects it
**Then** a "Converted amount" row appears with an "Enter rate / Enter charged amount" switch, and the resulting converted `Money` is stored in the default currency
**And** a rate is converted with Story 1.3's `convert`; a rate or charged amount that is empty or ≤ 0 shows an inline localized message; only the converted `Money` is persisted, never the rate
**And** if the currency is changed back to the default currency, the converted amount is cleared and not stored

**Given** a valid entry
**When** the user saves
**Then** a transaction is stored with `origin = manual`, `status = manual`, `sourceHash = null`, an immutable `createdAt = now`, and a UUID v4 id
**And** the sheet closes and the row appears at the top of Home's recent list

**Given** the Home `recent` slot
**When** transactions exist
**Then** it shows the latest rows: a category dot, the merchant in `headline`, the date in `meta`, and a right-aligned amount ("−₹450" in `debit`, "+₹2,000" in `credit`) with tabular figures
**And** TalkBack reads direction in words ("spent ₹450 at Swiggy")

---

### Story 1.11: Edit and delete a transaction

As a user,
I want to fix or remove a manual transaction,
So that my ledger stays accurate when I make a mistake.

**Requirements:** FR1 (edit, delete), UX-DR20 (delete with undo), UX-DR34, UX-DR37
**Shared files:** `lib/ui/screens/transaction_sheet/**`, `lib/ui/widgets/transaction_row.dart`, `transaction_repository.dart` (manual paths)

**Acceptance Criteria:**

**Given** a transaction row
**When** the user taps it
**Then** the Transaction sheet opens prefilled, and saving applies the same validation as adding
**And** `createdAt` and `origin` are never changed by an edit

**Given** a manual transaction in the sheet
**When** the user taps Delete
**Then** the row is removed and a snackbar with Undo stays for 8s (not auto-dismissed while TalkBack is on)
**And** Undo restores the row with its original id and `createdAt`

**Given** a second delete while an Undo snackbar is still showing
**When** it happens
**Then** the snackbars queue, so each deletion keeps its own Undo

**Given** a transaction row
**When** the user swipes it
**Then** a labeled Delete button is revealed, but nothing happens on release; the action runs only when the revealed button is tapped

**Given** the first swipeable list the user ever sees
**When** it first appears
**Then** a one-time swipe hint is shown and `AppSettings.swipeHintSeen` is set to true through `SettingsRepository`, so it never shows again, including after a restart

---

### Story 1.12: All transactions

As a user,
I want to browse my full ledger, filter by status, and search by merchant,
So that I can find any transaction quickly.

**Requirements:** FR32a, UX-DR21
**Shared files:** `lib/ui/screens/all_transactions/**`, `lib/state/ledger/**`

**Acceptance Criteria:**

**Given** Home's recent list
**When** the user taps "See all"
**Then** All transactions opens, listing every transaction newest first using the transaction row

**Given** All transactions
**When** it opens with no filter selected
**Then** the All filter is active and rows of every status are shown

**Given** All transactions
**When** the user selects the Counted, Review, or Ignored filter
**Then** only rows with `status ∈ {auto, manual}`, `review`, or `ignored` respectively are shown, using the shared `isCounted` predicate for Counted

**Given** All transactions
**When** the user types into search
**Then** the list narrows, as they type, to merchants containing the trimmed text, using Unicode case folding (so non-English merchant names match)
**And** a query that is empty after trimming shows every row

**Given** a filter or search with no matches
**When** the list is empty
**Then** a localized empty message is shown instead of a blank screen

**Given** the screen accepts an optional category argument
**When** it is opened with a category
**Then** only that category's rows are shown (used later by Insights drill-down)

---

### Story 1.13: This period's totals on Home

As a user,
I want Home to show this period's debits and credits per currency,
So that I see what went out and came in without currencies being blended.

**Requirements:** FR32 (Home totals portion), AD-5 (counted, totals), UX-DR19 (totals), UX-DR33 (no transactions); NFR6
**Shared files:** `lib/domain/ledger/rules/counted.dart`, `lib/domain/ledger/rules/totals.dart`, Home `totals` slot

**Acceptance Criteria:**

**Given** `isCounted(t)` in `domain/ledger/rules/counted.dart`
**When** it is evaluated
**Then** it is true if and only if `status ∈ {auto, manual}`, and unit tests cover all four statuses

**Given** a pure totals function over the `period` range
**When** counted transactions exist in INR and USD
**Then** it returns debits and credits as separate per-currency lists of `Money`, never summed across currencies
**And** review and ignored rows are excluded

**Given** the Home `totals` slot
**When** it renders
**Then** each currency is on its own line, debits in `debit` with "−" and credits in `credit` with "+", using tabular figures

**Given** transactions exist but none are counted in the current period
**When** Home renders
**Then** the `totals` slot shows "Nothing counted this period."

**Given** no transactions at all
**When** Home renders
**Then** it shows "Nothing logged yet. Add one or read your SMS." with an Add action (the SMS action is added by Epic 3)

**Given** the user changes `periodStartDay` in Settings
**When** Home re-renders
**Then** totals are re-derived for the new period with no stored values involved

---

### Story 1.14: First-run onboarding

As a new user,
I want a short onboarding that sets my period start day, default currency, and theme,
So that the app is set up for me before I log anything.

**Requirements:** FR36 (core), UX-DR18 (core steps); AD-3 (onboarding command)
**Shared files:** `lib/ui/screens/onboarding/**`, `lib/state/commands/onboarding_command.dart`, onboarding-step registrations

**Acceptance Criteria:**

**Given** `onboardingDone` is false
**When** the app launches
**Then** onboarding is shown instead of Home, with registered steps in order: period start day (default 1), default currency (default INR), and theme (default System)

**Given** the user completes the last step
**When** they tap Finish
**Then** the onboarding command writes every registered step's values and `onboardingDone = true` inside one `db.transaction`, then shows Home
**And** if any write fails, nothing is committed, a localized error is shown, and the user stays on the last step with Finish available to retry

**Given** onboarding is showing
**When** the user uses the system back gesture
**Then** it returns to the previous step, and on the first step it exits the app without writing anything

**Given** onboarding was completed
**When** the app is relaunched
**Then** onboarding is not shown again

**Given** the onboarding-step registry
**When** a later epic registers an extra step (for example SMS reading or Restore a backup)
**Then** it appears in its declared position without edits to the onboarding screen or command files

---

### Story 1.15: Signed release workflow

As a user,
I want to install BudgetMane from a signed GitHub pre-release APK,
So that I can run the real app on my phone from `v0.1`.

**Requirements:** AD-13 (Build, Signing, Versioning, Distribution), NFR4; release milestones; Story 1.7 findings
**Shared files:** `.github/workflows/release.yml`, `android/app/build.gradle`

**Acceptance Criteria:**

**Given** a pushed tag `v<semver>`
**When** the release workflow runs
**Then** it first fails unless the tag matches semver (`v1.2.3` or `v1.2.3-rc.1`)
**And** it runs `flutter build apk --release --flavor fdroid --split-per-abi --split-debug-info=build/symbols` with the flags and hook settings recorded in `docs/spikes/fdroid-repro.md`
**And** it signs the APKs from GitHub Secrets, with no keystore or `key.properties` in the repository

**Given** a tag below `v1.0.0`, or any tag with a pre-release suffix such as `-rc.1`
**When** the GitHub Release is created
**Then** it is marked as a pre-release, attaches each `app-<abi>-fdroid-release.apk`, and its notes say "Pre-release: may require reinstall; data may not carry over"

**Given** the build
**When** version codes are assigned
**Then** `versionCode = flutter.versionCode × 10 + abi`, and every ABI APK has a distinct code

**Given** the released APK
**When** it is installed on a device
**Then** it installs over a previous `v0.x` APK signed with the same key, and its merged manifest has no `INTERNET` permission
