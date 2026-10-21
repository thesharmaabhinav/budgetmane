---
epic: 3
title: 'Import from bank SMS'
lane: 'Lane B'
status: final
depends_on: 'Stories 3.0–3.4: Epic 1 🚦 Lanes-open (Story 1.6). Stories 3.5+: Epic 1 complete. Story 3.0 before 3.5 and 3.9.'
index: ../epics.md
---

# Epic 3: Import from bank SMS

The user imports transactions from bank SMS without typing them. This epic delivers:

- capturing bank SMS from the default SMS app's notifications (`fdroid` flavor, no SMS permission) and pasting an SMS (every build)
- confident parses auto-added, and the rest waiting in the Inbox review queue, with dedupe and tombstones
- the Senders screen
- an SMS capture onboarding step with notification-access and restricted-settings guidance and a paste fallback
- auto-add and SMS capture settings

**Release:** `v0.3` (dogfood point)

**Story order:** Stories 3.0–3.4 are pure Dart and repository work that can start at Epic 1's 🚦 Lanes-open milestone; Story 3.0 must land before Stories 3.5 and 3.9, which write `capturedAt`. Stories 3.5–3.10 need Epic 1 merged. Story 3.8 may run before Stories 3.1–3.7: it seeds the shared sender vector and depends on no Dart parsing code. **Device stories (3.8–3.10)** need Kotlin skills and an Android 13+ test device that can install a sideloaded APK. **Flex rule:** if they are blocked, Lane B can pull Epic 5, or Epic 6's Stories 6.1–6.3, ahead of them. Story 3.12 is deferred and outside this epic's definition of done. Notification access is granted from system Settings, so device tests need no SMS permission; an emulator can drive them with `adb emu sms send`.

**FRs covered:** FR6, FR7, FR8, FR9, FR10, FR11, FR12, FR13, FR14, FR15, FR18, FR36 (SMS step, auto-add), FR37 (auto-add, SMS capture)
**UX-DRs covered:** 13, 16 (Inbox badge), 18 (SMS step, restricted settings), 25, 26, 30 (Senders), 33 (review empty, importing, SMS capture off/restricted), 34 (review swipe), 35 (Approve), 40–41 (review rows, badge, import announcement)

**Definition of done for every UI story in this epic:** UX-DR36 (motion), UX-DR38 (voice and l10n — no string literals in `ui/`), UX-DR40 (TalkBack labels), UX-DR42 (`Semantics`), UX-DR43 (color never the only signal), UX-DR44 (200% font scale), UX-DR46 (focus order, sheet focus trap), and UX-DR47 (contrast). l10n keys are prefixed `sms*`.

---

### Story 3.0: Captured time and game time

As a developer,
I want an immutable `Transaction.capturedAt` and one game-time rule in `terms.dart`,
So that an SMS drained late is judged on when it arrived, and no period is scored before its grace ends.

**Requirements:** FR31 (grace); AD-8 (Inputs, Immutable inputs, Game time, Grace), AD-12, AD-2
**Shared files:** `lib/domain/ledger/model/transaction.dart`, `lib/data/db/**` (transactions table, `app_database.dart`), `drift_schemas/**`, generated migration tests, `lib/data/repositories/transaction_repository.dart`, `lib/domain/game/rules/terms.dart`, `lib/domain/game/rules/period_status.dart`
**Must land before:** Stories 3.5 and 3.9.

**Acceptance Criteria:**

**Given** the `transactions` table
**When** this story lands
**Then** it gains a nullable `capturedAt INTEGER` column (UTC epoch ms), `schemaVersion` goes from 1 to 2 through `dart run drift_dev make-migrations`, and the schema snapshot and generated migration test are committed
**And** existing rows keep `capturedAt = null`, and no table is dropped or recreated

**Given** `Transaction`
**When** it is built
**Then** it has `capturedAt: int?`, included in equality and `hashCode`
**And** `TransactionRepository`'s update path never changes `capturedAt`, `createdAt` or `origin`; a test edits a row and asserts all three are unchanged

**Given** a manual entry or a paste
**When** it is created
**Then** `capturedAt` is null; only Story 3.9's captured import and Story 3.5's claim ever set it

**Given** `gameTime(t)` in `domain/game/rules/terms.dart`
**When** it is called
**Then** it returns `t.capturedAt ?? t.createdAt`, and it is the only definition of game time

**Given** `survivalHp`
**When** it builds the survival ledger
**Then** it keeps rows with `gameTime(t) < graceEnd(period)` (previously `createdAt`)
**And** a test shows a debit with `capturedAt` inside an overspending period and `createdAt` after `graceEnd` still counts, so the period is not survived
**And** a test shows a manual back-dated debit created after `graceEnd` still changes HP but not survival

**Given** a period whose grace window has not ended
**When** it is judged
**Then** `periodStatus` returns `inGrace` (pending), `isSurvived` is false, `periodStreak` skips it, and the doc comments call this "pending" per AD-8; a test asserts the status leaves `inGrace` exactly at `graceEnd`
**And** "day logged" still uses `createdAt` (the `terms.dart` header says so)

**Given** `GameSnapshot`
**When** its field test runs
**Then** transactions carry `capturedAt`

---

### Story 3.1: Sender normalization

As a developer,
I want one pure `normalizeSender` function with a shared test vector,
So that Dart and Kotlin agree on which bank a message came from.

**Requirements:** AD-9 (Normalisation, Shared vector)
**Shared files:** `lib/domain/parsing/rules/sender.dart`, `test/fixtures/sender_normalisation.yaml`

**Acceptance Criteria:**

**Given** `normalizeSender(raw)` in `domain/parsing/rules/sender.dart`
**When** it runs
**Then** it trims, uppercases, and strips the operator prefix `^[A-Z]{2}-` and the TRAI suffix `-[PSTG]$`, so `VM-HDFCBK-T` becomes `HDFCBK`

**Given** a normalized `senderKey`
**When** it does not match `^[A-Z0-9-]{3,25}$` (for example `+919876543210`)
**Then** it is reported invalid, and a captured message is ignored (a paste still accepts it, per Story 3.5)

**Given** a helper `isPromotional(raw)`
**When** the raw header, trimmed and uppercased, ends in `-P`
**Then** it returns true, so Dart drops the message before parsing (`vm-hdfcbk-p ` counts as promotional)

**Given** `test/fixtures/sender_normalisation.yaml`
**When** the Dart test runs it
**Then** every case passes, including `HDFCBK`, `VM-HDFCBK-T`, `JM-SBIINB-S`, `VM-123456-P`, `vm-hdfcbk-p `, and `+919876543210`
**And** the file format is plain YAML (input, expected key or invalid, promotional flag) so the Kotlin test in Story 3.8 can read it

---

### Story 3.2: Bank registry

As a developer,
I want a single data registry of supported Indian banks with a coverage test,
So that adding or verifying a bank is a data change, never new code.

**Requirements:** FR7 (seeded senders source), FR8, NFR5; AD-9 (Bank registry, `FormatRow`)
**Shared files:** `lib/domain/parsing/model/banks.dart`, `lib/domain/parsing/model/format_row.dart`, `test/domain/parsing/bank_coverage_test.dart`

**Acceptance Criteria:**

**Given** `FormatRow` in `domain/parsing/model/format_row.dart`
**When** it is defined
**Then** it is the only definition of a bank format (pattern, direction, field groups, confidence) and bank formats are data rows, never per-bank functions

**Given** `domain/parsing/model/banks.dart`
**When** it is populated
**Then** it lists every bank on the RBI list of scheduled commercial banks (public sector, private sector, small finance, payments, and foreign banks with Indian retail operations), and the file header records that list's publication date and its number of entries
**And** each bank has `bankId`, name, zero or more `senderKey`s, and `coverage`; every bank starts at `coverage: generic`, with optional format rows
**And** a test asserts the number of banks equals the count recorded in the header

**Given** a `senderKey` in the registry
**When** it is added
**Then** a comment cites its source (the bank's published sender IDs or a real redacted sample); a bank with no sourced key is listed with no keys rather than a guessed one

**Given** the coverage test
**When** a bank is marked `verified`
**Then** the test fails unless `test/fixtures/sms/<bankId>.yaml` has at least one debit and one credit fixture (covering both `-T` and `-S` headers where the bank uses both), each asserting amount, direction, and confidence band

**Given** the registry
**When** two banks declare the same `senderKey`
**Then** a test fails

---

### Story 3.3: SMS parser

As a developer,
I want `parseSms` ported from Kharcha as one pure function with fixtures,
So that bank messages turn into amounts, directions, categories, and confidence the same way everywhere.

**Requirements:** FR8, FR10 (threshold), FR18 (slug output); AD-9 (Parsing); NFR5, NFR6
**Shared files:** `lib/domain/parsing/rules/parse_sms.dart`, `lib/domain/parsing/model/parsed_sms.dart`, `test/fixtures/sms/generic.yaml`

**Acceptance Criteria:**

**Given** `parseSms(senderKey?, body, registry)` in `domain/parsing/rules/`
**When** it runs
**Then** it tries the sender's bank format rows first (skipped when `senderKey` is null), then the generic patterns, and the first match wins
**And** it returns a `ParsedSms` with `Money` amount (INR minor units unless the message states another currency), direction, merchant, category **slug**, and confidence in 0–1, or null when nothing matches

**Given** a message whose currency token isn't a recognized ISO-4217 code or a known alias (₹, Rs., INR, US$, and so on)
**When** it is parsed
**Then** `parseSms` returns null and never throws

**Given** a match whose amount is 0, or whose merchant is empty
**When** it is parsed
**Then** an amount of 0 returns null, and an empty merchant falls back to the sender's bank name (or "Unknown" with no bank), so `importSms` never receives an invalid transaction

**Given** `autoAddThreshold`
**When** it is referenced
**Then** it is the constant 0.9, defined once in `domain/parsing/rules/`

**Given** Kharcha's seven parser tests (`kharcha/mobile/test/parser.test.mjs`)
**When** they are ported to Dart fixtures
**Then** all pass with the same amounts and directions, and the MIT origin is credited in `CREDITS.md`

**Given** the generic fixture floor in `test/fixtures/sms/generic.yaml`
**When** tests run
**Then** at least one debit and one credit fixture pass for each format: UPI, card, NEFT/IMPS, and ATM
**And** amounts with commas, "Rs.", "INR", and "₹" prefixes, and paise all parse to exact minor units

**Given** a non-transactional message (OTP, balance-only, promotional text)
**When** it is parsed
**Then** it returns null

---

### Story 3.4: Sender rules

As a developer,
I want sender rules reconciled from the registry by a pure function and written by one repository,
So that seeded senders appear once and removed senders never come back.

**Requirements:** FR7; AD-9 (Sender rules); AD-3
**Shared files:** `lib/domain/parsing/model/sender_rule.dart`, `lib/domain/parsing/rules/reconcile_sender_rules.dart`, `lib/data/repositories/sender_repository.dart`, app-start hook

**Acceptance Criteria:**

**Given** `reconcileSenderRules(registry, rules)`
**When** it runs
**Then** it returns only the registry `senderKey`s that have no rule at all; a key whose rule is disabled already has a rule, so it is never returned and never re-added

**Given** `SenderRepository.applyRegistry()`
**When** it runs at app start
**Then** it inserts the additions as `origin = registry` and is idempotent across restarts
**And** it is the only writer of `sender_rules`

**Given** a rule
**When** `SenderRepository.remove(senderKey)` is called
**Then** it sets `disabledAt`, and later `applyRegistry()` calls never re-enable it

**Given** a user-added sender
**When** `SenderRepository.addUser(rawSender)` is called
**Then** the input is normalized with `normalizeSender`, rejected if invalid, and stored as `origin = user`
**And** if a rule with that key already exists, a disabled rule is re-enabled (its `disabledAt` cleared) and an active one is left as is and reported as already added, so the UNIQUE constraint is never hit

**Given** registry changes in a future release
**When** they ship
**Then** they reach users through `applyRegistry()`, never through a drift migration

---

### Story 3.5: Paste an SMS

As a user,
I want to paste a bank SMS and have it land in my Inbox for review,
So that I can import transactions on any build, even without SMS capture.

**Requirements:** FR12, FR13, FR18; AD-9 (Importing: paste, Body normalisation, Content match), AD-8 (`capturedAt` on claim); UX-DR25 (Inbox shell), UX-DR26
**Shared files:** Inbox tab registration, `lib/ui/screens/inbox/**`, `lib/ui/screens/paste_sms_sheet/**`, `transaction_repository.dart` (`importSms` path), `lib/domain/parsing/rules/normalize_body.dart`, `lib/state/sms/**`
**Depends on:** Story 3.0

**Acceptance Criteria:**

**Given** the Inbox tab is registered
**When** the user opens it
**Then** it lists review transactions newest first, with "Paste SMS" as a `button-secondary` in the app bar

**Given** the user taps "Paste SMS"
**When** the clipboard holds text
**Then** the Paste SMS sheet opens with the message field prefilled, plus a sender field
**And** when the clipboard is empty or holds no text, the sheet opens with an empty message field focused

**Given** a pasted message that parses
**When** the user submits
**Then** a transaction is stored with `origin = paste`, `status = review`, `rawBody`, the raw `sender`, and its `senderKey` (null when the sender is empty or invalid, in which case only generic patterns are used)
**And** `occurredAt = now` (FR13); the review card shows the date, and Edit can change it before approval, so an old message can be moved to the right period
**And** `sourceHash = sha256("paste\n" + trimmedUppercasedRawSender + "\n" + normalizeBody(body))`
**And** `normalizeBody` is one pure function in `domain/parsing/rules/` that trims, converts line endings to `\n` and collapses every whitespace run to one space; both hashes and every content match use it, and `rawBody` keeps the raw text

**Given** a pasted message with a valid `senderKey`
**When** an existing row of any origin and status has the same `senderKey` and the same normalized body
**Then** no row is created, and the user is told "Already in your Inbox." when that row is in review, or "Already imported." otherwise
**And** a paste with a null `senderKey` is matched by `sourceHash` only, so pasting the same text from the same sender twice still creates one row

**Given** a captured message reaches `importSms` (`origin = sms`) with a new `sourceHash`
**When** an unclaimed paste row has the same `senderKey` and normalized body
**Then** no row is created, and the paste row is claimed: its `sourceHash` is replaced with the captured message's `sourceHash`, and its `capturedAt` is set to `min(receivedAtMs, now)` when null; `origin`, `status` and every other column are kept, so one paste absorbs at most one captured message
**And** a paste row is unclaimed while its `sourceHash` still equals the paste hash recomputed from its `sender` and `rawBody`
**And** captured messages are paired in drain order (`id` order) against candidate paste rows in `(createdAt, id)` order

**Given** two captured messages with the same `senderKey` and body but different `receivedAtMs`
**When** they are imported
**Then** two rows are created; `sourceHash` is the only duplicate check between captured messages
**And** `importSms` tests, which call it directly without the SMS channel, cover: paste twice; paste after a captured import; a captured import after a paste; two identical captured messages after one paste (one is absorbed, one becomes a new row); two identical captured messages with no paste (two rows); a captured message whose notification text differs from the pasted text only in whitespace (it still claims the paste row); and an ignored row that stays ignored

**Given** a parsed category slug
**When** it is resolved through `CategoryRepository`
**Then** an unknown or archived slug falls back to `transfers` (which can't be archived, per Story 1.9)

**Given** a pasted message that doesn't parse
**When** the user submits
**Then** a localized message explains it couldn't be read, and nothing is stored

**Given** transactions in review
**When** totals and bars are computed
**Then** they are unchanged (shared `isCounted`)

---

### Story 3.6: Review queue

As a user,
I want to approve, edit, or ignore each parsed SMS in my Inbox,
So that only transactions I trust count toward my budgets.

**Requirements:** FR11 (tombstones), FR14, FR15; AD-9 (approve, tombstones); UX-DR13, UX-DR16 (Inbox badge), UX-DR19 (`reviewPrompt`), UX-DR20 (raw SMS, imported delete), UX-DR25, UX-DR33 (review empty), UX-DR34 (review swipe), UX-DR35 (Approve), UX-DR37, UX-DR40 (review rows, badge)
**Shared files:** `lib/ui/widgets/review_card.dart`, `lib/ui/screens/inbox/**`, `lib/ui/screens/transaction_sheet/**` (imported rows), Home `reviewPrompt` slot, Inbox badge stream

**Acceptance Criteria:**

**Given** a review transaction
**When** its review card renders
**Then** it shows the parsed merchant, amount, date, category, and a confidence hint, the raw SMS in a monospace `surface-raised-2` block, and Approve (`button-primary`) beside Edit and Ignore (`button-secondary`), all at least 48dp

**Given** a review card
**When** the user taps Approve
**Then** `status` becomes `manual`, a light haptic fires, and totals (and any bars) update on the next render

**Given** a review card
**When** the user taps Edit
**Then** the Transaction sheet opens with the raw SMS shown, and Save stores the edits and approves the row

**Given** a review card
**When** the user taps Ignore
**Then** `status` becomes `ignored`, the card leaves, and an Undo snackbar (8s) can restore it to `review`
**And** ignored rows stay findable under All transactions → Ignored

**Given** an imported row (non-null `sourceHash`)
**When** the user deletes it from the Transaction sheet
**Then** it is set to `ignored` instead of being removed, and the snackbar reads "Ignored. It won't come back."

**Given** review items exist
**When** the nav pill and Home render
**Then** the Inbox tab shows a badge count (TalkBack: "Inbox, 3 messages need review") and Home's `reviewPrompt` slot shows "3 messages need a look. Review ›"
**And** both strings are ARB plurals ("1 message needs a look."), and the badge follows Story 1.6's 0 and 99+ rules

**Given** the queue is empty
**When** Inbox renders
**Then** it shows "All clear." with Paste SMS still available

**Given** a review card
**When** the user swipes it
**Then** labeled Approve and Ignore buttons are revealed; nothing happens on release

---

### Story 3.7: Senders screen

As a user,
I want to see which SMS senders BudgetMane reads and add or remove them,
So that I control exactly which messages are imported.

**Requirements:** FR7; UX-DR30 (Senders)
**Shared files:** You section registration, `lib/ui/screens/senders/**`

**Acceptance Criteria:**

**Given** the You screen
**When** it renders
**Then** a Senders entry is shown as a registered You section

**Given** the Senders screen
**When** it renders
**Then** it lists active seeded senders (with bank name) and user-added senders, grouped, with removed ones hidden

**Given** the user removes a sender
**When** they confirm
**Then** the rule's `disabledAt` is set, it disappears, and it never reappears after restarts or registry updates
**And** that sender's existing transactions, including any still in review, are left as they are for the user to approve or ignore

**Given** the user adds a sender
**When** the input normalizes to a valid key
**Then** it is saved as a user sender (or re-enabled, or reported as already added, per Story 3.4); when invalid, an inline localized message explains why

**Given** a sender has just been added or re-enabled
**When** the add action completes
**Then** a snackbar says new messages from that sender will be captured from now on, and older ones can be pasted
**And** the capture filter picks up the change through Story 3.9's sender-key sync, with no call from this screen

---

### Story 3.8: SMS notification listener and flavor

As a developer,
I want a raw-only Kotlin notification listener in a flavor-gated source set that buffers bank SMS for Dart, with capture state exposed to Dart,
So that BudgetMane imports bank SMS without any SMS permission, stores nothing it doesn't need, and Dart owns all parsing.

**Requirements:** FR6; AD-9 (Shared vector, Listener, Kotlin channel, Flavors, Availability, Settings navigation), AD-10 (Platform backup, Enforcement), AD-13 (Local gate), AD-2 (native capture state)
**Shared files:** `android/app/src/notify/**`, `android/app/src/main/**` (`budgetmane/platform` channel, backup XML), `android/app/build.gradle.kts` (`notifyFlavors`, `BuildConfig.HAS_NOTIFY`, manifest check, `androidx.core` pin), `lib/data/sms/sms_channel_client.dart`, `lib/data/platform/platform_channel_client.dart`, `lib/state/sms/sms_capture_available_provider.dart`, `lib/state/sms/sms_import_notifier.dart` (created here: settings navigation and recovery only; Story 3.9 adds draining), `lib/domain/parsing/rules/classify_sms_capture.dart`, `lib/domain/settings/model/app_settings.dart`, `test/fixtures/sender_normalisation.yaml`, `.github/workflows/build.yml`
**Device story:** needs a real Android device with Google Messages, one OEM SMS app, and API 35 and 36 images.
**May start before Stories 3.1–3.7.**

**Acceptance Criteria:**

*Device spike (first task)*

**Given** a real device and emulator images
**When** the spike runs before the listener code is final
**Then** for Google Messages and at least one OEM SMS app it records, per app and API level: whether bank SMS use `MessagingStyle`; the sender name or title form shown for a DLT header (for example `VM-HDFCBK-T`, `HDFCBK`, a saved contact name); whether incoming messages ever have a null sender Person or one equal to `style.user`; and how `Notification.when` changes when the notification is re-posted
**And** each recorded title form is added to `test/fixtures/sender_normalisation.yaml` as a notification-title case
**And** the component-toggle rebind is tested on API 35 and 36: the back-to-back disable+enable keeps notification access and the listener reconnects, and a deliberate gap test (disable, trigger a package change, then enable) confirms the revocation AD-9 guards against; one image at API ≤ 29 and one at API 33 or 34 confirm the toggle rebinds there too
**And** the findings go in the story's spike notes; if any finding contradicts AD-9 (the MessagingStyle contract, or the toggle not rebinding), development stops and a correct-course on AD-9 is raised instead of a code workaround

*Shared vector*

**Given** `test/fixtures/sender_normalisation.yaml` does not exist yet
**When** this story lands
**Then** it creates it in Story 3.1's format (input, expected key or invalid, promotional flag) with the AD-9 cases (`HDFCBK`, `VM-HDFCBK-T`, `JM-SBIINB-S`, `VM-123456-P`, `vm-hdfcbk-p `, `+919876543210`), the near-miss negatives (`HDFCBKX`, `AXHDFCBK1`) and the spike's title forms; Story 3.1 adds the Dart test over the same file

*Listener*

**Given** `BankSmsListener` in `android/app/src/notify/kotlin/`, in the app's default process
**When** a notification is posted
**Then** it is considered only when its package equals `Telephony.Sms.getDefaultSmsPackage()` (cached, refreshed at most once a minute) and it isn't a group summary; when the default package is null, or anything else is posted, it is discarded unread and never logged
**And** the `src/notify/` manifest declares `<queries>` for the `android.intent.action.SENDTO` intent with the `smsto` data scheme (a query for the `SMS_DELIVER` receiver does not make the SMS app visible; Story 3.8 spike)

**Given** one pure Kotlin function that extracts messages from a plain data class filled from the `StatusBarNotification`
**When** the notification has a `NotificationCompat.MessagingStyle`
**Then** each message yields `{address, body, receivedAtMs}` from its sender Person's name, its text and its own timestamp, and a message whose sender Person is null or equals `style.user` is skipped as the device user's own
**And** without a messaging style, `address` is `EXTRA_TITLE`, `body` is `EXTRA_BIG_TEXT` (else `EXTRA_TEXT`), and `receivedAtMs` is the time the listener first saw that `(sbn.key, address, body)`, taken from `Notification.when` (or `postTime` when `when` is 0) on that first sighting and reused on every re-post

**Given** the seen-set (last 500 kept messages, keyed by `(address, body, receivedAtMs)` for messaging-style messages and by `(sbn.key, address, body)` with its first-seen `receivedAtMs` for the rest)
**When** a message is already in it
**Then** it is skipped, so a re-post is stored once and hashes the same

**Given** an extracted message
**When** it is matched
**Then** it is kept only when the Kotlin port of `normalizeSender(address)` is a valid `senderKey` exactly equal to one in the mirror, and its body is at most 4000 characters; there is no parsing and no `-P` filtering

*Store and mirror*

**Given** `PendingStore`
**When** it is used
**Then** it is one process-wide object holding the pending messages, the mirror and the seen-set in `noBackupFilesDir`, loaded before the listener handles any post; every operation (append, fetch, ack, clear, mirror replace, seen-set update) runs under one lock, and each change is written atomically (temp file + rename) before the lock is released
**And** kept messages get a monotonically increasing 64-bit `id` within an `epoch`, a random 64-bit value regenerated only when the store file is missing or unreadable; ids are never reused within an epoch
**And** an exact `(address, body, receivedAtMs)` already pending is skipped, and beyond 2000 messages the oldest are dropped and added to `dropped`

**Given** the mirror
**When** `setSenderKeys(keys)` replaces it
**Then** pending messages are never deleted, an empty mirror keeps nothing new, and a replacement that adds a key re-runs the Connect pass

**Given** `clearPending()`
**When** it is called
**Then** it empties the pending messages and resets `dropped` but keeps the seen-set and the `epoch`

*Connect and recovery*

**Given** the listener connects (access just granted, a rebind, or a toggle)
**When** `onListenerConnected` runs
**Then** `getActiveNotifications()` goes through the same path, and a process-wide `connected` flag is set (cleared in `onListenerDisconnected`)

**Given** `recoverListener()`
**When** it is called
**Then** it acts only when access is enabled, `connected` has been false for at least 10 s since process start, and no toggle ran in the last minute
**And** it disables then re-enables the listener component with `setComponentEnabledSetting(…, DONT_KILL_APP)` back to back in one synchronous method, with the enable in a `finally`; `requestRebind` is not used

*Channels*

**Given** `SmsChannel` (MethodChannel `budgetmane/sms`)
**When** Dart calls it
**Then** `fetchPending(afterId, limit)` returns `{epoch, messages, more, dropped}` with raw `{id, address, body, receivedAtMs}` where `id > afterId`, ordered by `id`, at most 500
**And** `ack(epoch, ids)` removes exactly those ids and `ackDropped(epoch, n)` subtracts `min(n, dropped)`; both are no-ops on a stale `epoch`
**And** `clearPending()`, `setSenderKeys(keys)` and `recoverListener()` behave as above
**And** `status()` returns `{listenerEnabled, listenerConnected, apiLevel, lowRam, hasDefaultSmsApp}`, with `listenerEnabled` from `NotificationManagerCompat.getEnabledListenerPackages`, `lowRam` from `ActivityManager.isLowRamDevice()` and `hasDefaultSmsApp` from `getDefaultSmsPackage() != null`
**And** `openAccessSettings()` tries `ACTION_NOTIFICATION_LISTENER_DETAIL_SETTINGS` (API 30+), then `ACTION_NOTIFICATION_LISTENER_SETTINGS`, then the app details page, each guarded against a missing activity; `openAppDetails()` opens app info
**And** `budgetmane/sms_events` emits a tick when a message is stored while an engine is attached, and every failure returns a channel error instead of crashing

**Given** the `budgetmane/platform` MethodChannel in `src/main/`
**When** Dart asks whether this build has SMS capture
**Then** it returns `BuildConfig.HAS_NOTIFY`, generated from the Gradle `notifyFlavors` list; there is no Dart list of flavors and no inference from a missing plugin

*Availability and settings navigation*

**Given** `classifySmsCapture(flavorHasNotify, status)` in `domain/parsing/rules/` and `smsCaptureAvailableProvider`
**When** they are read
**Then** the state is `unavailable` with a reason (`noNotifyFlavor`; `lowRamLegacy` when `lowRam` and `apiLevel ≤ 29`; `noDefaultSmsApp`), `available` when `listenerEnabled`, else `off`
**And** the provider is the only holder of the state and re-derives it on app resume, on return from Settings and after any channel error

**Given** `SmsImportNotifier` (created here)
**When** the app starts or resumes
**Then** it calls `recoverListener()`
**And** `openSmsCaptureSettings()` sets `notificationAccessAsked` and calls `openAccessSettings()`, and `openAppDetails()` opens app info; they are the only routes to Settings
**And** a temporary debug-only trigger (stripped from release builds) lets the developer call `openSmsCaptureSettings()` before Story 3.10 adds the UI

**Given** `AppSettings`
**When** this story lands
**Then** `lastScanAt`, `rescanAfterRestore`, `smsPermissionAsked` and `smsRationaleSeen` are removed, `notificationAccessAsked` (default false) is added, and a test shows stale keys in the `settings` table are ignored

*Build and manifest (AD-10)*

**Given** `build.gradle.kts`
**When** this story lands
**Then** `smsFlavors` is renamed `notifyFlavors`, `fdroid` is in it, flavors in it get the `src/notify/` source set and `HAS_NOTIFY = true`, and `androidx.core` is pinned to 1.18.0 with Gradle `strictly` (compileSdk 36)

**Given** every release manifest
**When** it is merged
**Then** it sets `android:allowBackup="false"`, `android:dataExtractionRules` and `android:fullBackupContent`, and those XML files carry explicit `<exclude>` rules for every domain in `<cloud-backup>`, `<device-transfer>` and `<cross-platform-transfer>`
**And** the `fdroid` release manifest declares the listener service guarded by `BIND_NOTIFICATION_LISTENER_SERVICE`, the `SENDTO smsto` `<queries>` entry, and no SMS permission

**Given** `verify<Variant>Permissions`
**When** a release build runs
**Then** it fails when a merged release manifest contains `INTERNET` or any SMS permission (`READ_SMS`, `RECEIVE_SMS`, `SEND_SMS`, `RECEIVE_MMS`, `RECEIVE_WAP_PUSH`); lacks the platform-backup settings (it reads the referenced XML, not just the attribute); declares a `BIND_NOTIFICATION_LISTENER_SERVICE` service in a flavor outside `notifyFlavors`; or is in `notifyFlavors` and lacks the `SENDTO smsto` `<queries>` entry
**And** `build.yml`'s mutation test proves each of those checks still fails the build
**And** the `deferred-work.md` Auto Backup item from Story 1.1 is closed

*Tests and gate*

**Given** the Kotlin JVM tests (no Robolectric)
**When** they run
**Then** they read `test/fixtures/sender_normalisation.yaml` and the Kotlin `normalizeSender` port agrees with every case, including near-miss negatives and title forms
**And** they cover extraction for a `MessagingStyle` notification, a null or self sender (skipped), a plain notification, a group summary (skipped), and a re-post with a changed `when` (same `receivedAtMs`, stored once)
**And** they cover `PendingStore`: id monotonicity, epoch regeneration on an unreadable file, stale-epoch `ack`/`ackDropped` no-ops, the 2000 cap and `dropped`, `clearPending` keeping the seen-set and epoch, and a mirror replacement that never deletes pending

**Given** this story touches `android/`
**When** it is marked done
**Then** `flutter analyze` (zero issues), `flutter test`, the Kotlin JVM tests and `flutter build apk --release --flavor fdroid` have passed locally

**And** a device test matrix covers an F-Droid-style install, a sideloaded install on Android 13+ (restricted-settings path), Google Messages and one OEM SMS app, the conversation open when the SMS arrives (missed, documented), and a reboot (listener reconnects, or `recoverListener()` rebinds it)

---

### Story 3.9: Import captured SMS

As a user,
I want bank SMS that arrive to land in BudgetMane on their own,
So that new spending shows up without typing.

**Requirements:** FR6, FR9, FR10, FR11; AD-9 (Mirror, Draining, Importing), AD-8 (`capturedAt`, Late SMS), AD-11 (`restoringProvider` guard); UX-DR25 (progress, result), UX-DR33 (importing), UX-DR41 (import announcement)
**Shared files:** `lib/state/sms/sms_import_notifier.dart` (adds draining), `lib/state/sms/sms_sender_mirror_provider.dart`, Home and Inbox pull-to-refresh, app lifecycle hook
**Depends on:** Stories 3.0, 3.3, 3.4, 3.5, 3.8
**Device story:** needs an Android 13+ test device or emulator.

**Acceptance Criteria:**

*Sender mirror*

**Given** `smsSenderMirrorProvider`, the only caller of `setSenderKeys`
**When** onboarding is done
**Then** it pushes the active `SenderRule` keys when `readSms` is on, else an empty set (Story 3.10 adds the during-onboarding rule)
**And** it pushes only from loaded data, never from a loading or error state, and pushes again on every later emission, including the first after the database provider is invalidated
**And** a test cold-starts with messages pending and asserts no empty push precedes the loaded push and the pending messages survive

*Draining*

**Given** `SmsImportNotifier.drain()`
**When** a drain is already running, or a call is guarded out while `restoringProvider` is true
**Then** no second drain starts, a rerun flag is set, and one more drain runs when the current drain or the restore ends
**And** the single-flight lock can be awaited and held by `BackupService` (Story 6.4)

**Given** a drain is triggered
**When** `readSms` is off, capture is not `available`, onboarding isn't done, or `restoringProvider` is true
**Then** it returns without calling the channel, and the guard is re-checked before each page

**Given** pending messages
**When** they are drained
**Then** each drain starts at `afterId = 0`, advances `afterId` to the last id of each page, and loops while `more`
**And** a message is dropped when its header ends in `-P`, its `senderKey` is invalid, or its `senderKey` is not an active `SenderRule` at drain time (the drain, not the mirror, is the authority)
**And** a parse that returns null or fails domain validation (`DomainError`) is unparsed
**And** the rest are stored by `importSms` with `origin = sms`, `occurredAt = receivedAtMs`, `capturedAt = min(receivedAtMs, now)`, `sourceHash = sha256(utf8("sms\n" + senderKey + "\n" + normalizeBody(body) + "\n" + receivedAtMs))` with `receivedAtMs` in base-10 ASCII, and `status = auto` when `autoAdd && confidence ≥ 0.9`, else `review`

**Given** a page
**When** it has been processed
**Then** `ack(epoch, ids)` acks only processed messages (inserted, claimed, already present by `sourceHash`, dropped or unparsed)
**And** a message whose repository write throws a `DataError` is failed: logged in debug builds, left un-acked and retried on the next drain
**And** a page with zero processed messages ends the drain without setting the rerun flag

**Given** a captured message
**When** it is imported
**Then** `importSms` applies Story 3.5's checks (`sourceHash`, then the unclaimed-paste claim in `id` order) and nothing more

**Given** the same message is captured again (a re-post, or still on screen at a rebind)
**When** it is drained
**Then** no duplicate row is created and no ignored row changes status

**Given** a debit received inside a period and drained after that period's grace window has ended
**When** the period is judged
**Then** it counts on its `capturedAt` (Story 3.0), so a late drain can't turn an overspent period into a survived one

*Triggers and UI*

**Given** app start (after the first mirror push; after `recoverOnLaunch` once Story 6.4 lands), app resume, an `sms_events` tick, or pull-to-refresh on Home or Inbox
**When** capture is `available`
**Then** a drain runs; a linear progress bar shows under the app bar while it runs longer than 300ms; when it imported something, a snackbar shows "4 added · 2 to review"; a pull-to-refresh with nothing new shows "Nothing new"
**And** TalkBack announces a non-empty result once as a sentence

**Given** `dropped` is greater than zero
**When** a drain returns it
**Then** a one-time snackbar says some messages were missed while the app was closed for a long time and can be pasted, and after it is shown `ackDropped(epoch, n)` is called with the count shown

**Given** notification access is revoked
**When** the channel returns an error
**Then** the drain stops, the progress bar clears, already-imported rows stay, and `smsCaptureAvailableProvider` re-derives `off`; the drainer never sets the state itself

---

### Story 3.10: SMS onboarding and settings

As a new user,
I want onboarding to turn on SMS capture and auto-add, with clear help when Android restricts it,
So that my bank SMS start landing from day one, or I fall back to paste.

**Requirements:** FR36 (SMS step, auto-add), FR37 (auto-add, SMS capture); AD-3 (onboarding command), AD-9 (Mirror during onboarding, Clearing, Availability, Restricted settings, Draining triggers, `applyRegistry` in onboarding); UX-DR18, UX-DR33 (SMS capture off/restricted/unavailable)
**Shared files:** onboarding-step registration, Settings additions, `lib/ui/widgets/sms_capture_card.dart`, Home empty-state action
**Depends on:** Story 3.9
**Device story:** needs an Android 13+ test device with a sideloaded APK.

**Acceptance Criteria:**

**Given** onboarding on a flavor with `src/notify/`
**When** it reaches the registered SMS step (after default currency, before theme)
**Then** it explains in one short paragraph that BudgetMane reads only bank SMS notifications from known senders and nothing leaves the phone, offers "Turn on SMS capture" (Story 3.8's `openSmsCaptureSettings()`), and offers an auto-add toggle (default on), with paste explained as the alternative
**And** the debug-only trigger from Story 3.8 is removed
**And** tapping "Turn on SMS capture" sets `readSms` in the onboarding draft; from then until the onboarding command commits or onboarding is abandoned, whatever step is showing, `smsSenderMirrorProvider` pushes the registry-derived keys, and otherwise an empty set, so SMS arriving during onboarding are buffered

**Given** the user returns from Settings
**When** capture is `available`
**Then** the step shows "SMS capture is on" and continues

**Given** the API level is ≥ 33, `notificationAccessAsked` is true, and capture is still `off`
**When** the step, the Inbox card or Settings renders
**Then** it shows step-by-step "Allow restricted settings" guidance with an "Open app settings" button, and the user can continue with paste and is never blocked

**Given** capture is `unavailable`
**When** onboarding, Inbox or Settings renders
**Then** for `noNotifyFlavor` (from `budgetmane/platform`) the SMS step is not registered and Inbox explains that this build imports by paste only
**And** for `lowRamLegacy` or `noDefaultSmsApp` the SMS step and the Inbox card explain that reason in one sentence and offer paste

**Given** the user finishes onboarding
**When** the onboarding command commits
**Then** the settings writes (`readSms`, `autoAdd`, `onboardingDone`) and `SenderRepository.applyRegistry()` run in the same `db.transaction`; the command never calls the channel, and `smsSenderMirrorProvider` switches from the draft keys to the active rules on the next emission
**And** if capture is `available`, the commit triggers a drain; when it imported anything (messages buffered during onboarding or still on screen), its result ("3 added · 1 to review") is shown before Home, and otherwise Home opens with "New bank SMS will land here as they arrive."

**Given** Settings
**When** the user toggles auto-add or SMS capture
**Then** the setting persists; turning SMS capture on when access is `off` opens the access settings, and on return with access enabled a drain runs
**And** turning SMS capture off is a settings command that writes `readSms = false` and calls `SmsChannel.clearPending()` (its only caller); the mirror then pushes an empty set, so nothing new is buffered, and the row explains how to revoke notification access in Settings
**And** turning it back on never re-imports cleared messages

**Given** capture is `off` or `unavailable`
**When** Inbox or Settings renders
**Then** a card offers Paste SMS and, when `off`, also "Turn on SMS capture"

**Given** Home with no transactions
**When** capture is `off`
**Then** the empty state adds a "Turn on SMS capture" action next to Add

---

### Story 3.11: Integration with health bars (conditional)

*Include this story only if sprint planning schedules Epic 3 to merge after Epic 2. Otherwise it lives in Epic 2 as Story 2.12, with these same contents. Sprint status tracks one story id, whichever epic holds it.*

As a user,
I want imported and approved SMS transactions to hit my bars like manual ones,
So that the health bar reacts to spending wherever it came from.

**Requirements:** Integration story rule; UX-DR8 (triggers), UX-DR41
**Shared files:** `lib/ui/animation/damage_queue.dart`, `lib/state/sms/sms_import_notifier.dart`, `lib/ui/widgets/budget_card.dart`

**Acceptance Criteria:**

**Given** a drain (on app resume, or live while the app is open) that auto-adds counted debits to a budgeted category
**When** Home renders
**Then** the bar plays the damage hits per UX-DR8 (combo rules included), with no TalkBack announcement

**Given** a review item
**When** the user approves it
**Then** its bar plays the hit and TalkBack announces the new value once

---

### Story 3.12: Promote banks to verified (deferred)

**Status:** deferred. Outside Epic 3's definition of done, and not added to sprint status until Shiva supplies bank SMS samples.

As a user,
I want my bank's messages parsed with bank-specific rules,
So that more of my SMS land as confident auto-adds instead of in review.

**Requirements:** FR8 (verified coverage); AD-9 (Bank registry)
**Shared files:** `lib/domain/parsing/model/banks.dart`, `test/fixtures/sms/<bankId>.yaml`

**Acceptance Criteria:**

**Given** sample SMS for a bank
**When** they are added as `test/fixtures/sms/<bankId>.yaml` with at least one debit and one credit (both `-T` and `-S` headers where used)
**Then** the bank can be set to `coverage: verified`, with format rows added only if the generic patterns miss

**Given** fixtures containing real messages
**When** they are committed
**Then** account numbers, names, and balances are redacted while keeping the message format intact

**Given** each promoted bank
**When** the coverage test runs
**Then** every fixture asserts amount, direction, and confidence band, and passes
