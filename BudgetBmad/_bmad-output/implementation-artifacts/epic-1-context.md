# Epic 1 Context: Log my spending (installable offline ledger)

<!-- Compiled from planning artifacts. Edit freely. Regenerate with compile-epic-context if planning docs change. -->

## Goal

Ship `v0.1`: a signed, offline Android APK in which the user completes basic onboarding, adds/edits/deletes transactions in any currency (with an optional user-entered converted amount), manages categories, browses and searches the full ledger, and sees this period's debit and credit totals per currency on Home. The epic also lays the foundation every other epic builds on: the bootstrap project, CI guardrails, `Money`/time domain core, the complete v1 schema, theme tokens, and an app shell with extension points. Stories 1.1–1.6 form the foundation gate ending at the **Lanes-open milestone** (both dev lanes start there); 1.7–1.15 run in Lane A afterward.

## Stories

- Story 1.1: Bootstrap the Flutter Android project
- Story 1.2: CI guardrails
- Story 1.3: Money and time domain core
- Story 1.4: Complete v1 database schema
- Story 1.5: Theme and design tokens
- Story 1.6: App shell with extension points (Lanes-open milestone)
- Story 1.7: F-Droid reproducibility spike
- Story 1.8: Settings and the You tab
- Story 1.9: Categories
- Story 1.10: Add a transaction
- Story 1.11: Edit and delete a transaction
- Story 1.12: All transactions
- Story 1.13: This period's totals on Home
- Story 1.14: First-run onboarding
- Story 1.15: Signed release workflow

## Requirements & Constraints

- Transactions: direction (debit/credit), category, merchant, amount in any ISO-4217 currency, optional converted amount entered as a rate or as the charged amount. Reject amount ≤ 0, too many decimal places for the currency, empty merchant, or invalid currency, with localized inline messages. New entries default to the default currency.
- Categories: Kharcha's eight seeded with stable slugs (`food`, `groceries`, `travel`, `bills`, `shopping`, `health`, `entertainment`, `transfers`); users add, rename (slug unchanged), archive; hard-delete only when unreferenced by any transaction or budget. `transfers` and the last unarchived category can't be archived.
- All transactions: full ledger newest first, status filter (All / Counted / Review / Ignored), merchant search with Unicode case folding, optional category argument (used later by Insights).
- Home totals: debits and credits per currency for the current period, never summed across currencies; review/ignored rows excluded.
- Onboarding and Settings (core): period start day (1–31, default 1), default currency (default INR), theme (system/light/dark/amoled, default system). Changing default currency never rewrites stored amounts or budgets.
- No network ever: no `INTERNET` permission in any release manifest; fonts/icons bundled; no FX lookups, telemetry, or remote logging (`debugPrint` in debug only).
- Platform: Android only, Flutter 3.47.7 pinned, minSdk 24 / targetSdk 36. Licensing GPLv3; GymMane art (CC BY-SA 4.0) and Kharcha code (MIT) credited in `CREDITS.md`.
- Testability: every domain rule is pure and tested with an injected fixed `Clock`; repositories tested against an in-memory drift DB.
- `v0.x` tags are GitHub pre-releases ("may require reinstall; data may not carry over"); the schema may be fixed freely before `v1.0.0`, after which every change is a drift migration.

## Technical Decisions

- **Layers (functional core / imperative shell):** `lib/domain/**/model` (types) and `domain/**/rules` (pure logic) import no Flutter, drift, Riverpod, or `dart:io`. `lib/data/` holds drift and repositories; `lib/state/` holds Riverpod providers, notifiers, and `commands/`; `lib/ui/` imports only `domain/**/model`, `state/`, Flutter, and l10n, never rules, data, or drift. `test/architecture_test.dart` enforces this.
- **Derived, never stored:** only facts are persisted. Totals (and later HP, XP, streaks) are recomputed from the ledger by pure rules; providers may memoize in memory only.
- **Single writer per table:** `TransactionRepository` (Epic 1 owns the manual-entry paths; import paths belong to Epic 3), `CategoryRepository`, `SettingsRepository` (only mapper of `settings`). UI mutates only via notifier commands. Multi-table writes are one command in `state/commands/` inside a single `db.transaction`; repositories never call each other.
- **Money:** `Money(int amountMinor, String currency)`, never `double`; bundled ISO-4217 table for minor-unit exponents; cross-currency arithmetic and 64-bit overflow throw `DomainError`. `convert` parses the rate as an exact decimal string, rejects ≤ 0, adjusts exponents, rounds half-even. Only the converted `Money` is persisted, never the rate.
- **Time:** timestamps stored as UTC epoch ms; local-time conversion only in `domain/time/rules/`. Period boundaries come from `periodStartDay`, clamped to month length, evaluated in device-local time; on a DST gap the boundary is the first valid local instant. Ranges: `week` (Monday 00:00 local), `period`, `year` (calendar).
- **Counted rule:** one `isCounted(t)` in `domain/ledger/rules/counted.dart`: true iff `status ∈ {auto, manual}`. Every aggregate and the Counted filter use it.
- **Schema (v1, created once in Story 1.4):** exactly eight tables: `transactions`, `categories`, `budgets`, `budget_limits`, `budget_resets`, `sender_rules`, `settings(key TEXT PK, valueJson TEXT)`, `award_unlocks`. Includes UNIQUE `sourceHash`, `slug`, `senderKey`, `awardId`, and a partial unique index (one budget with `endedAt IS NULL` per category). `Transaction.categoryId` is non-null; `createdAt` and `origin` are immutable. Manual entries: `origin = manual`, `status = manual`, `sourceHash = null`, UUID v4 id.
- **AppSettings:** a value object in `domain/settings/model/` with all spine fields, each with a default and a JSON codec; `settingsProvider` exposes `AppSettings`, never raw keys. A new setting means a new field.
- **Errors/validation:** validation lives in domain model constructors; repositories reject invalid models; drift exceptions are rethrown as `DataError`; the UI shows only localized messages.
- **Text:** all user-facing strings go through gen-l10n (`lib/l10n/app_en.arb`), with keys prefixed `ledger*` / `app*`; money via `intl` `NumberFormat.currency`, dates via `DateFormat`.
- **Stack pins:** drift ^2.35.2 / drift_dev ^2.35.1 / drift_flutter ^0.3.1 (no `sqlite3_flutter_libs`), flutter_riverpod ^3.4.3, intl ^0.20.3, uuid ^4.6.0, crypto ^3.0.7, and the others listed in Story 1.1. `pubspec.lock` and generated `*.g.dart` are committed.
- **Build/CI:** GitHub Actions with `FLUTTER_VERSION: 3.47.7`, `pub get --enforce-lockfile`, fixed `PUB_CACHE`. Jobs: analyze, test, a manifest check (`INTERNET`; `READ_SMS` only in flavors opting into `src/sms/`), and a build_runner regenerate-and-diff check. A single flavor, `fdroid` (`default-flavor: fdroid`). Release: `flutter build apk --release --flavor fdroid --split-per-abi --split-debug-info=build/symbols`, `--build-id=none` for native plugins where needed, signing from GitHub Secrets (no keystore in the repo), `versionCode = flutter.versionCode × 10 + abi`, triggered by a `v<semver>` tag.

## UX & Interaction Patterns

- **Visual tokens:** colors for light/dark/AMOLED with exact DESIGN.md hex values, including eight category colors plus eight extra swatches (light ≥ 3:1 on all surfaces); bundled Nunito type scale with tabular figures for money; named spacing/radius/motion constants with no magic numbers; Phosphor icons only (Regular, Fill for active), no emoji.
- **Shell:** a floating glass nav pill (Epic 1 registers only Home and You). Home slots in order: `xpHeader`, `healthCard`, `reviewPrompt`, `totals`, `recent`. Portrait-only and edge-to-edge. Back order: close the sheet, then pop to the tab root, then switch to Home, then exit.
- **Transaction sheet:** Debit default, default currency preselected, date now, focus on amount, no future dates. A "Converted amount" row with an "Enter rate / Enter charged amount" switch appears only when the currency differs from the default. Validation runs on Save, inline, and the sheet stays open.
- **Transaction row:** a category dot, merchant (`headline`), date (`meta`), and a right-aligned signed amount ("−₹450" debit / "+₹2,000" credit). TalkBack reads the direction in words.
- **Delete:** an Undo snackbar lasts 8s (no auto-dismiss under TalkBack) and queued deletes each keep their own Undo. A swipe only reveals a labeled Delete button and never acts on release. A one-time swipe hint is tracked by `swipeHintSeen`.
- **Empty states:** "Nothing counted this period." in totals; "Nothing logged yet. Add one or read your SMS." when the ledger is empty (the SMS action comes in Epic 3). No budget-related empty states and no dead buttons in `v0.1`.
- **Definition of done for every UI story:** motion rules (press feedback 100ms, at most two animating elements, interruptible), friendly-coach voice through l10n, TalkBack labels, `Semantics` on custom widgets, color never the only signal, layouts holding at 200% font scale, focus order with a focus trap in sheets, text contrast ≥ 4.5:1, touch targets ≥ 48dp.

## Cross-Story Dependencies

- 1.1 → 1.2 → 1.3 → 1.4 → 1.5 → 1.6 is the gate. Merging 1.6 opens Lane B: Epic 3's pure-Dart parsing can start.
- 1.7's spike records the exact build flags and hook settings 1.15 must use. If reproducibility fails, raise a correct-course on the architecture rather than shipping a workaround.
- 1.10 relies on 1.3's `convert`, 1.9's categories, and 1.8's default currency. 1.11 and 1.12 build on 1.10's row and sheet. 1.13's `isCounted` is reused by 1.12's Counted filter and by later epics.
- 1.14 uses 1.6's onboarding-step registry; Epic 3 (SMS step, `sender_rules` writes) and Epic 6 (Restore) add steps without editing the onboarding screen or command. Later epics fill Home slots, tabs (Budgets, Inbox, Insights), and You sections through 1.6's registries without editing shell files.
- The v1 schema from 1.4 is shared by both lanes. Pre-release fixes go to `main` as small `data/db`-only PRs. Never hand-merge `*.g.dart`; regenerate it instead.
