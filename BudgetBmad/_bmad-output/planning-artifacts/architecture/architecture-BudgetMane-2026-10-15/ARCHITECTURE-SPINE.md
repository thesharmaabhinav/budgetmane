---
name: 'BudgetMane'
type: architecture-spine
purpose: build-substrate
altitude: initiative
paradigm: 'functional core / imperative shell (pure-Dart domain; data + state + ui + platform shells)'
scope: 'BudgetMane: an offline Android Flutter app with Kharcha''s ledger, SMS import, budgets and insights, rendered with GymMane''s gamified UX (budgets as health bars, XP, levels, streaks, awards)'
status: final
created: '2026-10-15'
updated: '2026-10-21'
binds: [all]
sources:
  - 'kharcha (MIT): mobile/src/lib/{model,parser,database}.ts (its READ_SMS inbox module is not ported)'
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
| Data shell | `lib/data/` | drift database, repositories, SMS channel client, backup service | `domain/`, drift, `path_provider`, `archive`, `file_picker`, `share_plus`, `uuid` |
| State | `lib/state/` | Riverpod providers / notifiers, `gameSnapshotProvider`, `AwardEvaluator`, commands, ordered registries | `domain/`, `data/`, Riverpod, `uuid` |
| UI shell | `lib/ui/` | GymMane-derived screens, shell, widgets, animation, health-bar art, theme | `domain/**/model/` only, `state/`, Flutter, `flutter_riverpod`, `intl`, bundled icon / font packages, `l10n/` |
| Composition root | `lib/main.dart` | app start: `recoverOnLaunch`, database, `ProviderScope` | any layer |
| Platform | `android/app/src/notify/kotlin/` (+ `src/main/kotlin/` for the `budgetmane/platform` flavor-flag channel) | `BankSmsListener` (`NotificationListenerService`), `PendingStore`, `SmsChannel` (raw only) | Android SDK, `androidx.core` |

```mermaid
flowchart TD
  ui[ui/] --> state[state/]
  ui -. model types only .-> model[domain/**/model]
  state --> data[data/]
  state --> rules[domain/**/rules]
  data --> rules
  rules --> model
  data --> sms[[Kotlin SmsChannel + BankSmsListener]]
  data --> db[(SQLite via drift)]
```

## Invariants & Rules

### AD-1: Layer boundaries [ADOPTED]

- **Binds:** all
- **Prevents:** budget or game maths leaking into widgets or SQL, so two screens compute the same bar differently.
- **Rule:** follow the import table above. Nothing in `domain/` imports Flutter, drift, Riverpod or `dart:io`. From `domain/`, `ui/` imports only `domain/**/model/`, and it never imports `domain/**/rules/`, `data/`, drift, SQLite or a data-shell package. Any computation of HP, ratio, totals, XP, level, streak, carry or award eligibility lives only in `domain/**/rules/`. `test/architecture_test.dart` enforces this by scanning imports.

### AD-2: Ledger is the single source of truth; game state is derived [ADOPTED]

- **Binds:** budgets, health bars, totals, insights, XP, levels, streaks, penalty carry
- **Prevents:** stored HP, XP or totals drifting from the ledger after an edit, delete, recategorise or import; add-then-delete XP farming.
- **Rule:** only these facts are persisted: transactions, categories, budgets and their limit versions, budget resets, sender rules, settings and award unlocks (AD-8). Everything else is recomputed by pure `domain/**/rules/` functions and is **never** persisted (no columns, cache tables or `shared_preferences`): HP, max HP, ratio, carry, totals, XP, level and streaks. Providers may memoize in memory only. There are exactly two exceptions, and both are disposable:
  - the home-screen widget snapshot (if a widget ships). `WidgetBridge` writes it only from domain output, and nothing reads it back.
  - native capture state (AD-9): `PendingStore`, the sender-key mirror and the seen-set. This is transport state, kept in `noBackupFilesDir`. It is never read to compute a derived value and never included in a backup.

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
  - **Inputs:** every game rule is a pure function in `domain/game/rules/` over one `GameSnapshot` (counted transactions, active and ended budgets, periods, resets, limits, settings) plus `now`. Rules read `hpRatio`, counts, dates and non-money transaction attributes (`origin`, `status`, `createdAt`, `capturedAt`), never absolute `Money`.
  - **Immutable inputs:** `Transaction.createdAt`, `Transaction.origin` (`manual | sms | paste`) and `Transaction.capturedAt` are set once and never edited. `capturedAt` is the message's `receivedAtMs` for `origin = sms`, and null otherwise. Manual entries have a null `sourceHash`.
  - **Game time:** a transaction's game time is `capturedAt ?? createdAt`.
  - **Grace:**
    - **When a period is judged:** only once `now ≥ period.end + 3 days`. Until then its survival is pending: no streak change, no period-close XP, and no award that depends on it can be satisfied.
    - **What it is judged on:** only transactions whose game time is before `period.end + 3 days`. A back-dated transaction created later still changes HP (AD-5) but never survival, streaks or unlocks for that period.
    - **Late SMS:** a captured SMS drained late counts on its game time, so not opening the app can't turn an overspent period into a survived one.
    - **Corrections:** editing or deleting a transaction that was already counted can still change a past judgement and the derived XP. Unlocks stay sticky.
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
  - **Unlocks:** they are never deleted or revoked, except by a backup import (AD-11). `seenAt` drives only the celebration queue, and only `AwardRepository` writes it. The "NEW" badge is `unlockedAt > AppSettings.awardsShelfOpenedAt` (every unlock when that is null), which is set only when the awards shelf opens.
  - **Catalog:** award ids, XP sources and the level curve live in a versioned `domain/game/model/catalog.dart`. The spec companion `game-catalog.md` is the authority, and `test/domain/game/catalog_test.dart` asserts every id and number listed there. An id is never reused. A test asserts that no reset, end or new budget ever increases total XP.

### AD-9: SMS capture and paste ingestion pipeline

- **Binds:** SMS listener, paste SMS, parser, sender rules, import, review queue, flavors
- **Prevents:** parsing or normalisation split between Kotlin and Dart; duplicate or resurrected imports; import logic in three places; SMS permissions or notification access leaking into builds that must not have them; the app storing notifications it has no use for.
- **Rule:**
  - **Normalisation:** `normalizeSender` lives in `domain/parsing/rules/sender.dart`. It trims, uppercases, strips the operator prefix `^[A-Z]{2}-` and the TRAI category suffix `-[PSTG]$` (so `VM-HDFCBK-T` → `HDFCBK`). The result is the `senderKey`, and a valid one matches `^[A-Z0-9-]{3,25}$` (a defensive cap; header length is not fixed by TRAI). A message whose `senderKey` is invalid (for example a phone number) is ignored, and paste is the fallback. Dart drops headers ending in `-P` (promotional) before parsing. Any change to `normalizeSender` ships with a migration that re-normalises and merges `sender_rules`.
  - **Shared vector:** `test/fixtures/sender_normalisation.yaml` holds the normalisation cases (including `HDFCBK`, `VM-HDFCBK-T`, `JM-SBIINB-S`, `VM-123456-P`, `+919876543210`), near-miss negatives (such as `HDFCBKX` and `AXHDFCBK1`) and the notification title forms that Story 3.8 records from real SMS apps. A Dart test and a Kotlin JVM test both run it (AD-13).
  - **Listener:** `BankSmsListener` (a `NotificationListenerService` declared with `android:permission="android.permission.BIND_NOTIFICATION_LISTENER_SERVICE"`) runs in the background without a Flutter engine, in the app's default process (no `android:process`).
    - **Filter:** it accepts a notification only when its package is `Telephony.Sms.getDefaultSmsPackage()` (cached, refreshed at most once a minute) and it isn't a group summary. The `src/notify/` manifest declares `<queries>` for the `android.intent.action.SENDTO` intent with the `smsto` data scheme (an activity every default SMS app must declare), without which that call returns null on API 30+. A query for the `SMS_DELIVER` receiver is not enough: package visibility ignores receivers of protected broadcasts (Story 3.8 spike, API 36). When the default package is null, the notification is discarded. Everything else is discarded unread and never logged.
    - **Fields:** extraction is one pure Kotlin function over a plain data class that the listener fills from the `StatusBarNotification`, and the AD-13 JVM test covers it without Robolectric.
      - From `NotificationCompat.MessagingStyle`, each message gives `address` (its sender person's name), `body` (its text) and `receivedAtMs` (its own timestamp). A message whose sender person is null, or equals `style.user`, is the device user's own and is skipped (the platform contract). The Story 3.8 spike records any SMS app that breaks this contract.
      - Without a messaging style, `address` is `EXTRA_TITLE` and `body` is `EXTRA_BIG_TEXT`, else `EXTRA_TEXT`. `receivedAtMs` is the time the listener first saw that `(sbn.key, address, body)`, taken from `Notification.when` (or `postTime` when `when` is 0) on that first sighting, because SMS apps rebuild the notification and change `when`.
    - **Seen-set:** the last 500 kept messages, keyed by `(address, body, receivedAtMs)` for messaging-style messages and by `(sbn.key, address, body)` with its first-seen `receivedAtMs` for the rest. The listener skips a message already in the set and reuses the stored `receivedAtMs` on a re-post, so re-posts store once and hash the same.
    - **Match:** it keeps a message only when the Kotlin port of `normalizeSender(address)` is a valid `senderKey` and is in the mirror (exact equality; the shared vector proves the port agrees with Dart). It skips bodies over 4000 characters. It does no parsing and no `-P` filtering.
    - **Mirror:** a copy of the `senderKey`s to capture. An empty mirror keeps nothing. Replacing the mirror never deletes pending messages.
      - **Writer:** one Dart provider, `smsSenderMirrorProvider`, pushes it with `setSenderKeys`. `SenderRepository` remains the only writer of `sender_rules`.
      - **What it pushes:**
        - After onboarding, it pushes the active `SenderRule`s when `readSms` is on, else an empty set.
        - During onboarding, it pushes the registry-derived keys from the moment the onboarding draft sets `readSms` ("Turn on SMS capture" tapped) until the onboarding command commits or onboarding is abandoned, whatever step is showing. Otherwise it pushes an empty set.
      - **When it pushes:** only from loaded data, never from a loading or error state. It pushes again on every later emission, including the first after the database provider is invalidated.
      - **Connect re-run:** a push that adds a key re-runs the Connect pass.
    - **Clearing:** pending messages are cleared only by `SmsChannel.clearPending()`, which empties the messages and resets `dropped` but keeps the seen-set and the `epoch`. Only the settings command that turns `readSms` from on to off calls it. A restore never clears them.
    - **Store:** `PendingStore` is one process-wide object that holds the pending messages, the mirror and the seen-set in `noBackupFilesDir`. The listener loads it before handling any post. Every operation (append, fetch, ack, clear, mirror replace, seen-set update) runs under one lock, and each change is written atomically before the lock is released.
      - **Ids:** kept messages get a monotonically increasing 64-bit `id` within an `epoch`, a random 64-bit value regenerated only when the store file has to be recreated (missing or unreadable). Ids are never reused within an epoch.
      - **Duplicates and cap:** an exact `(address, body, receivedAtMs)` already pending is skipped. The store holds at most 2000 messages and drops the oldest beyond that, adding them to `dropped`.
      - **`dropped`:** it stays cumulative until `ackDropped(epoch, n)` subtracts `min(n, dropped)`. `SmsImportNotifier` calls that after the UI has shown the count.
    - **Connect:** `onListenerConnected` runs the same path over `getActiveNotifications()`, which imports what is still on screen at grant time and after a rebind. A process-wide `connected` flag is set in `onListenerConnected` and cleared in `onListenerDisconnected`.
    - **Recovery:** `SmsImportNotifier` calls `recoverListener()` on app start and on resume. Kotlin acts only when access is enabled, `connected` has been false for at least 10 s since process start, and no toggle ran in the last minute.
      - **How:** it disables then re-enables the listener component with `setComponentEnabledSetting(…, DONT_KILL_APP)`, back to back in one synchronous method with the enable in a `finally`, so the system rebinds it. On API 35+ a package-change broadcast that lands while the component is disabled revokes the access grant. (`requestRebind` works only after the app's own `requestUnbind`.)
      - **Proof:** Story 3.8's device spike confirms the rebind on API 24–36, including a deliberate gap test on API 35/36.
  - **Kotlin channel:** `SmsChannel` (MethodChannel `budgetmane/sms`) exposes:
    - `fetchPending(afterId, limit)` → `{epoch, messages, more, dropped}`: raw `{id, address, body, receivedAtMs}` with `id > afterId`, ordered by `id`, at most 500.
    - `ack(epoch, ids)` and `ackDropped(epoch, n)`: each is a no-op when `epoch` is stale.
    - `clearPending()`, `setSenderKeys(keys)`, `recoverListener()`.
    - `status()` → `{listenerEnabled, listenerConnected, apiLevel, lowRam, hasDefaultSmsApp}`. `listenerEnabled` comes from `NotificationManagerCompat.getEnabledListenerPackages`, `lowRam` from `ActivityManager.isLowRamDevice()`, and `hasDefaultSmsApp` from `getDefaultSmsPackage() != null`.
    - `openAccessSettings()`: tries `ACTION_NOTIFICATION_LISTENER_DETAIL_SETTINGS` (API 30+), then `ACTION_NOTIFICATION_LISTENER_SETTINGS`, then the app details page, each guarded against a missing activity.
    - `openAppDetails()`.

    An EventChannel `budgetmane/sms_events` emits a tick whenever the listener stores a message while an engine is attached. Channel failures return as errors, never crashes.
  - **Parsing:** `parseSms(senderKey, body, registry)` is one pure function in `domain/parsing/rules/` (ported from Kharcha `parser.ts`). It tries the sender's bank format rows first, then the generic patterns, and the first match wins. It returns a `ParsedSms` with a category **slug** and a confidence. `autoAddThreshold = 0.9` lives there. `FormatRow` is defined once in `domain/parsing/model/format_row.dart`. Bank formats are data rows, never per-bank functions.
  - **Bank registry:** `domain/parsing/model/banks.dart` is the only list of supported Indian banks (`bankId`, name, one or more `senderKey`s, `coverage: verified | generic`, optional format rows). Every `verified` bank has at least one debit and one credit fixture in `test/fixtures/sms/<bankId>.yaml`, covering both `-T` and `-S` headers where the bank uses both. Each fixture asserts the amount, direction and confidence band, and the test fails for a `verified` bank without them. `generic` banks rely on the generic patterns until samples exist.
  - **Sender rules:** `SenderRule{senderKey UNIQUE, bankId?, origin: registry | user, disabledAt?}`. Removing a rule sets `disabledAt`, so it never returns. A pure `reconcileSenderRules(registry, rules)` in `domain/parsing/rules/` computes the additions. Only `SenderRepository.applyRegistry()` writes them, and it runs at app start, in the onboarding command and after backup import (AD-11 step 6). Registry changes never ship as drift migrations.
  - **Draining:** only `SmsImportNotifier.drain()` imports captured messages. It owns the single-flight lock and the ack.
    - **Guard:** it returns without calling the channel when `readSms` is off, capture is not `available`, onboarding isn't done, or `restoringProvider` is true (AD-11). It re-checks the guard before each page. A drain already running when a restore starts is waited for, not interrupted (AD-11 step 1).
    - **Single-flight:** a call made while a drain runs, or one guarded out while `restoringProvider` is true, sets a rerun flag. The drain runs once more when the running drain or the restore ends, so a tick is never lost.
    - **Paging:** each drain starts at `afterId = 0` and advances `afterId` to the last id of each page, looping while `more`. A page with zero processed messages ends the drain without setting the rerun flag, so a failing write can't spin while holding the lock.
    - **Outcomes:**
      - A message is *processed* when it is inserted, claimed, already present by `sourceHash`, dropped or unparsed.
      - *Dropped* means a `-P` header, an invalid `senderKey`, or a `senderKey` that is not an active `SenderRule` at drain time. The drain, not the mirror, is the authority on sender rules.
      - *Unparsed* includes a parse result that fails domain validation (a `DomainError`).
      - A message is *failed* only when the repository write throws a `DataError`.
    - **Ack:** after each page it acks the ids of processed messages only, with the page's `epoch`. A failed message stays pending and is retried on the next drain. There is no `lastScanAt` and no time window.
    - **Triggers:**
      - app start (after `recoverOnLaunch` and the first mirror push);
      - app resume;
      - an `sms_events` tick;
      - pull-to-refresh on Home and Inbox;
      - the onboarding command's commit, when capture is `available`;
      - the end of a restore (AD-11 step 9).
    - **Revocation:** a channel error stops the drain and keeps rows already imported. The drainer never sets the availability state; `smsCaptureAvailableProvider` re-derives it.
  - **Importing:** `TransactionRepository.importSms` is idempotent on a UNIQUE `sourceHash`.
    - **Captured messages** (`origin = sms`):
      - **Hash:** `sha256(utf8("sms\n" + senderKey + "\n" + normalizeBody(body) + "\n" + receivedAtMs))`, with `receivedAtMs` written as base-10 ASCII.
      - **Times:** `occurredAt = receivedAtMs` (editable) and `capturedAt = min(receivedAtMs, createdAt)` (immutable, AD-8; the clamp stops a skewed clock from pushing game time forward).
      - **Status:** `auto` when `autoAdd && confidence ≥ 0.9`, else `review`.
    - **Paste messages** (`origin = paste`):
      - **Hash:** `sha256("paste\n" + trimmedUppercasedRawSender + "\n" + normalizeBody(body))`.
      - **Status:** always `review`.
      - **Time:** `occurredAt` defaults to the paste time (editable).
    - **Body normalisation:** one pure `normalizeBody` in `domain/parsing/rules/` trims it, converts line endings to `\n` and collapses every run of whitespace to one space, because SMS apps reflow notification text. Both hashes and every content match use it, and `rawBody` keeps the raw text.
    - Both store `rawBody`, the raw `sender` and its `senderKey` (string copies, not foreign keys). All grouping and joins use `senderKey`.
    - **Content match** (same `senderKey` and `normalizeBody` result, ignoring `sourceHash`) applies only in two cases:
      1. A paste against any existing row. A paste with a null `senderKey` uses `sourceHash` only.
      2. A captured message against an unclaimed paste row. A paste row is unclaimed iff its `sourceHash` equals the paste hash recomputed from its `sender` and `rawBody`.
      A match in case 2 claims the row by replacing its `sourceHash` with the captured message's and setting `capturedAt` as for a captured message when it is null (`origin`, `status` and every other column are kept), so each row absorbs at most one message. Messages are paired in drain order (`id` order) against candidate rows in `(createdAt, id)` order. Between captured messages, `sourceHash` is otherwise the only duplicate key, so identical messages at different times stay separate rows.
    - Approving a review item sets `status = manual`.
  - **Tombstones:** rows with a `sourceHash` are never hard-deleted. Deleting one sets `status = ignored`, which keeps it as a tombstone.
  - **Flavors:** the listener service, its manifest entries (the service and the `<queries>` element) and `SmsChannel` live in a shared `src/notify/` source set that a flavor opts into. v1 declares only `fdroid`, which opts in. No flavor ever declares `READ_SMS`, `RECEIVE_SMS` or another SMS permission.
  - **Availability:** Dart reads availability only from `smsCaptureAvailableProvider`, the only holder of the state. One pure `classifySmsCapture(flavorHasNotify, status)` in `domain/parsing/rules/` computes it. The state is re-derived on app resume, on return from Settings and after any channel error.
    - **Flavor flag:** `flavorHasNotify` has one source, the Gradle `notifyFlavors` list. It is compiled into `BuildConfig.HAS_NOTIFY` and read through a one-method channel `budgetmane/platform` in `src/main/`, so there is no Dart list of flavors and no inference from a missing plugin.
    - `unavailable`, with a reason the UI explains before offering paste:
      - the flavor has no `src/notify/`;
      - the device is low-RAM at API ≤ 29, where Android never binds notification listeners;
      - there is no default SMS app (`hasDefaultSmsApp` is false).
    - `available`: notification access is enabled for BudgetMane.
    - `off`: not enabled. The UI offers "Turn on SMS capture", which opens the access settings.
  - **Settings navigation:** only `SmsImportNotifier` sends the user to Settings, through `openSmsCaptureSettings()` and `openAppDetails()`. `openSmsCaptureSettings()` sets `AppSettings.notificationAccessAsked`.
  - **Restricted settings:** Android 13+ treats notification access as a restricted setting for some sideloaded installs and gives no API to detect it. So when the API level is ≥ 33 and `notificationAccessAsked` is true while the state is still `off`, the UI also shows the localized "If Android said this setting is restricted" steps with "Open app settings".
  - **Paste:** Paste SMS is always available in every flavor.

### AD-10: No network, ever [ADOPTED]

- **Binds:** all release builds, dependencies
- **Prevents:** accidental telemetry, FX lookups, crash reporters or fonts fetched at runtime, and the platform's cloud backup or device transfer copying the ledger off the phone.
- **Rule:**
  - **Manifests:** no merged **release** manifest of any flavor declares `INTERNET`. Debug and profile builds keep the Flutter default for tooling.
  - **Platform backup:** every release manifest sets `android:allowBackup="false"`, plus `dataExtractionRules` and `fullBackupContent`. Those XML files carry explicit `<exclude>` rules for every domain in `<cloud-backup>`, `<device-transfer>` and `<cross-platform-transfer>`, because a missing section means that mode is enabled. Auto Backup and device transfer therefore never copy the database outside AD-11.
  - **Dependencies:** no dependency that needs network at runtime is added. Fonts and art are bundled assets.
  - **Enforcement:** the Gradle release-manifest check (`verify<Variant>Permissions`) runs on every release build, locally and in any workflow. It fails when a merged release manifest:
    - contains `INTERNET`;
    - contains any SMS permission (`READ_SMS`, `RECEIVE_SMS`, `SEND_SMS`, `RECEIVE_MMS`, `RECEIVE_WAP_PUSH`);
    - lacks the platform-backup settings above (the check reads the referenced XML files, not just the attribute);
    - declares a service guarded by `BIND_NOTIFICATION_LISTENER_SERVICE` in a flavor that has not opted into `src/notify/`;
    - is in an opted-in flavor and lacks the `SENDTO smsto` `<queries>` entry.

    The CI workflow (AD-13) adds a mutation test that proves each check still fails the build.

### AD-11: Backup is one offline file, replace-all

- **Binds:** backup / restore, schema migrations, award unlocks
- **Prevents:** partial or merged restores corrupting derived state, the evaluator or a drain writing while the database is swapped, archives from a newer app version or a corrupt file being half-read, a crash mid-restore losing the user's data, and restored flags lying about permissions.
- **Rule:**
  - **Export:** writes `budgetmane-backup-<yyyyMMdd-HHmmss>.zip` (device-local time; `exportedAt` is UTC ISO-8601) containing `manifest.json {format: 1, schemaVersion, appVersion, exportedAt}` and `budgetmane.sqlite` (made with `VACUUM INTO`). Any leftover `VACUUM INTO` target is deleted first. The file is unencrypted and is shared via the share sheet or saved through the file picker. The temporary zip and database copy are deleted on success, failure and cancel.
  - **Validation:** before anything changes, an archive is refused when its manifest `format` isn't 1, its `schemaVersion` is missing, not an integer or newer than the app's, or its database (opened read-only) fails `PRAGMA integrity_check`, has a `PRAGMA user_version` different from the manifest `schemaVersion`, or lacks any of the eight v1 tables (`transactions`, `categories`, `budgets`, `budget_limits`, `budget_resets`, `sender_rules`, `settings`, `award_unlocks`).
  - **Ownership:** `BackupService` alone runs the steps below. It owns `restoringProvider` (the in-memory restore-in-progress flag) and is the only code that sets or clears it. Only startup recovery reads the marker file.
  - **Import:** this is the only exception to AD-3 and to AD-8's never-revoked rule. Steps, in fixed order:
    1. set `restoringProvider`, which drains (AD-9) and the celebration queue check; wait for `SmsImportNotifier`'s single-flight lock and hold it until the restore ends; pause `AwardEvaluator`
    2. `VACUUM INTO <appdir>/restore-backup.sqlite.tmp`, fsync, rename it to `restore-backup.sqlite`, and only then write the `restore-in-progress` marker file
    3. close the database
    4. delete the `-wal`, `-shm` and `-journal` files beside the database, and swap the validated file in by atomic rename
    5. open and migrate
    6. reconcile settings and sender rules, using only the capture state read in step 1 and no platform-channel call in this step:
       - if the capture state is not `available`, set `readSms` to false;
       - reset `notificationAccessAsked`;
       - run `SenderRepository.applyRegistry()`.

       `PendingStore` is left alone; its messages dedupe by `sourceHash` on the next drain.
    7. invalidate the database provider and its dependents, after which `smsSenderMirrorProvider` re-pushes the restored keys (AD-9). `BackupService`, `restoringProvider`, the drain lock and `AwardEvaluator` are never disposed.
    8. resume the evaluator, which runs once
    9. delete the marker, then `restore-backup.sqlite`; release the drain lock, clear `restoringProvider`, and call `drain()` once
  - **Rollback:**
    - A failure in steps 1–3 leaves the database untouched: delete any copy and marker, reopen if closed, resume the evaluator, release the lock and clear the flag.
    - A failure in steps 4–6: close, delete the `-wal`/`-shm`/`-journal` files, put `restore-backup.sqlite` back, reopen, invalidate as in step 7, resume the evaluator, delete the marker then the copy, release the lock and clear the flag. If putting it back fails, the copy and marker are kept for startup recovery.
    - A failure in steps 7–9 never undoes the restore.
  - **Startup recovery:** `BackupService.recoverOnLaunch()` runs before the database opens. When the marker exists and `restore-backup.sqlite` passes `integrity_check`, it deletes the `-wal`/`-shm`/`-journal` files, puts the copy back, deletes the marker then the copy, and tells the user the restore didn't finish. When the marker exists but the copy is missing or corrupt, it keeps the current database and deletes the marker and any copy.

### AD-12: Every schema change is a drift migration

- **Binds:** `data/db/`
- **Prevents:** independently built features editing the schema without migrations, and restored backups failing to open.
- **Rule:** every table change bumps drift `schemaVersion` and goes through `dart run drift_dev make-migrations`. That command produces a step migration, a committed schema snapshot and a generated migration test. Tables are never dropped or recreated in place in a released version. Generated `*.g.dart` files are committed so that F-Droid builds are reproducible.

### AD-13: CI, signing and release follow GymMane's pipeline

- **Binds:** builds, distribution, versioning
- **Prevents:** unreproducible F-Droid builds, toolchain drift between machines, flavors or keys that block switching between F-Droid and Play, and stories marked done without the checks having run.
- **Rule:**
  - **Pipeline:** GitHub Actions, modelled on GymMane's `build-apk.yml`. Flutter is pinned to one exact version (`FLUTTER_VERSION` in the workflow, which matches the Stack), with `pub get --enforce-lockfile`, a fixed `PUB_CACHE`, `--split-debug-info` and `--split-per-abi`.
  - **When CI runs:** CI is on demand. `build.yml` runs only on `workflow_dispatch`, and `release.yml` runs on `v<semver>` tags (analyze, test, signed build). Nothing gates a push or a pull request.
    - **Local gate:** before a story is marked done, its author runs `flutter analyze` (zero issues) and `flutter test` locally. A story that touches `android/` also runs the Kotlin JVM tests and `flutter build apk --release --flavor fdroid`, which runs the Gradle manifest check.
    - **Before a release tag:** `build.yml` is dispatched on the commit to be tagged and must pass.
    - **Always enforced:** the AD-10 manifest rules hold on every release build regardless, through the Gradle check.
  - **`build.yml` jobs:**
    - analyze;
    - test, which covers `architecture_test`, the drift migration tests, the AD-9 bank fixture and shared-vector tests, and the Kotlin JVM tests (sender matching and the pure notification field extraction);
    - building every declared flavor;
    - the AD-10 manifest mutation test;
    - a step that regenerates the committed `*.g.dart` files and fails on any diff;
    - the reproducibility check.
  - **Build:** `flutter build apk --release --flavor fdroid --split-per-abi --split-debug-info=build/symbols`, with `default-flavor: fdroid` in `pubspec.yaml`. The F-Droid recipe matches `app-<abi>-fdroid-release.apk`.
    - **SQLite:** the `sqlite3` build hook compiles the vendored amalgamation in `third_party/sqlite/` with `--build-id=none`, so no prebuilt `libsqlite3.so` is downloaded or shipped. CI verifies the amalgamation hashes and the absence of prebuilt native libraries.
    - **Other native plugins** in `pubspec.lock` get GymMane's `--build-id=none` treatment where needed.
  - **Signing:** done in CI from GitHub Secrets. `key.properties` and keystores are never committed. There is one `applicationId` and one signing key, and any later flavor reuses both.
  - **Distribution:** v1 ships only through F-Droid (reproducible build) and GitHub Releases APKs.
  - **Versioning:** `versionCode = flutter.versionCode × 10 + abi`. A release is triggered by a `v<semver>` tag.

## Consistency Conventions

| Concern | Convention |
| --- | --- |
| Entity names | `Transaction`, `Category`, `Budget`, `BudgetLimit`, `BudgetReset`, `SenderRule`, `AwardUnlock`, and `AppSettings` (a value object). Kharcha's names are kept (`direction: debit\|credit`, `status: auto\|review\|ignored\|manual`, `sourceHash`, `rawBody`). |
| IDs | UUID v4 strings for entity ids. `Category.slug` is UNIQUE and stable. `awardId` is a stable slug from the catalog. |
| Categories | Seeded from Kharcha's eight with stable slugs. Users may add, rename or archive (`archivedAt`), but never hard-delete while a category is referenced. `Transaction.categoryId` is non-null. The parser's slug resolves through `CategoryRepository`, and an unknown or archived slug falls back to `transfers`. Colours and icons live with the category in the seed and in `ui/theme`. |
| Settings | `AppSettings` in `domain/settings/model/` is the only shape: `periodStartDay` (default 1), `defaultCurrency` (default `INR`), `autoAdd` (default true), `readSms` (default false: import captured bank SMS), `notificationAccessAsked` (default false), `onboardingDone` (default false), `theme` (`system | light | dark | amoled`, default `system`), `swipeHintSeen` (default false), `awardsShelfOpenedAt` (nullable). Each field has a default and a codec. The table is `settings(key TEXT PK, valueJson TEXT)`. `SettingsRepository` alone maps between them, and `settingsProvider` exposes `AppSettings`, never raw keys. A new setting means a new field. Keys no longer in `AppSettings` are ignored when read. |
| Validation | Entry validation (amount > 0, merchant required, currency valid) lives in the domain model constructors. Repositories reject invalid models. |
| Time | `Clock` is injected from `domain/time/model/clock.dart`, and tests use a fixed clock. Local-time conversion happens only in `domain/time/rules/`. |
| Files | `snake_case.dart`, one public type per file in `domain/`. Providers are named `<thing>Provider` and notifiers `<Thing>Notifier`. |
| User-facing text | Only through `AppLocalizations` (gen-l10n, `lib/l10n/app_en.arb`). There are no string literals in `ui/`. Money uses `intl` `NumberFormat.currency(name: money.currency)`, and dates use `intl` `DateFormat`. |
| Errors | Domain functions return values or throw typed `DomainError` subclasses. Repositories rethrow drift exceptions as `DataError`. The UI shows localized messages, never raw exceptions. |
| Data at rest | The drift database relies on Android device encryption. No app-level encryption (no SQLCipher). Platform backup is off (AD-10). |
| Extension points | Features register into ordered registries (`state/registries/`, such as the onboarding step registry). Shell slots come from the slot ids in `ui/shell/registrations.dart`. A feature never edits another feature's screen to add itself. |
| Logging | `debugPrint`, debug builds only. No log files and no remote logging (AD-10). |
| UI toolkit | The Material library that ships with the pinned Flutter SDK, styled with a GymMane-derived theme in `ui/theme/`. |
| Licensing | GPLv3. Reused GymMane code keeps its headers. GymMane art (CC BY-SA 4.0) and Kharcha code (MIT) are attributed in `CREDITS.md`. |
| Tests | Every `domain/**/rules/` function has unit tests that use a fixed `Clock`. Repositories are tested against an in-memory drift database. |

## Stack

| Name | Version |
| --- | --- |
| Flutter (stable, pinned in CI) | 3.47.7 |
| Dart | bundled with Flutter 3.47.7 (`sdk: ^3.13.0`) |
| drift / drift_dev / drift_flutter | ^2.35.2 / ^2.35.1 / ^0.3.1 (`sqlite3_flutter_libs` only as the transitive `0.6.0+eol` stub, never a direct dependency) |
| SQLite (vendored amalgamation, built by the `sqlite3` hook) | 3.54.0 |
| build_runner | ^2.16.1 |
| flutter_lints / integration_test | ^6.0.0 / SDK |
| phosphoricons_flutter (bundled icons, MIT) | ^1.1.1 |
| flutter_riverpod | ^3.4.3 |
| intl / flutter_localizations | ^0.20.3 / SDK |
| archive / path_provider | ^4.5.2 / ^2.1.6 |
| file_picker / share_plus | ^13.1.0 / ^13.3.1 (newer APIs than GymMane's, so port the backup code rather than copy it) |
| uuid / crypto | ^4.6.0 / ^3.0.7 |
| Android minSdk / targetSdk / compileSdk | 24 / 36 / 36 |
| Kotlin Gradle plugin / AGP / Gradle | 2.4.0 / 9.1.0 / 9.3.1 |
| androidx.core (`NotificationCompat`, `NotificationManagerCompat`), declared with Gradle `strictly` | 1.18.0 (1.19+ needs compileSdk 37) |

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
  smsapp[(Default SMS app notifications)] --> nls[BankSmsListener Kotlin: raw only] --> pend[(PendingStore + mirror + seen-set)]
  mirror[smsSenderMirrorProvider] -- setSenderKeys --> pend
  pend --> ch[SmsChannel] --> drain[SmsImportNotifier.drain]
  paste[Paste SMS] --> repo
  manual[Manual entry] --> repo
  drain --> repo[TransactionRepository<br/>dedupe on sourceHash]
  parse[domain parseSms] --> drain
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
  main.dart    # composition root
  domain/      # <area>/{model,rules}/ for money, time, ledger, budget, game, parsing, settings, errors
  data/        # db/ (drift tables, migrations, schema snapshots), repositories/, errors/, sms/, backup/
  state/       # providers, notifiers, commands/, registries/, award_evaluator.dart
  ui/          # shell/ (registrations.dart), screens/, widgets/ (health_bar, xp_bar, award_medal), animation/, theme/
  l10n/        # app_en.arb + generated app_localizations*.dart (gen-l10n)
android/app/src/notify/   # BankSmsListener, PendingStore, SmsChannel + listener service and <queries> manifest; opted into by flavors
android/app/src/fdroid/   # the only v1 flavor overlay (includes notify)
third_party/sqlite/       # vendored SQLite amalgamation (AD-13)
.github/workflows/        # build.yml (on demand) and release.yml (v* tags), AD-13
test/                     # architecture_test.dart, domain/, data/, drift schema tests, fixtures/sms/<bankId>.yaml, fixtures/sender_normalisation.yaml
```

**Repository ownership:**
- `TransactionRepository`: transactions
- `CategoryRepository`: categories
- `BudgetRepository`: budgets, budget_limits, budget_resets
- `SenderRepository`: sender_rules
- `SettingsRepository`: settings
- `AwardRepository`: award_unlocks
- `BackupService`: whole-database export and import, under AD-11

**Environments:** there is no server, so the only environments are debug and release builds. The only v1 flavor is `fdroid` (F-Droid reproducible builds, plus GitHub Releases APKs), which includes SMS capture. Fastlane metadata follows GymMane's layout.

**Bootstrap:** done in Story 1.1 (`flutter create --platforms=android`). The code now owns the tree.

## Deferred

| Item | Why it can wait |
| --- | --- |
| Bank format rows and fixtures per bank | Data in AD-9's registry. The coverage test fixes what "covered" means, so the banks can be added in any order. |
| Encrypted backup | AD-11's `format` field allows a `format: 2` later. |
| Home-screen widget, budget alert notifications | Optional features. A widget must use AD-2's single disposable-snapshot exception. Background alerts must compute through `domain/` rules, never stored HP. |
| Migration to `material_ui` 1.0 (out of the SDK) | Stays on the SDK Material of pinned 3.47.7. Revisit when the Flutter pin moves to a release that deprecates the SDK library. |
| Additional languages | gen-l10n is in place, so translations are additive. |
| RCS bank messages | Google Messages posts notifications for them too, so they are captured when the sender name normalises to a valid `senderKey`. Branded sender names with spaces are dropped; paste covers them. Revisit if banks move alerts to RCS. |
| Android 15+ sensitive-notification redaction | Untrusted listeners get notifications that the system marks sensitive (mostly OTPs) redacted. A redacted message has an empty sender, so it is discarded at Match and can be pasted. Revisit if fixtures show real misses. |
| OEM battery managers unbinding the listener | The AD-9 component toggle recovers a listener whose binding the system has dropped. It can't help when the system still holds a binding to a killed process; the next system rebind does. A "keep BudgetMane running" help page per OEM can follow if users report gaps. |
| SMS-app notification title forms | A sender saved as a contact, or a title the SMS app rewrites, normalises to an invalid or unknown key and is dropped; paste covers it. The Story 3.8 device spike records the real forms in the shared vector. Revisit with its results. |
| Captures after a backup's date | Restoring an older backup loses SMS imports acked after it was taken (there is no inbox to rescan). The restore confirm copy says so; paste covers them. |
| UPI and bank app push notifications | Out of v1 scope (SMS app only). A later capture source would add a package allow-list and its own format rows. |
| Google developer verification | Started 2026-09-30 in four countries, with a global rollout in 2027 (no India date yet). Unregistered apps stay installable through the advanced flow. Registering the existing `applicationId` and key covers both F-Droid and GitHub, since F-Droid ships the developer-signed APK. Decide before the 2027 rollout. |
| Timezone travel edge cases | Local-time period math is the v1 rule (AD-6). Revisit if bars shift while users travel. |
| Recurring transactions, account transfers, an accounts entity | Not in Kharcha v1. If added, they must feed AD-5 through `Transaction` rows. |
| Google Play distribution (`play` flavor) | Post-v1 and a risk, not an additive step. Play's SMS policy forbids getting SMS data by "alternative methods", which covers notification access. A `play` flavor therefore does **not** opt into `src/notify/` and ships paste-only. Capture on Play would need the "SMS-based money management" exception, granted after review. That exception covers `READ_SMS`/`RECEIVE_SMS`, so taking it means amending AD-9 and AD-10 first. The flavor reuses the `applicationId` and key (AD-13). |
