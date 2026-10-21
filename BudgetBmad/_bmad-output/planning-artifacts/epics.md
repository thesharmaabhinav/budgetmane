---
status: final
stepsCompleted: [1, 2, 3, 4]
inputDocuments:
  - _bmad-output/specs/spec-budgetmane/SPEC.md
  - _bmad-output/specs/spec-budgetmane/game-catalog.md
  - _bmad-output/planning-artifacts/architecture/architecture-BudgetMane-2026-10-15/ARCHITECTURE-SPINE.md
  - _bmad-output/planning-artifacts/ux-designs/ux-BudgetMane-2026-10-15/DESIGN.md
  - _bmad-output/planning-artifacts/ux-designs/ux-BudgetMane-2026-10-15/EXPERIENCE.md
---

# BudgetMane - Epic Breakdown

## Overview

This document provides the complete epic and story breakdown for BudgetMane, decomposing the requirements from the SPEC (used in place of a PRD), its game catalog companion, the Architecture Spine, and the UX design contract (DESIGN.md + EXPERIENCE.md) into implementable stories.

## Requirements Inventory

### Functional Requirements

**Transactions (CAP-1)**

- FR1: The user can add, edit and delete transactions with a direction (debit or credit), a category, a merchant, an amount in any ISO-4217 currency, and an optional user-entered converted amount (entered as a rate or as the charged amount).
- FR2: An entry with amount ≤ 0, no merchant, or an invalid currency is rejected with a localized message.
- FR3: A valid counted entry updates the health bar of the matching-currency budget for its category immediately.
- FR4: New entries default to the default currency from settings.
- FR5: A transaction counts toward a budget only when its amount or its converted amount is in that budget's currency; otherwise it deals 0 damage and is shown as needing a rate (derived, never stored).

**Bank SMS import (CAP-2)**

- FR6: On builds with SMS capture, the user can import transactions from bank SMS as they arrive, captured from the default SMS app's notifications for chosen senders; the app holds no SMS permission.
- FR7: Default sender rules are seeded for every bank in the registry; the user can view, add and remove senders (Senders screen), and a removed sender rule never comes back.
- FR8: For a fixture set of real debit and credit SMS per covered (verified) bank, each message parses to the correct amount and direction with a confidence value; other Indian banks (regional rural, cooperative, etc.) are handled by generic patterns.
- FR9: Capture starts when notification access is turned on, including bank SMS still on screen; there is no history import (older messages are pasted). Captured messages are imported on app resume, live while the app is open, and on pull-to-refresh.
- FR10: Parses with confidence ≥ 0.9 land as counted (`auto`) only when auto-add is on; all other parses land in review.
- FR11: Capturing the same message again creates no duplicates, and a deleted import never reappears.

**Paste SMS (CAP-3)**

- FR12: On every build, the user can paste an SMS text (with its sender) to create a transaction.
- FR13: A pasted SMS always lands in review, dated at paste time (editable); pasting the same text from the same sender twice creates one row.

**Review queue (CAP-4)**

- FR14: The user can approve, edit or ignore parsed SMS transactions in a review queue.
- FR15: Transactions in review or ignored change no HP, total, insight, XP or streak; approving one changes them on the next render.

**Categories (CAP-5)**

- FR16: Kharcha's eight categories are seeded with stable slugs, colours and icons.
- FR17: The user can add, rename and archive categories; a category referenced by any transaction or budget cannot be hard-deleted.
- FR18: A parsed SMS whose category is unknown or archived lands in `transfers`.

**Budgets and health bars (CAP-6)**

- FR19: The user can give a category a budget in one currency with a limit; a category has at most one active budget, and a budget's category and currency cannot be changed.
- FR20: The budget is shown as a health bar for the current period with HP = max HP − net counted spend (debits − credits) in the period; HP can go negative.
- FR21: A changed limit applies from now on; past periods keep their old limit.
- FR22: A manual reset starts a new period immediately; reset cannot be back-dated.
- FR23: Ending (deleting) a budget removes its bar but keeps its history and earned XP; moving a budget to another category means ending it and creating a new one.

**Penalty carry (CAP-7)**

- FR24: The user can opt a budget into penalty carry; with carry on, next period's max HP = limit − last period's debt, floored at 0.
- FR25: A surplus never adds HP; a reset clears the carried penalty; correcting a past transaction updates the carried amount.

**Game layer (CAP-8, game-catalog.md)**

- FR26: The user earns XP from the catalog sources: day logged (10/local date), day under budget (⌊10 × share⌋/date), period close (⌊100 × share⌋/boundary), and clean sweep (50/boundary when ≥ 2 eligible budgets all survived).
- FR27: The user's level follows the curve total XP for level n = 50 × n × (n − 1), starting at level 1 with no cap.
- FR28: The user has a per-budget period streak (consecutive survived periods) and a global logging streak (consecutive days with a created transaction).
- FR29: The user unlocks the 18 catalog awards (`first-log`, `first-budget`, `first-sms`, `log-streak-7/30/100/365`, `survivor`, `period-streak-3/6/12`, `untouched`, `comeback`, `full-house`, `level-5/10/20/30`) when their conditions hold.
- FR30: Each award unlock shows a celebration once and a "new" badge until seen; an unlocked award stays unlocked.
- FR31: Editing or deleting a transaction recomputes XP and level, which may drop; resets, back-dating, creating new budgets and add-then-delete earn nothing; a closed period is judged only on transactions created within 3 days of its end.

**Totals and insights (CAP-9)**

- FR32: The user sees spending totals and insights with debits and credits shown separately, per currency, for week (Monday start), budget period ("Month") and calendar year, including a per-category breakdown; currencies are never summed together.
- FR32a: The user can browse the full ledger (All transactions) filtered by status (counted / review / ignored) and searched by merchant.
- FR33: The user sees one overall health figure = mean health ratio of active budgets.

**Backup and restore (CAP-10)**

- FR34: The user can export all data to a single zip file that can be shared via the share sheet or saved through the file picker.
- FR35: The user can restore a backup (from the Backup screen or from onboarding's first screen); restore replaces all data (never merges), refuses a backup from a newer schema, and on a fresh install reproduces identical bars, XP, streaks and awards.
- FR35a: The Backup screen always shows a non-blocking notice that backups are unencrypted before export (resolves SPEC open question).

**Onboarding and settings (CAP-11)**

- FR36: The user completes onboarding, setting period start day, default currency, auto-add, SMS capture (notification access, Android 13+ "Allow restricted settings" guidance, and paste fallback) and theme.
- FR37: The user can later change period start day (1–31, clamped to month length), default currency, auto-add, SMS capture and theme in settings.
- FR38: Changing the period start day re-derives every bar and game stat from history.

### NonFunctional Requirements

- NFR1 (Privacy / no network): No network, ever. Release builds declare no `INTERNET` permission; no FX lookups, telemetry, crash reporting, or runtime-fetched fonts/assets. CI enforces this.
- NFR2 (Data privacy): Spending data never leaves the device except through a user-initiated backup export. The database relies on Android device encryption at rest; no app-level database encryption.
- NFR3 (Platform): Android only, built with Flutter (pinned 3.47.7); minSdk 24, targetSdk 36.
- NFR4 (Distribution): v1 ships only through F-Droid (reproducible builds) and GitHub Releases APKs, both with SMS capture through notification access; no build declares an SMS permission. Paste SMS works in every build.
- NFR5 (Market): India is the primary market; the parser targets Indian bank SMS formats ("every Indian bank" = all RBI scheduled commercial banks, plus regional rural and cooperative banks via generic patterns); default currency is INR.
- NFR6 (Correctness – money): Money is integer minor units plus an ISO-4217 code; never a double; amounts in different currencies are never combined.
- NFR7 (Correctness – derived state): The ledger is the single source of truth. HP, max HP, carry, totals, XP, level and streaks are always derived and never persisted.
- NFR8 (Game fairness): Game rules read only health ratios, counts and dates, never absolute money, so balance does not depend on currency.
- NFR9 (Localization): All user-facing text goes through localization (gen-l10n); English ships at launch; money and dates formatted via `intl`.
- NFR10 (Licensing): GPLv3. GymMane art (CC BY-SA 4.0) and Kharcha code (MIT) attributed in `CREDITS.md`; reused GymMane code keeps its headers.
- NFR11 (Testability): Every domain rule is a pure, deterministic function with unit tests using an injected fixed `Clock`; repositories are tested against an in-memory drift database.
- NFR12 (Logging): `debugPrint` in debug builds only; no log files and no remote logging.
- NFR13 (Responsiveness): Ledger changes are reflected in bars, totals and game stats immediately / on the next render (driven by drift watch streams).

### Additional Requirements

**Starter / bootstrap (affects Epic 1 Story 1)**

- ⚠️ Starter template: replace the current `dart create` console template with `flutter create --platforms=android --org <org>` before the first story. Set up the folder layout `lib/{domain,data,state,ui,l10n}`, `android/app/src/sms/` (renamed `src/notify/` by Story 3.8), `android/app/src/fdroid/`, `.github/workflows/`, `test/`.
- Pin the stack: Flutter 3.47.7 (Dart `sdk: ^3.13.0`), drift ^2.35.2 / drift_dev ^2.35.1 / drift_flutter ^0.3.1 (no `sqlite3_flutter_libs`), build_runner ^2.16.1, flutter_riverpod ^3.4.3, intl ^0.20.3, archive ^4.5.2, path_provider ^2.1.6, file_picker ^13.1.0, share_plus ^13.3.1, uuid ^4.6.0, crypto ^3.0.7.
- gen-l10n set up with `lib/l10n/app_en.arb`; no string literals in `ui/`.
- `CREDITS.md` and GPLv3 license in place.

**Architecture enforcement**

- AD-1: Layer boundaries (functional core / imperative shell). `domain/` imports no Flutter, drift, Riverpod or `dart:io`; `ui/` imports only `domain/**/model/`. `test/architecture_test.dart` enforces it by scanning imports.
- AD-3: Single writer per table. Repository ownership: `TransactionRepository` (transactions), `CategoryRepository` (categories), `BudgetRepository` (budgets, budget_limits, budget_resets), `SenderRepository` (sender_rules), `SettingsRepository` (settings), `AwardRepository` (award_unlocks), `BackupService` (whole-DB export/import). Multi-table writes go through one command in `state/commands/` inside a single `db.transaction` (e.g. onboarding = settings + sender_rules). Repositories never call each other.
- AD-12: Every schema change is a drift migration via `dart run drift_dev make-migrations` (step migration, committed schema snapshot, generated migration test). Generated `*.g.dart` files are committed.

**Domain model and rules**

- AD-4: `Money(int amountMinor, String currency)`; cross-currency arithmetic throws; `needsRate` derived on read.
- AD-5: Single `isCounted(t)` predicate (`status ∈ {auto, manual}`) in `domain/ledger/rules/counted.dart`; named ranges in `domain/time/rules/ranges.dart`; `netSpend` floored at 0; `overallHealth(snapshot)`.
- AD-6: `Budget{id, categoryId, currency, carryPenalty, startedAt, endedAt?}` with a partial unique index (one active per category); `BudgetLimit` insert-only versions (`effectiveFrom = now`); `BudgetReset(budgetId, at = now)`; period boundaries from `periodStartDay` in device-local time; timestamps stored as UTC epoch ms.
- AD-7: Recursive `maxHp` with carry (stops at `startedAt` and reset-started periods); single `hpRatio` in `domain/budget/rules/hp_ratio.dart` (clamp −1..1; maxHp == 0 → −1 if hp < 0 else 0).
- AD-8: Game terms defined once in `domain/game/rules/terms.dart` (survived period, day under budget, day logged, periodStreak, logStreak, window, eligible budget, isImported, XP dating, 3-day grace). `Transaction.createdAt`, `origin` (`manual | sms | paste`) and `capturedAt` (`receivedAtMs` for `sms`, else null; Story 3.0) immutable. Game time = `capturedAt ?? createdAt`; a period is judged only once `now ≥ end + 3 days` (pending until then) and only on transactions whose game time is before then. Versioned `domain/game/model/catalog.dart`; `test/domain/game/catalog_test.dart` asserts every id and number in `game-catalog.md`; a test asserts no reset, end or new budget ever increases total XP.
- AD-8: `gameSnapshotProvider` is the only snapshot, fed by drift watch streams plus a clock tick at local midnight and at every period boundary. `AwardEvaluator` is the single listener; it inserts `AwardUnlock(awardId UNIQUE, unlockedAt, seenAt?)`; only `AwardRepository` writes `seenAt`.
- `AppSettings` value object (`periodStartDay`, `defaultCurrency`=INR, `autoAdd`, `readSms`, `notificationAccessAsked` (Story 3.8; replaces `lastScanAt`), `onboardingDone`, theme, `swipeHintSeen` (Story 1.11), `awardsShelfOpenedAt` (Story 4.6)) stored as `settings(key TEXT PK, valueJson TEXT)`; only `SettingsRepository` maps it; `settingsProvider` exposes `AppSettings`.
- Entity names and IDs: `Transaction`, `Category`, `Budget`, `BudgetLimit`, `BudgetReset`, `SenderRule`, `AwardUnlock`; UUID v4 ids; `Category.slug` UNIQUE; Kharcha field names kept (`direction`, `status`, `sourceHash`, `rawBody`).
- Validation in domain model constructors; repositories reject invalid models. Errors: typed `DomainError`, drift exceptions rethrown as `DataError`, UI shows localized messages.
- Injected `Clock` (`domain/time/model/clock.dart`); local-time conversion only in `domain/time/rules/`.

**SMS ingestion pipeline (AD-9)**

- `normalizeSender` in `domain/parsing/rules/sender.dart` (trim, uppercase, strip `^[A-Z]{2}-` and `-[PSTG]$`; valid key `^[A-Z0-9-]{3,25}$`); invalid keys ignored; `-P` promotional headers dropped in Dart.
- Shared normalisation vector `test/fixtures/sender_normalisation.yaml` run by both a Dart test and a Kotlin JVM test in CI.
- Kotlin `BankSmsListener` (`NotificationListenerService`) in `android/app/src/notify/kotlin/`: default SMS app only (`<queries>` `SENDTO smsto`), exact match of the Kotlin `normalizeSender` port against a persisted `senderKey` mirror (pushed only by `smsSenderMirrorProvider`, from loaded data only; replacing it never deletes pending); first-seen `receivedAtMs` reused on re-posts, 500-entry seen-set; raw `{address, body, receivedAtMs}` into one locked process-wide `PendingStore` (max 2000, `noBackupFilesDir`, `epoch` + monotonic ids); `SmsChannel` (`budgetmane/sms`) `fetchPending(afterId, limit)` / `ack(epoch, ids)` / `ackDropped` / `clearPending` (only from turning `readSms` off) / `setSenderKeys` / `recoverListener` (component toggle) / `status` / `openAccessSettings` / `openAppDetails`, EventChannel `budgetmane/sms_events`; no parsing.
- `parseSms(senderKey, body, registry)` pure function ported from Kharcha `parser.ts`; bank rows first then generic patterns; returns `ParsedSms` with category slug and confidence; `autoAddThreshold = 0.9`; `FormatRow` defined once.
- Bank registry `domain/parsing/model/banks.dart` (`bankId`, name, senderKeys, `coverage: verified | generic`, format rows). Every `verified` bank has debit and credit fixtures in `test/fixtures/sms/<bankId>.yaml` (both `-T` and `-S` headers where used); test fails for a verified bank without them.
- `SenderRule{senderKey UNIQUE, bankId?, origin: registry | user, disabledAt?}`; pure `reconcileSenderRules`; `SenderRepository.applyRegistry()` runs at app start, in onboarding, and after backup import. Registry changes never ship as drift migrations.
- `SmsImportNotifier.drain()` is the only importer: single-flight with rerun, pages while `more`, acks processed messages only; drops `-P`, invalid and inactive senders (the drain is the authority); failed only on `DataError` (retried); a zero-processed page ends the drain; guard re-checked per page; triggers are app start, resume, live tick, pull-to-refresh, onboarding commit and restore end.
- `TransactionRepository.importSms` idempotent on UNIQUE `sourceHash` (captured: `sha256("sms\n" + senderKey + "\n" + normalizeBody(body) + "\n" + receivedAtMs)` with `capturedAt = min(receivedAtMs, createdAt)`; paste: `sha256("paste\n" + trimmedUppercasedRawSender + "\n" + normalizeBody(body))`; `normalizeBody` trims, normalises line endings and collapses whitespace); stores `rawBody`, raw `sender`, `senderKey`. Rows with `sourceHash` are never hard-deleted (delete → `ignored` tombstone). Approve → `status = manual`. Content match (`senderKey` + normalized body) only for a paste, and a captured message vs an unclaimed paste row; a match claims the row (takes over its `sourceHash` and sets `capturedAt` when null), so one row absorbs one message.
- Flavors: listener and channel in shared `src/notify/` source set; v1 declares only the `fdroid` flavor (opts in); no flavor declares an SMS permission. `smsCaptureAvailableProvider` (`unavailable` with reason `noNotifyFlavor | lowRamLegacy | noDefaultSmsApp`, `available`, `off`) from `classifySmsCapture(flavorHasNotify, status)`, with `flavorHasNotify` = `BuildConfig.HAS_NOTIFY` via the `budgetmane/platform` channel; restricted-settings guidance shown on API ≥ 33 after one Settings visit left it off.

**Backup (AD-11)**

- Export `budgetmane-backup-<yyyyMMdd-HHmmss>.zip` (device-local time; `exportedAt` UTC) with `manifest.json {format: 1, schemaVersion, appVersion, exportedAt}` and `budgetmane.sqlite` made via `VACUUM INTO`. Unencrypted.
- Import (AD-11 steps 1–9): set `restoringProvider`, hold the drain lock, pause `AwardEvaluator` → `VACUUM INTO` tmp + fsync + rename copy, then marker → close DB → delete WAL/SHM/journal, atomic swap → open and migrate → reconcile `readSms` from the step-1 capture state, reset `notificationAccessAsked`, `applyRegistry()` (no channel call) → invalidate DB provider and dependents (mirror re-pushes) → resume evaluator (runs once) → delete marker then copy, release lock, clear flag, `drain()`. Rollback split by step range; `recoverOnLaunch` restores only a copy passing `integrity_check`. Port GymMane's backup code to newer file_picker / share_plus APIs rather than copying.

**CI, signing, release (AD-10, AD-13)**

- GitHub Actions modelled on GymMane's `build-apk.yml`: pinned `FLUTTER_VERSION`, `pub get --enforce-lockfile`, fixed `PUB_CACHE`, `--split-debug-info`, `--split-per-abi`.
- Jobs: analyze; test (architecture test, drift migration tests, bank fixture and shared-vector tests, Kotlin JVM test); build every declared flavor; manifest checks (fail on `INTERNET` or any SMS permission in any release manifest, a notification-listener service in a flavor not opted into `src/notify/`, missing `allowBackup=false`/`dataExtractionRules`/`fullBackupContent` excludes, or a notify flavor without the `SENDTO smsto` `<queries>`); regenerate `*.g.dart` and fail on diff. CI runs on demand; the local gate is analyze + test, plus Kotlin JVM tests and an `fdroid` release build for stories touching `android/`.
- Build: `flutter build apk --release --flavor fdroid --split-per-abi --split-debug-info=build/symbols`, `default-flavor: fdroid`; F-Droid recipe matches `app-<abi>-fdroid-release.apk`; `--build-id=none` for native plugins where needed.
- Signing from GitHub Secrets; no keystores or `key.properties` committed; one `applicationId` and one key.
- Versioning `versionCode = flutter.versionCode × 10 + abi`; release triggered by a `v<semver>` tag. Fastlane metadata follows GymMane's layout.

**UI conventions**

- GymMane-derived screens, widgets (`health_bar`, `xp_bar`, `award_medal`) and theme in `ui/theme/`, using the SDK Material library of the pinned Flutter. Detailed UI requirements are in UX Design Requirements below.
- Category colours and icons live with the seed and in `ui/theme`.
- Health-bar UI uses the shared `hpRatio` (including negative/debt HP rendering).

**Open questions carried from SPEC**

- ~~Who supplies the per-bank sample SMS fixture set?~~ Resolved: Shiva will supply bank SMS samples later. Parser/registry stories must work with `generic` coverage until samples arrive; promoting a bank to `verified` (with fixtures) is additive data work.
- ~~Should export show an in-app warning?~~ Resolved by EXPERIENCE.md: a non-blocking one-line notice on the Backup screen (FR35a).

### UX Design Requirements

Source: DESIGN.md (visual identity, tokens) and EXPERIENCE.md (IA, behavior, states, accessibility). Where these overlap the spine on a rule, the spine decides. Mockups in `mockups/` are references; the documents win on conflict.

**Design tokens and theme**

- UX-DR1: Implement the color token set in `ui/theme/` for three modes (light, dark, amoled): surfaces and ink (`page-bg`, `surface-base`, `surface-raised`, `surface-raised-2`, `border`, `nav-bg`, `ink-primary/secondary/tertiary`, `muted-fill`); brand (`ember`/`on-ember`, `accent`, `brass`); health (`hp-healthy`, `hp-low`, `hp-debt`, `hp-trail`, `info`); money (`debit`, `debit-soft`, `credit`, `credit-soft`, `review`, `review-soft`, `on-review`); the eight category colors with light (darkened to ≥ 3:1) and dark values; plus eight extra swatches for user-added categories, each with light (≥ 3:1 on every light surface) and dark values. Exact hex values per DESIGN.md frontmatter.
- UX-DR2: Theme follows the system by default; light, dark and AMOLED are selectable in Settings.
- UX-DR3: Typography tokens with bundled Nunito: `display` 34/800, `title` 22/800, `headline` 17/700, `body` 16/400, `meta` 13/500, `label-caps` 12/700 +1.2 tracking, `money-hero` 28/800, `money-row` 16/700, `nav-label` 12/700; GymMane `d`/`f`/`s` helpers; all money uses tabular figures; sizes scale with Android font scale.
- UX-DR4: Spacing scale 4/8/12/16/20/24/32; screen margin 20px; scrolling content reserves `nav-clearance` 96px + gesture inset (or `fab-clearance` 168px on FAB screens); touch targets ≥ 48dp with ≥ 8dp separation; radii xs 3 / sm 12 / md 16 / lg 20 / xl 28 / full.
- UX-DR5: Elevation by tonal layering and glass (blurred scrim on sheets/dialogs, edge blur on nav pill and top edge); no hierarchy shadows except `emberShadow` under the FAB and celebrating medal.
- UX-DR6: Icons are bundled Phosphor only (Regular; Fill only for active/selected), sizes 20/24/32dp; emoji never used as icons.

**Components**

- UX-DR7: Health bar widget: category icon + name, 14px pill bar on `muted-fill` track, `HP / max HP` label in `money-row`; fill width `max(hpRatio, 0)` colored by band (≥ 0.4 healthy, 0–0.4 low, < 0 debt) from the shared `hpRatio`; debt rendering (track tinted `hp-debt` low opacity, red segment grows from left ∝ |hpRatio| capped at full, label "−₹X debt"); hatched ghost segment at right showing HP lost to carry; HP increases animate 600ms ease-out with no number or shake; max-HP-0 state shows empty bar with "Carried debt covers this whole month."; tap opens Budget detail.
- UX-DR8: Damage animation on every HP decrease: fill snaps to new HP (120ms) while the label rolls; `hp-trail` holds old width 300ms then drains 600ms ease-out; floating "−₹" number in `debit` rises/fades ~1.2s; bar flashes `hp-debt` 35% for 200ms; card shakes 220ms (5px, decaying); medium haptic (heavy when crossing below 0); band changes only after trail finishes. Triggers: counted debit lands (manual, auto SMS, Approve), debit edited up, credit deleted/reduced, recategorized into budget. Combo: multiple hits on one bar play 250ms apart, trail drains once, hits beyond 5 merged into the 5th. Multiple bars: top-to-bottom 400ms apart. Off-screen hits play when scrolled into view (same session); cold start renders without animation. Limit/carry shrinks play only the trail drain. Interruptible: a new hit retargets from current position; input never blocked.
- UX-DR9: XP bar + level badge header: ember circle with level number, 6px copper XP bar, "1,240 / 1,500 XP" in `meta`; XP gain animates 400ms; level-up pulses the badge 900ms then any `level-*` celebration follows; XP drop animates down silently. Visible on Home header and You.
- UX-DR10: Budget card: `surface-raised`, `rounded.xl`, padding 20; health bar, period label ("12 days left"), period-streak flame (Phosphor `Fire`) with count when ≥ 1, carry icon when carry is on.
- UX-DR11: Status chip ("Survived" / "Debt") for past-period lists: `ink-primary` text on `surface-raised-2` with a leading Phosphor glyph (`CheckCircle` hp-healthy / `WarningCircle` hp-debt).
- UX-DR12: Transaction row: category dot, merchant in `headline`, date + source glyph (SMS/paste) in `meta`, right-aligned amount in `money-row` ("−₹450" in `debit`, "+₹2,000" in `credit`); `review-chip` for review rows; "Needs rate" in `review` for rows needing a rate.
- UX-DR13: Review card (Inbox): parsed merchant, amount, category with confidence hint; raw SMS in a monospace `surface-raised-2` block; Approve (`button-primary`) beside Edit and Ignore (`button-secondary`), all ≥ 48dp.
- UX-DR14: Award medal: GymMane art with brass rim; locked = desaturated silhouette; unseen unlock = copper "NEW" dot.
- UX-DR15: Award celebration overlay and queue: full-screen scaling medal, confetti, title and unlock condition; unseen unlocks play one at a time (first 4s after trigger, then ~6s apart), each tap-dismissible; never interrupts an open sheet (waits for close); heavy haptic on unlock.
- UX-DR16: Nav pill: floating glass pill, five tabs (Home · Budgets · Inbox · Insights · You), Phosphor icons with `nav-label` text; active = filled icon in `ember`, inactive = regular in `ink-secondary`; Inbox `nav-badge` count (`on-review` on `review`) when items wait.
- UX-DR17: Buttons, FAB and sheets: `button-primary` (ember, 52px, full pill), `button-secondary` (`surface-raised-2`, 48dp), `fab-add` (ember, full); sheets on `surface-raised`, `rounded.xl`, blurred glass scrim, stacking at most one level deep; enter 300ms decelerate / exit 200ms accelerate.

**Screens and flows**

- UX-DR18: Onboarding: first screen offers "Restore a backup" (skips setup); then period start day, default currency, SMS capture (opens notification access; Android 13+ "Allow restricted settings" step-by-step guidance with "Open app settings"; paste fallback; never blocks), auto-add, theme; then imports bank SMS still on screen and shows the result ("3 added · 1 to review") when non-empty.
- UX-DR19: Home: header (level badge, XP bar, day streak); health card with overall health % (colored by band) and active health bars; review prompt card ("3 messages need a look. Review ›") when queue non-empty; this period's debit and credit totals per currency; recent transactions with "See all"; FAB to add a transaction; pull to refresh imports captured SMS.
- UX-DR20: Transaction sheet: Debit/Credit toggle (Debit default), amount, currency (default preselected), merchant, category, date; "Converted amount" row with "Enter rate / Enter charged amount" switch appears when currency ≠ default; inline localized validation on Save (sheet stays open); shows raw SMS for imported rows; Delete on manual row removes with Undo snackbar; Delete on imported row sets ignored with "Ignored. It won't come back."; Save on a review row also approves.
- UX-DR21: All transactions screen: full ledger, status filter (counted / review / ignored), merchant search; reached from Home "See all" and Insights category drill-down.
- UX-DR22: Budgets tab: every active budget as a card plus "New budget".
- UX-DR23: Budget detail: HP in `money-hero`, period dates, streak, carried amount ("₹1,200 carried from September.") when carry applies, carry toggle with inline consequence ("Overspending shrinks next month's bar."), past periods list (limit, spend, survived status chip), "Not counted yet" list of needs-rate rows; "Edit limit" in app bar; Reset and End budget buttons at bottom with confirmations: Edit limit "Applies from now on. Past months keep their old limit.", Reset "Starts a fresh bar now. Earns no XP and breaks this budget's streak.", End "Removes the bar. History and XP stay."; never offers a date for reset.
- UX-DR24: Budget sheet (New budget / Edit limit): category picker limited to categories without an active budget, currency (locked after creation), limit, carry toggle.
- UX-DR25: Inbox: review queue; "Paste SMS" as secondary button in the app bar (Approve is the only primary action); pull to refresh imports captured SMS; linear progress under app bar while importing (past 300ms); result snackbar "4 added · 2 to review" when non-empty, "Nothing new" on an empty pull-to-refresh; Ignore shows Undo snackbar; ignored rows stay findable under All transactions → Ignored; Edit opens Transaction sheet.
- UX-DR26: Paste SMS sheet: sender and message fields, prefilled from clipboard when it holds text; reachable from Inbox and onboarding fallback.
- UX-DR27: Insights: Week / Month / Year switch ("Month" = budget period with real-date subtitle, e.g. "15 Oct – 14 Nov"); debit and credit totals per currency; category breakdown as horizontal bar charts (separate for debits and credits, one per currency), each bar directly labeled with category name and amount, no detached legend; one-line summary ("Food is your biggest spend this month, ₹4,850"); list alternative for TalkBack; overall health; empty state instead of empty axes; category tap drills into All transactions.
- UX-DR28: You screen: level, total XP, log streak, awards shelf, links to Categories, Senders, Settings, Backup and About.
- UX-DR29: Awards screen/shelf: every award (locked shows condition, unlocked shows date); opening the shelf marks every visible "NEW" badge as seen.
- UX-DR30: Categories screen (add, rename, archive, color swatch picker); Senders screen (seeded and user-added senders, add/remove); Settings screen (period start day, default currency, auto-add, SMS capture, theme).
- UX-DR31: Backup screen: always-visible one-line notice "Backups aren't encrypted. Anyone with the file can read your spending."; Export offers Share or Save to device then snackbar with file name; Restore picks a file → blocking replace-all confirmation ("Restoring replaces everything on this phone.") → full-screen non-dismissible "Restoring…" → Home; newer backup refused with "This backup is from a newer BudgetMane. Update the app first."
- UX-DR32: About screen: version, GPLv3 license, credits for GymMane art and Kharcha code.

**State patterns**

- UX-DR33: Empty and status states: no budgets (Home hero "Give a category a health bar." + New budget; totals/recent still show); no transactions (Home, Insights: "Nothing logged yet. Add one, or let your bank SMS land here." with Add, plus "Turn on SMS capture" when off); review empty (Inbox "All clear." with Paste SMS); import in progress (linear progress, bars animate as rows land); SMS capture off/unavailable (card offering Paste SMS, plus "Turn on SMS capture" when off); SMS capture restricted (onboarding/Inbox/Settings guidance + paste fallback); debt HP (debt rendering, "−₹X debt", flame goes out at close); needs rate (chip + "Not counted yet" list); period boundary passing while open (bars re-render, period-close XP and unlocks via celebration queue); validation error inline; restore in progress full-screen non-dismissible.

**Interaction primitives**

- UX-DR34: Swipe on transaction row reveals Delete/Ignore; swipe on review card reveals Approve/Ignore; a swipe only reveals labeled buttons and never completes an action on release; every swipe action has a visible control equivalent; first swipeable list shows a one-time hint.
- UX-DR35: Haptics: light on Approve, medium on each damage hit, heavy on a hit taking HP below 0 and on award unlock; damage tick replaces band-change tick.
- UX-DR36: Motion rules: press feedback 100ms (Material ripple within 100ms); at most two elements animate at once per screen (a damage hit counts as one); every animation interruptible; input never blocked; Save disabled while its work runs.
- UX-DR37: Snackbars stay 4s; with Undo 8s; no auto-dismiss while TalkBack is on.
- UX-DR38: Voice and tone: friendly coach copy via gen-l10n (e.g. "Food took ₹450 damage.", "3 messages need a look.", "Needs a rate to count toward your INR budget."); game words for game things, plain words for money; no moralizing or shame language, no red "over budget" alarms.
- UX-DR39: Platform: portrait phone only; back gesture closes sheets first, then pops to tab root, then exits from Home; edge-to-edge with the nav pill above the gesture area; no notifications.

**Accessibility**

- UX-DR40: TalkBack labels: health bar "Food budget, ₹3,200 of ₹8,000 left, 40 percent, low" / "₹1,200 in debt"; transaction rows read direction in words ("spent ₹450 at Swiggy"); review rows announce "needs review"; Inbox badge "Inbox, 3 messages need review".
- UX-DR41: Live announcements: health bar announces new value only after a user-initiated change (silent for captured-SMS imports); a non-empty import result announced once as a sentence; award celebration announces "Award unlocked: <name>", moves focus to dismiss, and restores focus after.
- UX-DR42: Custom widgets (health bar, XP bar, medal, nav pill) wrapped in `Semantics` with label, value and role; no `GestureDetector` without semantics.
- UX-DR43: Color is never the only signal: −/+ signs on amounts, text band labels in detail views, text chips for review.
- UX-DR44: Font scale via `MediaQuery.textScalerOf`; layouts hold at 200%; health-bar labels wrap below the bar instead of truncating.
- UX-DR45: Reduce motion ("Remove animations" on): bars jump to new value; damage hit shows static "−₹" number 1.5s with no trail/flash/shake/combo spacing (combined total), haptic still fires; confetti skipped, medal static, celebration shown as a plain dialog.
- UX-DR46: Focus order follows reading order; sheets trap focus while open.
- UX-DR47: Contrast rules: every text pair ≥ 4.5:1; `ink-tertiary` used only for disabled/decorative text; borders decorative only (control boundaries never rely on a border alone); category text never relies on category colors; status chips never use colored text on same-color tint.

### FR Coverage Map

- FR1: Epic 1 - Add, edit, delete transactions (direction, category, merchant, any currency, converted amount)
- FR2: Epic 1 - Entry validation with localized messages
- FR3: Epic 2 - Counted entry updates the matching-currency health bar immediately
- FR4: Epic 1 - New entries default to the default currency
- FR5: Epic 2 - Currency matching for budgets; needs-rate rows deal 0 damage
- FR6: Epic 3 - SMS capture via notification listener from chosen senders
- FR7: Epic 3 - Seeded sender rules; Senders screen add/remove; removed never returns
- FR8: Epic 3 - Parser: amount, direction, confidence; verified fixtures + generic patterns
- FR9: Epic 3 - Capture from grant time, import triggers
- FR10: Epic 3 - Auto-add at confidence ≥ 0.9, else review
- FR11: Epic 3 - No duplicates on re-capture; deleted imports never reappear
- FR12: Epic 3 - Paste SMS on every build
- FR13: Epic 3 - Pasted SMS lands in review, dated at paste time; deduped
- FR14: Epic 3 - Review queue: approve, edit, ignore
- FR15: Epic 3 - Review/ignored rows affect nothing; approve updates on next render
- FR16: Epic 1 - Seed Kharcha's eight categories
- FR17: Epic 1 - Add, rename, archive categories; no hard-delete when referenced
- FR18: Epic 3 - Unknown/archived parsed category falls back to `transfers`
- FR19: Epic 2 - Create budget (one currency, one active per category, immutable category/currency)
- FR20: Epic 2 - Health bar HP = max HP − net counted spend; may go negative
- FR21: Epic 2 - Limit changes apply from now on (versioned limits)
- FR22: Epic 2 - Manual reset, no back-dating
- FR23: Epic 2 - End budget keeps history and XP; move = end + new
- FR24: Epic 2 - Penalty carry opt-in; max HP shrinks by last debt
- FR25: Epic 2 - Surplus never adds; reset clears carry; corrections update carry
- FR26: Epic 4 - XP sources per catalog
- FR27: Epic 4 - Level curve
- FR28: Epic 2 (survived period, 3-day grace, `periodStreak`) + Epic 4 (`logStreak`)
- FR29: Epic 4 - 18 catalog awards
- FR30: Epic 4 - Celebration once and "NEW" badge; sticky unlocks
- FR31: Epic 4 - XP recomputed on corrections; anti-farming; 3-day grace
- FR32: Epic 5 - Insights: Week/Month/Year totals per currency, debit/credit separate, category breakdown
- FR32a: Epic 1 - All transactions with status filter and merchant search
- FR33: Epic 2 - Overall health figure
- FR34: Epic 6 - Export single zip (share or save)
- FR35: Epic 6 - Restore replace-all (Backup screen and onboarding), refuse newer schema
- FR35a: Epic 6 - Non-blocking "backups aren't encrypted" notice
- FR36: Epic 1 (core onboarding: period start day, default currency, theme) + Epic 3 (SMS capture step, auto-add, restricted-settings guidance, paste fallback, first import)
- FR37: Epic 1 (period start day, default currency, theme) + Epic 3 (auto-add, SMS capture)
- FR38: Epic 2 - Changing period start day re-derives every bar (and later every game stat, Epic 4)

### UX-DR Coverage Map

| Epic | UX-DRs |
| --- | --- |
| Epic 1 | 1–6, 12, 16 (shell), 17, 18 (core steps), 19 (Home shell, totals, recent, FAB), 20, 21, 28 (You shell), 30 (Categories, Settings), 33 (no transactions, validation), 34 (transaction-row swipe), 36–39 |
| Epic 2 | 7, 8, 10, 11, 22–24, 33 (no budgets, debt, needs rate, max HP 0, boundary re-render), 35 (damage haptics), 40–41 (health bar), 45 (bars) |
| Epic 3 | 13, 16 (Inbox badge), 18 (SMS step, restricted settings), 25, 26, 30 (Senders), 33 (review empty, importing, SMS capture off/restricted/unavailable), 34 (review swipe), 35 (Approve), 40–41 (review rows, badge, import announcement) |
| Epic 4 | 9, 14, 15, 28 (level, awards), 29, 35 (unlock), 41 (award announcement), 45 (celebration) |
| Epic 5 | 27 |
| Epic 6 | 18 (restore option), 31, 32, 33 (restore in progress) |
| **Definition of done for every UI story** | 36, 38, 40, 42, 43, 44, 46, 47: l10n copy and voice, TalkBack labels, `Semantics`, colour never the only signal, 200% font scale, focus order, contrast |

## Epic List

### Epic 1: Log my spending (installable offline ledger)
📄 Stories: [epics/epic-1-log-my-spending.md](epics/epic-1-log-my-spending.md)
The user installs BudgetMane (a signed release APK), completes basic onboarding, and adds, edits and deletes transactions in any currency (with converted amounts), manages categories, browses and searches the full ledger, and sees this period's debit and credit totals per currency on Home.
**FRs covered:** FR1, FR2, FR4, FR16, FR17, FR32 (Home totals portion), FR32a, FR36 (core), FR37 (core)
**Structure:** a minimal foundation gate comes first and ends at the **🚦 Lanes-open milestone**: `flutter create` bootstrap (Story 1); CI basics (analyze, test, architecture-boundary test, no-`INTERNET` manifest check, `*.g.dart` diff check); `Money` and time/range rules with injected `Clock`; the **complete v1 drift schema** (all 8 spine tables and every `Transaction` column: `origin`, `status`, `sourceHash`, `rawBody`, `sender`, `senderKey`, `createdAt`, `converted`) verified by a **schema checklist** against the spine (every entity, every `AppSettings` field, the partial unique index on active budgets, UNIQUE on `sourceHash`, `senderKey`, `awardId`, `Category.slug`); theme tokens, Nunito, Phosphor; nav-pill shell with four extension points: a **tab registry** (each tab may supply an optional badge-count stream, used by Inbox), **Home section slots** named in UX order (`xpHeader`, `healthCard`, `reviewPrompt`, `totals`, `recent`, each empty by default), **You sections**, and **onboarding steps** (the AD-3 onboarding command runs every registered step's writes inside one `db.transaction`, so later epics add steps instead of editing the command). After the gate (Lane A), in order: an **F-Droid reproducibility spike** (release APK with drift and native SQLite compiled from source, no prebuilt download; two rebuilds compared byte-for-byte; a failure is raised as a correct-course on the spine, not patched quietly); the ledger features (categories, transactions, All transactions, onboarding, settings, Home totals); and the **signed release workflow** (GitHub Secrets, `v<semver>` tags, `--split-per-abi`, `--build-id=none`, reproducibility check informed by the spike). Pre-v1 tags are `v0.x` GitHub **pre-releases** noting "may require reinstall"; every schema change is an AD-12 drift migration, including during `v0.x`. Epic 1 registers the Home and You tabs only, and builds no budget-related empty states (no dead buttons in `v0.1`).

### Epic 2: Budgets as health bars
📄 Stories: [epics/epic-2-budgets-as-health-bars.md](epics/epic-2-budgets-as-health-bars.md)
The user gives a category a budget and watches it take damage: health bar with debt rendering and the damage animation, versioned limits, reset, end, penalty carry, Budget detail with past periods, overall health on Home, and period-start-day changes that re-derive everything.
**FRs covered:** FR3, FR5, FR19, FR20, FR21, FR22, FR23, FR24, FR25, FR28 (period terms), FR31 (grace), FR33, FR38
**Ownership:** owns `BudgetRepository` and **`gameSnapshotProvider`** (the single snapshot type, drift watch streams, and the clock tick at local midnight and every period boundary). The snapshot story defines the **full AD-8 `GameSnapshot`** (counted transactions with `createdAt`, `origin`, `status`; active and ended budgets; periods; resets; limits; settings; `now`), with a test that every field is populated even where Epic 2 doesn't read it. Registers the Budgets tab and the Home `healthCard` slot, including the "no budgets" hero ("Give a category a health bar.").
**Period terms:** Epic 2 creates `domain/game/rules/terms.dart` with the period terms (survived period, 3-day grace, `periodStreak`) because its Budget card flame (UX-DR10) and past-period status chips (UX-DR11, UX-DR23) need them. Epic 4 extends the same file after the Game-open milestone.
**Structure:** rule and snapshot stories first (periods, limit versions, resets, `maxHp` and carry, `hpRatio`, `overallHealth`, period terms, snapshot and clock tick), ending at the **🚦 Game-open milestone**, which unblocks Epic 4 and Epic 5's final story. UI stories follow; the damage animation (UX-DR8) is a late, separate story.

### Epic 3: Import from bank SMS
📄 Stories: [epics/epic-3-import-from-bank-sms.md](epics/epic-3-import-from-bank-sms.md)
The user imports transactions captured from bank SMS notifications (fdroid flavor, no SMS permission) and by pasting SMS (every build); confident parses auto-add and the rest wait in the Inbox review queue, with dedupe and tombstones; Senders screen; SMS onboarding step with restricted-settings guidance and paste fallback; auto-add and SMS settings.
**FRs covered:** FR6, FR7, FR8, FR9, FR10, FR11, FR12, FR13, FR14, FR15, FR18, FR36 (SMS), FR37 (SMS)
**Notes:** pure-Dart parsing work (sender normalisation, `parseSms`, bank registry) can start at the Epic 1 Lanes-open milestone. Story 3.0 adds `Transaction.capturedAt` (schema v2) and game time before Stories 3.5 and 3.9. Kharcha's existing parser tests (`kharcha/mobile/test/parser.test.mjs`, 7 tests) are ported as a smoke floor, plus at least one generic-pattern fixture per format (UPI, card, NEFT/IMPS, ATM) and per direction; all banks start at `generic` coverage. The SMS onboarding step registers into Epic 1's onboarding-step extension point (adding `sender_rules` writes to the onboarding transaction), and the Senders link registers as a You section. Acceptance checks counted totals and review/counted state, not health bars. Owns `SenderRepository` and the import paths of `TransactionRepository`. Registers the Inbox tab and the Home review-prompt section. **Deferred, outside Epic 3's definition of done:** "Promote banks to `verified` from Shiva's samples" (data-only story).

### Epic 4: Level up (XP, streaks, awards)
📄 Stories: [epics/epic-4-level-up.md](epics/epic-4-level-up.md)
The user earns XP and levels, builds logging and period streaks, and unlocks the 18 catalog awards with celebrations and "NEW" badges; XP header on Home, the You screen and the Awards shelf.
**FRs covered:** FR26, FR27, FR28 (`logStreak`), FR29, FR30, FR31
**Ownership:** extends Epic 2's `gameSnapshotProvider` and `terms.dart` with game rules only (day logged, `logStreak`, eligible budget, window, XP dating, XP, level, awards; no second snapshot); owns `AwardRepository` and the `AwardEvaluator`. Registers the Home `xpHeader` slot and the You level/awards sections.
**Art:** includes an "Award art for all 18 catalog ids" story: reuse GymMane `streak*` / `first*` badges where they fit (CC BY-SA 4.0, attributed in `CREDITS.md`), new on/off `.webp` pairs for the rest rendered with GymMane's `medal.frag` rim. Until art lands, a placeholder (medal-shader disc + Phosphor glyph) is used so Epic 4 never blocks on art.

### Epic 5: Insights
📄 Stories: [epics/epic-5-insights.md](epics/epic-5-insights.md)
The user switches Week / Month / Year to see debit and credit totals per currency, a directly-labeled horizontal-bar category breakdown (with a TalkBack list and one-line summary), and overall health, drilling into All transactions by category.
**FRs covered:** FR32, FR33 (overall health on Insights)
**Structure:** everything except overall health needs only Epic 1's range rules; **overall health is the last story** (needs Epic 2's `overallHealth`). Registers the Insights tab.

### Epic 6: Backup, restore and distribution
📄 Stories: [epics/epic-6-backup-restore-distribution.md](epics/epic-6-backup-restore-distribution.md)
The user exports a zip and restores it (replace-all) on a new phone or from onboarding, sees the unencrypted-backup notice and About/credits, and finds BudgetMane on F-Droid.
**FRs covered:** FR34, FR35, FR35a
**Scope:** `BackupService` export/import (AD-11), About screen, `CREDITS.md`, Fastlane metadata, F-Droid recipe and submission. The signed release pipeline itself lives in Epic 1.
**Structure:** export, the unencrypted notice, About/credits and F-Droid metadata need only Epic 1. "Restore a backup" on onboarding's first screen registers via Epic 1's onboarding-step extension point; Backup and About register as You sections. The **restore stories come after those** because AD-11 pauses and resumes the `AwardEvaluator` (needs Epic 4). The final story is the `v1.0.0` release and F-Droid submission, which needs every epic merged.

### Release milestones and cut line

| Tag | Adds | What the user can do |
| --- | --- | --- |
| v0.1 | Epic 1 | Log manually, see totals |
| v0.2 | + Epic 2 | Health bars (manual entry) |
| **v0.3** | **+ Epic 3** | **Dogfood point: Kharcha parity plus health bars** |
| v0.4 | + Epic 4 | Full game loop |
| v0.5 | + Epic 5 | Insights |
| v1.0 | + Epic 6 | Backup; first F-Droid release (AD-12 migrations mandatory from here) |

All `v0.x` tags are GitHub pre-releases. Tags follow merge order, so with two lanes a tag may include epics out of this order; the table states the minimum content. **Cut line:** if time runs short, Epic 5 shrinks first (ship the Insights tab with totals only; overall health is already on Home via Epic 2).

### Dependencies and parallel work (two developers)

Each epic is written to its own file under `epics/` so two developers can own separate epics at once.

```text
Epic 1 gate (bootstrap, CI basics, Money/time, v1 schema + checklist, theme, shell) ──► 🚦 Lanes open
  ├── Lane A: Epic 1 ledger + release workflow ──► Epic 2 rules ──► 🚦 Game open ──► Epic 2 UI + damage anim
  │                                                                    └──► Epic 4 (Game)
  └── Lane B: Epic 3 parsing ──► Epic 3 import/review/device ──► Epic 5 ──► Epic 6 (restore story last; needs Epic 4)
             (flex: Epic 5 / Epic 6 export may jump ahead of blocked Epic 3 device stories)
```

- Both lanes start at the Epic 1 Lanes-open milestone, not at the end of Epic 1. The gate holds only what both lanes need; the release workflow runs after it in Lane A.
- Epic 3's pure-Dart parsing stories need only `Money`; its import/review stories need Epic 1's ledger.
- Epic 4 and Epic 5's final overall-health story need only Epic 2's 🚦 Game-open milestone, not Epic 2's UI stories.
- Epic 6 is in Lane B to balance load (Lane A: 2 → 4; Lane B: 3 → 5 → 6). Only its last story (restore) needs Epic 4.
- **Flex rule:** if Epic 3's device stories (Kotlin channel, restricted-settings flow on a real Android 13+ device) are blocked, Lane B may pull Epic 5 or Epic 6's export/About stories ahead of them.
- **Contained risk:** bank samples arriving late affects only the deferred "promote to verified" story; nothing downstream waits on it.
- **Lane B prerequisites:** Kotlin skills and an Android 13+ test device that can install a sideloaded APK; the restricted-settings acceptance criteria are verified on that device.
- **Early risk check:** the F-Droid reproducibility spike runs first in Lane A after the gate, so a native-SQLite build problem surfaces before features pile on.
- **Integration story rule:** whichever of Epic 2 / Epic 3 merges second carries one integration story: an SMS import or Approve plays the damage hit on the matching bar (and stays silent for TalkBack, UX-DR41).
- **Merge hot spots to coordinate across lanes:**
  - Schema: Epic 1 creates the complete v1 schema, so no lane changes it during `v0.x` pre-releases except to fix it. A pre-release schema fix goes to `main` as a small PR touching only `data/db`, and the other lane rebases. After v1 ships, AD-12 applies: whoever merges second rebases and regenerates their migration step.
  - Generated files: never hand-resolve conflicts in `*.g.dart`; regenerate with `build_runner` (CI's diff check catches mistakes).
  - `lib/l10n/app_en.arb`: keys prefixed by feature (`ledger*`, `budget*`, `sms*`, `game*`, `insights*`, `backup*`).
  - Nav shell, Home, You and onboarding: each epic registers its own tab, Home slot content, You section and onboarding step through Epic 1's extension points, adding files rather than editing others'.
  - Repositories: each epic owns the repositories for its tables (AD-3); `TransactionRepository` manual-entry paths belong to Epic 1, import paths (`importSms`, tombstones) to Epic 3.
