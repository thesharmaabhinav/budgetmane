# Epic 3 Context: Import from bank SMS

<!-- Generated from planning artifacts. Regenerate with compile-epic-context if planning docs change. -->

## Goal

Let the user import transactions from Indian bank SMS without typing them, with no SMS permission and nothing leaving the phone. The `fdroid` build captures bank SMS from the default SMS app's notifications through a NotificationListenerService. Every build can also paste an SMS. Confident parses are added automatically when auto-add is on, and the rest wait in the Inbox review queue. Dedupe and tombstones stop duplicates and deleted imports coming back. The epic also adds the Senders screen, an SMS onboarding step (with restricted-settings help and a paste fallback), and auto-add and SMS-capture settings. It ships as release `v0.3`, the dogfood point. The architecture spine is binding and wins over any story text that conflicts with it.

## Stories

- Story 3.0: Captured time and game time
- Story 3.1: Sender normalization
- Story 3.2: Bank registry
- Story 3.3: SMS parser
- Story 3.4: Sender rules
- Story 3.5: Paste an SMS
- Story 3.6: Review queue
- Story 3.7: Senders screen
- Story 3.8: SMS notification listener and flavor
- Story 3.9: Import captured SMS
- Story 3.10: SMS onboarding and settings
- Story 3.11: Integration with health bars (tracked in this epic; replaces Story 2.12)
- Story 3.12: Promote banks to verified (deferred; outside this epic's definition of done)

## Requirements & Constraints

- **Permissions:** no build declares `READ_SMS`, `RECEIVE_SMS` or any other SMS permission, and no release manifest declares `INTERNET`. Capture uses notification access only. Paste works in every flavor.
- **Bank coverage:** every RBI scheduled commercial bank is in the registry, and seeded sender rules come from it. A `verified` bank needs debit and credit fixtures that parse to the right amount, direction and confidence band.
- **When capture starts:** when the user grants notification access. Notifications still on screen then are imported. Messages captured while the app is closed are imported on the next start or resume; while it is open they land within seconds. There is no history import; older messages are pasted.
- **Status:** a captured message is counted (`auto`) only when `autoAdd` is on and confidence ≥ 0.9; otherwise it goes to `review`. A paste always goes to `review`. Rows in `review` or `ignored` change no HP, total, insight, XP or streak. Approving sets `status = manual`.
- **Duplicates:** capturing the same message again creates no new row, a deleted import never comes back, and pasting the same text from the same sender twice creates one row.
- **Category fallback:** an unknown or archived parsed category slug lands in `transfers`.
- **Done for every UI story:** motion, l10n with `sms*` keys and no string literals in `ui/`, TalkBack labels, `Semantics`, colour never the only signal, 200% font scale, focus order with a sheet focus trap, and contrast.
- **Local gate:** `flutter analyze` (zero issues) and `flutter test`. A story that touches `android/` also runs the Kotlin JVM tests and `flutter build apk --release --flavor fdroid`.

## Technical Decisions

- **Layers:** normalisation, parsing, classification and game time are pure functions in `domain/parsing/rules/` and `domain/game/rules/`. Kotlin stores raw messages only; it never parses and never filters `-P` headers.
- **Game time (Story 3.0):** `Transaction.capturedAt` is nullable UTC epoch ms and immutable, like `createdAt` and `origin`. Only captured imports and a paste claim set it, to `min(receivedAtMs, createdAt)`. Game time is `capturedAt ?? createdAt`, defined once in `terms.dart`. A period is judged only once `now ≥ period.end + 3 days`, on transactions whose game time falls before that point; until then it is pending. "Day logged" still uses `createdAt`. Adding the column bumps `schemaVersion` 1 → 2 through `make-migrations`.
- **Normalisation:** `normalizeSender` trims, uppercases and strips `^[A-Z]{2}-` and `-[PSTG]$`. A valid key matches `^[A-Z0-9-]{3,25}$`. `test/fixtures/sender_normalisation.yaml` is shared by the Dart test and the Kotlin JVM test.
- **Parser:** `parseSms(senderKey?, body, registry)`, ported from Kharcha (MIT, credited in `CREDITS.md`), tries the bank's format rows first, then the generic patterns. It returns `ParsedSms` (`Money`, direction, merchant, category slug, confidence) or null, and never throws. `FormatRow` is the only format shape, and bank formats are data. `autoAddThreshold = 0.9` is defined once.
- **Sender rules:** `SenderRule{senderKey UNIQUE, bankId?, origin: registry|user, disabledAt?}`. The pure `reconcileSenderRules` computes additions. `SenderRepository` is the only writer, and `applyRegistry()` runs at app start, in the onboarding command and after a backup import. Removing a rule sets `disabledAt` and it never returns. Registry changes never ship as migrations.
- **Importing:** `TransactionRepository.importSms` is idempotent on a UNIQUE `sourceHash`.
  - `normalizeBody` trims, converts line endings to `\n` and collapses whitespace runs. Both hashes and every content match use it; `rawBody` keeps the raw text.
  - Captured hash: `sha256(utf8("sms\n"+senderKey+"\n"+normalizeBody(body)+"\n"+receivedAtMs))`, with `occurredAt = receivedAtMs`.
  - Paste hash: `sha256("paste\n"+trimmedUppercasedRawSender+"\n"+normalizeBody(body))`, with `occurredAt` = paste time.
  - A content match (same `senderKey` and normalized body) applies only to a paste against any row, and to a captured message against an unclaimed paste row. The captured message claims it by taking over its `sourceHash` and setting `capturedAt`. Otherwise `sourceHash` is the only duplicate check between captured messages.
- **Tombstones:** rows with a `sourceHash` are never hard-deleted. Deleting one sets `status = ignored`.
- **Kotlin capture** (`src/notify/`, opted into through Gradle `notifyFlavors`; v1 has only `fdroid`):
  - It accepts only non-summary notifications from the default SMS package, made visible by a `SENDTO smsto` `<queries>` entry (an `SMS_DELIVER` query does not work).
  - Messages come from `MessagingStyle`, or from title and text as a fallback, through one pure extraction function. A 500-entry seen-set makes re-posts store once.
  - It keeps a message only when the Kotlin `normalizeSender` port gives a valid key exactly equal to one in the mirror.
  - `PendingStore` sits in `noBackupFilesDir`, under one lock with atomic writes, an `epoch` and monotonic ids. It caps at 2000 and counts overflow in `dropped`.
  - Channels: `budgetmane/sms` (`fetchPending`, `ack`, `ackDropped`, `clearPending`, `setSenderKeys`, `recoverListener`, `status`, `openAccessSettings`, `openAppDetails`), `budgetmane/sms_events` (ticks) and `budgetmane/platform` (`BuildConfig.HAS_NOTIFY`).
  - `recoverListener` toggles the listener component off and on back to back and never uses `requestRebind`.
- **Single owners on the Dart side:**
  - `smsSenderMirrorProvider` is the only caller of `setSenderKeys` and pushes only from loaded data.
  - `SmsImportNotifier.drain()` is the only importer. It is single-flight with a rerun flag and a lock `BackupService` can hold, re-checks its guard before every page, and acks only processed messages; a `DataError` leaves the message pending.
  - `smsCaptureAvailableProvider`, through the pure `classifySmsCapture`, is the only source of `available`, `off` or `unavailable(noNotifyFlavor | lowRamLegacy | noDefaultSmsApp)`.
  - Only `SmsImportNotifier` opens Settings, and only the settings command that turns `readSms` off calls `clearPending()`.
- **Settings:** `AppSettings` has `notificationAccessAsked` and no inbox-scan fields. Stale keys are ignored when read.
- **Multi-table writes:** the onboarding command (settings plus `applyRegistry`) runs in one `db.transaction` and never calls the channel.

## UX & Interaction Patterns

- **Inbox tab:** review rows newest first, with "Paste SMS" as the app-bar `button-secondary`. The empty state reads "All clear." and keeps Paste SMS.
- **Badge:** an ARB plural on the Inbox tab ("Inbox, 3 messages need review" in TalkBack). Home's `reviewPrompt` slot uses the same count.
- **Review card:** merchant, amount, date, category and a confidence hint, with the raw SMS in a monospace `surface-raised-2` block. Approve (`button-primary`) sits beside Edit and Ignore, all at least 48dp. Ignore offers an 8 s Undo, and ignored rows stay under All transactions → Ignored. A swipe only reveals labelled buttons.
- **Paste SMS sheet:** sender and message fields, with the message prefilled from the clipboard when it holds text.
- **Importing:** a linear progress bar under the app bar after 300 ms, and a result snackbar ("4 added · 2 to review") that TalkBack announces once. Pull-to-refresh on Home and Inbox shows "Nothing new" when nothing was imported. A one-time snackbar reports dropped messages and suggests pasting them.
- **Capture off or unavailable:** a card offers Paste SMS, plus "Turn on SMS capture" when `off`. On API 33+, when access was asked for but is still off, "Allow restricted settings" steps appear with "Open app settings". The user is never blocked.
- **Onboarding:** the SMS step comes after default currency and before theme, only on notify flavors. It has one short explanation, "Turn on SMS capture", an auto-add toggle (default on), and paste as the alternative.

## Cross-Story Dependencies

- **Start points:** Stories 3.0–3.4 are pure Dart and repository work that can start at Epic 1's Lanes-open milestone. Stories 3.5–3.10 need Epic 1 merged.
- **Within Epic 3:**
  - Story 3.0 must land before Stories 3.5 and 3.9.
  - Story 3.8 creates `sender_normalisation.yaml`, and Story 3.1 adds the Dart test over it.
  - Story 3.9 depends on Stories 3.0, 3.3, 3.4, 3.5 and 3.8, and Story 3.10 depends on Story 3.9.
  - Story 3.8's device spike: a finding that contradicts the capture architecture stops development and triggers a correct-course.
- **Device stories (3.8–3.10):** they need Kotlin skills and an Android 13+ device that can install a sideloaded APK. If they are blocked, Lane B may pull Epic 5, or Stories 6.1–6.3, ahead of them.
- **Other epics:**
  - Story 1.9 makes `transfers` impossible to archive, and Story 1.6 sets the badge's 0 and 99+ rules.
  - Story 3.11 reuses Epic 2's damage queue.
  - Story 6.4 (restore) holds the drain lock, sets `restoringProvider`, runs `applyRegistry`, resets `notificationAccessAsked` and drains once at the end. The app-start drain follows `recoverOnLaunch`.
