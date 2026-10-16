---
epic: 3
title: 'Import from bank SMS'
lane: 'Lane B'
status: final
depends_on: 'Stories 3.1–3.4: Epic 1 🚦 Lanes-open (Story 1.6). Stories 3.5+: Epic 1 complete.'
index: ../epics.md
---

# Epic 3: Import from bank SMS

The user imports transactions from bank SMS without typing them. This epic delivers:

- reading the SMS inbox (`fdroid` flavor) and pasting an SMS (every build)
- confident parses auto-added, and the rest waiting in the Inbox review queue, with dedupe and tombstones
- the Senders screen
- an SMS onboarding step with restricted-settings guidance and a paste fallback
- auto-add and SMS settings

**Release:** `v0.3` (dogfood point)

**Story order:** Stories 3.1–3.4 are pure Dart and repository work that can start at Epic 1's 🚦 Lanes-open milestone. Stories 3.5–3.10 need Epic 1 merged. **Device stories (3.8–3.10)** need Kotlin skills and an Android 13+ test device that can install a sideloaded APK. **Flex rule:** if they are blocked, Lane B can pull Epic 5, or Epic 6's Stories 6.1–6.3, ahead of them. Story 3.12 is deferred and outside this epic's definition of done.

**FRs covered:** FR6, FR7, FR8, FR9, FR10, FR11, FR12, FR13, FR14, FR15, FR18, FR36 (SMS step, auto-add), FR37 (auto-add, SMS reading)
**UX-DRs covered:** 13, 16 (Inbox badge), 18 (SMS step, restricted settings), 25, 26, 30 (Senders), 33 (review empty, scanning, SMS unavailable/restricted), 34 (review swipe), 35 (Approve), 40–41 (review rows, badge, scan announcement)

**Definition of done for every UI story in this epic:** UX-DR36 (motion), UX-DR38 (voice and l10n — no string literals in `ui/`), UX-DR40 (TalkBack labels), UX-DR42 (`Semantics`), UX-DR43 (color never the only signal), UX-DR44 (200% font scale), UX-DR46 (focus order, sheet focus trap), and UX-DR47 (contrast). l10n keys are prefixed `sms*`.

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
**Then** it is reported invalid, and an inbox scan ignores the message (a paste still accepts it, per Story 3.5)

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
So that I can import transactions on any build, even without SMS permission.

**Requirements:** FR12, FR13, FR18; AD-9 (Importing: paste); UX-DR25 (Inbox shell), UX-DR26
**Shared files:** Inbox tab registration, `lib/ui/screens/inbox/**`, `lib/ui/screens/paste_sms_sheet/**`, `transaction_repository.dart` (`importSms` path), `lib/state/sms/**`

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
**And** `sourceHash = sha256("paste\n" + trimmedUppercasedRawSender + "\n" + normalizedBody)`, where `normalizedBody` is the body trimmed with line endings converted to `\n`

**Given** a pasted message with a valid `senderKey`
**When** an existing row of any origin and status has the same `senderKey` and the same normalized body
**Then** no row is created, and the user is told "Already in your Inbox." when that row is in review, or "Already imported." otherwise
**And** a paste with a null `senderKey` is matched by `sourceHash` only, so pasting the same text from the same sender twice still creates one row

**Given** an inbox message reaches `importSms` (`origin = sms`) with a new `sourceHash`
**When** an unclaimed paste row has the same `senderKey` and normalized body
**Then** no row is created, and the paste row is claimed: its `sourceHash` is replaced with the inbox message's `sourceHash`, so one paste absorbs at most one inbox message
**And** a paste row is unclaimed while its `sourceHash` still equals the paste hash recomputed from its `sender` and `rawBody`

**Given** two inbox messages with the same `senderKey` and body but different `receivedAtMs`
**When** they are imported outside a post-restore rescan
**Then** two rows are created; `sourceHash` is the only duplicate check between inbox messages (the post-restore exception is in Story 3.9)
**And** `importSms` tests, which call it directly without the SMS channel, cover: paste twice; paste after an inbox import; an inbox import after a paste; two identical inbox messages after one paste (one is absorbed, one becomes a new row); two identical inbox messages with no paste (two rows); and an ignored row that stays ignored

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
**Then** it is set to `ignored` instead of being removed, and the snackbar reads "Ignored. It won't come back on the next scan."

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
**Then** the screen exposes a single post-add hook, which Story 3.9 uses to import that sender's history; this story ships with the hook doing nothing

---

### Story 3.8: SMS inbox channel and flavor

As a developer,
I want a raw-only Kotlin SMS channel in a flavor-gated source set, with permission state exposed to Dart,
So that only builds that opt in can read the inbox, and Dart owns all parsing.

**Requirements:** FR6; AD-9 (Kotlin channel, Flavors, Shared vector), AD-10 (manifest checks)
**Shared files:** `android/app/src/sms/**`, `android/app/build.gradle` (flavor source set), `lib/data/sms/sms_channel_client.dart`, `lib/state/sms/sms_inbox_available_provider.dart`, `.github/workflows/build.yml` (Kotlin test job)
**Device story:** needs an Android 13+ test device.

**Acceptance Criteria:**

**Given** `SmsChannel` (MethodChannel `budgetmane/sms`) in `android/app/src/sms/kotlin/`
**When** it is called with `{senderKeys, sinceMs, afterId?}`
**Then** it returns raw `{id, address, body, receivedAtMs}` for loosely matched addresses with `receivedAtMs ≥ sinceMs` (inclusive), ordered by `(receivedAtMs, id)`, at most 1500 per call, plus a `truncated` flag
**And** when `afterId` is given, messages at exactly `sinceMs` with an id at or before `afterId` are skipped, so a page boundary inside a run of same-millisecond messages never loops or skips
**And** it skips bodies over 4000 characters, and contains no parsing and no `-P` filtering

**Given** the permission is revoked while a call is running
**When** Android throws a `SecurityException`
**Then** the channel returns an error instead of crashing, and `smsInboxAvailableProvider` re-reads the permission state

**Given** the Kotlin JVM test
**When** CI runs it
**Then** it reads `test/fixtures/sender_normalisation.yaml` and its loose matching agrees with every case

**Given** the `fdroid` flavor
**When** its release manifest is merged
**Then** it includes `READ_SMS` from `src/sms/`, and CI's manifest check still passes

**Given** `smsInboxAvailableProvider`
**When** it is read
**Then** it returns one of:
- `unavailable` for a flavor without `src/sms/`
- `available` when permission is granted
- `denied` when the user refused and Android will still show the prompt
- `permanentlyDenied` when the user chose "Don't allow" again, so Android no longer shows the prompt
- `restricted` when Android 13+ blocks the permission for a sideloaded install

**And** because Android has no API that reports `restricted` directly, it is inferred: API ≥ 33, the installer isn't a store (`getInstallSourceInfo`), and the first request returned denied without showing a dialog (`shouldShowRequestPermissionRationale` false before and after)
**And** a device test matrix covers a sideloaded install, an F-Droid install, and a previously denied permission

**Given** `requestSmsPermission()` in the data/state layer
**When** it is called on the `fdroid` flavor
**Then** it shows the Android `READ_SMS` permission prompt (or does nothing when `restricted`, `permanentlyDenied`, or `unavailable`) and `smsInboxAvailableProvider` updates to the resulting state
**And** a temporary debug-only trigger (stripped from release builds) lets the developer call it before Story 3.10 adds the onboarding and Settings UI

---

### Story 3.9: Scan the SMS inbox

As a user,
I want my bank SMS read automatically on resume and when I ask,
So that new spending lands without typing.

**Requirements:** FR6, FR9, FR10, FR11; AD-9 (Scanning, Importing: inbox); UX-DR25 (Read new SMS, progress, result), UX-DR33 (scanning), UX-DR41 (scan announcement)
**Shared files:** `lib/state/sms/sms_import_notifier.dart` (including the optional `senderKeys` filter on `scan`), `transaction_repository.dart` (`importSms` post-restore match), `AppSettings` (`rescanAfterRestore`), Inbox app bar, Home and Inbox pull-to-refresh, Senders screen add action (backfill hook)
**Device story:** needs an Android 13+ test device.

**Acceptance Criteria:**

**Given** `SmsImportNotifier.scan(full: bool)`
**When** a scan is already running
**Then** a second call returns without starting another (single-flight)

**Given** a scan is triggered
**When** `readSms` is off, SMS is not `available`, onboarding isn't done, or a restore is in progress
**Then** it returns without calling the channel

**Given** `full = true`
**When** it scans
**Then** the window starts 90 days ago; with `full = false` it starts at `lastScanAt − 120s`
**And** when `lastScanAt` is null (SMS skipped at onboarding, enabled later, or cleared by a restore), an incremental scan runs as a full scan
**And** it loops while `truncated`, passing the last message's `receivedAtMs` and `id` as the next `sinceMs` and `afterId`
**And** it sets `lastScanAt` to the smaller of `now` and the largest `receivedAtMs` it committed, never simply to `now`, so a message dated in the future can't push the window past real messages

**Given** raw messages from the channel
**When** they are processed
**Then** `-P` headers and invalid `senderKey`s are dropped, the rest are parsed, and each parse is stored by `importSms` with `origin = sms`, `occurredAt = receivedAtMs`, `sourceHash = sha256(address + "\n" + body + "\n" + receivedAtMs)`, and `status = auto` when `autoAdd && confidence ≥ 0.9`, else `review`

**Given** one message fails to import
**When** the batch continues
**Then** that message is skipped and logged, the rest are imported, and `lastScanAt` never advances past a failed message, so it is retried on the next scan

**Given** an inbox message
**When** it is imported
**Then** `importSms` applies Story 3.5's checks (`sourceHash`, then the paste-row claim) and nothing more, except in a post-restore rescan

**Given** `rescanAfterRestore` is set (by Story 6.4)
**When** a scan runs
**Then** it runs as a full scan, reads every page of the window before importing, and skips an inbox message with a new `sourceHash` when an existing `origin = sms` row (any status) has the same `senderKey` and normalized body, an `occurredAt` inside the window, a `sourceHash` that matches no message in this window, and no claim yet from an earlier message in this rescan
**And** the match claims that row by replacing its `sourceHash` with the message's, so each restored row absorbs at most one message, and a retry finds it by `sourceHash`
**And** `rescanAfterRestore` is cleared only when the scan commits with no failed message
**And** `rescanAfterRestore` is a new `AppSettings` bool (default false) added by this story
**And** tests cover: a restore then a full scan where the device's messages have shifted `receivedAtMs`; two identical restored rows matched to two identical device messages; a third identical device message, newer than the backup, that becomes a new row; an ignored restored row that stays ignored; and a failed message whose retry still matches

**Given** a sender has just been added or re-enabled on the Senders screen (Story 3.7)
**When** SMS is `available`
**Then** `scan(full: true, senderKeys: [key])` runs a 90-day scan limited to that `senderKey`, without changing `lastScanAt`, so its history is imported (incremental scans alone would only see messages after `lastScanAt`)

**Given** the same inbox is scanned again
**When** messages were already imported (including ones later ignored)
**Then** no duplicate rows are created and no ignored row changes status

**Given** the app resumes, the user taps "Read new SMS" in the Inbox app bar, or pulls to refresh on Home or Inbox
**When** SMS is `available`
**Then** an incremental scan runs with a linear progress bar under the app bar, Read new SMS disabled while it runs, then a snackbar "4 added · 2 to review" or "Nothing new"
**And** TalkBack announces the result once as a sentence

**Given** the permission is revoked during a scan
**When** the channel returns an error
**Then** the scan stops, the progress bar clears, already-imported rows stay, and the state becomes `denied`

---

### Story 3.10: SMS onboarding and settings

As a new user,
I want onboarding to set up SMS reading and auto-add, with clear help when Android restricts it,
So that I can import 90 days of history on day one, or fall back to paste.

**Requirements:** FR36 (SMS step, auto-add), FR37 (auto-add, SMS reading); AD-3 (onboarding command), AD-9 (Flavors, `applyRegistry` in onboarding); UX-DR18, UX-DR33 (SMS unavailable/denied/restricted)
**Shared files:** onboarding-step registration, Settings additions, `lib/ui/widgets/sms_unavailable_card.dart`, Home empty-state action
**Device story:** needs an Android 13+ test device with a sideloaded APK.

**Acceptance Criteria:**

**Given** onboarding on a flavor with `src/sms/`
**When** it reaches the registered SMS step (after default currency, before theme)
**Then** it asks for SMS permission through Story 3.8's `requestSmsPermission()` and offers an auto-add toggle (default on), with paste explained as the alternative
**And** the debug-only permission trigger from Story 3.8 is removed

**Given** a flavor without `src/sms/`
**When** onboarding runs
**Then** the SMS step is not registered, and Inbox explains that this build imports by paste only

**Given** permission is `restricted` (sideloaded, Android 13+)
**When** the step renders
**Then** it shows step-by-step "Allow restricted settings" guidance with an "Open app settings" button, and the user can continue with paste and is never blocked

**Given** permission is denied
**When** the user continues
**Then** onboarding finishes without import and offers Paste SMS

**Given** the user finishes onboarding
**When** the onboarding command commits
**Then** the settings writes (`readSms`, `autoAdd`) and `SenderRepository.applyRegistry()` run in the same `db.transaction`
**And** if SMS is available, a full 90-day scan runs and its result ("212 added · 18 to review") is shown before Home

**Given** Settings
**When** the user toggles auto-add or SMS reading
**Then** the setting persists; turning SMS reading on requests permission and, if granted, runs an incremental scan

**Given** SMS is unavailable, denied, or permanently denied
**When** Inbox or Settings renders
**Then** a card offers Paste SMS and, when permission is denied, also offers "Allow SMS" to request it again
**And** when permission is permanently denied, the card offers "Open app settings" instead of "Allow SMS"

**Given** Home with no transactions
**When** SMS is available
**Then** the empty state adds a "Read your SMS" action next to Add

---

### Story 3.11: Integration with health bars (conditional)

*Include this story only if sprint planning schedules Epic 3 to merge after Epic 2. Otherwise it lives in Epic 2 as Story 2.12, with these same contents. Sprint status tracks one story id, whichever epic holds it.*

As a user,
I want imported and approved SMS transactions to hit my bars like manual ones,
So that the health bar reacts to spending wherever it came from.

**Requirements:** Integration story rule; UX-DR8 (triggers), UX-DR41
**Shared files:** `lib/ui/animation/damage_queue.dart`, `lib/state/sms/sms_import_notifier.dart`, `lib/ui/widgets/budget_card.dart`

**Acceptance Criteria:**

**Given** a scan on app resume that auto-adds counted debits to a budgeted category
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
