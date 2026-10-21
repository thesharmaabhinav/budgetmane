# Epic 3 Context: Import from bank SMS

<!-- Compiled from planning artifacts. Edit freely. Regenerate with compile-epic-context if planning docs change. -->

## Goal

Let the user import transactions from Indian bank SMS without typing them. The `fdroid` build captures bank SMS from the notifications the default SMS app posts, using a NotificationListenerService. It holds no SMS permission and never reads the SMS inbox. Every build can also paste an SMS. Confident parses are added automatically when auto-add is on, the rest wait in the Inbox review queue, and dedupe and tombstones stop duplicates and resurrections. The epic also adds the Senders screen, an onboarding step for SMS capture (with restricted-settings help and a paste fallback), and settings for auto-add and SMS capture. It ships as release `v0.3`, the dogfood point. The architecture spine is binding and wins over any story text that conflicts with it.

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
- Story 3.11: Integration with health bars (conditional; it may live in Epic 2 as Story 2.12 instead)
- Story 3.12: Promote banks to verified (deferred; outside this epic's definition of done)

## Requirements & Constraints

- **Permissions:** no build declares `READ_SMS`, `RECEIVE_SMS` or any other SMS permission, and no release manifest declares `INTERNET`. Capture uses notification access only. Paste works in every flavor.
- **Bank coverage:** every RBI scheduled commercial bank is in the registry. Seeded sender rules come from it, and a fixture set per covered bank parses to the correct amount and direction.
- **When capture starts:** when the user grants notification access. Notifications still on screen at that moment are imported. Messages captured while the app is closed are imported on the next resume, and while it is open they land within seconds. There is no history import; older messages are pasted.
- **Status:** a captured message lands as counted (`auto`) only when `autoAdd` is on and confidence ≥ 0.9. Everything else lands in `review`, and a paste always does. Rows in `review` or `ignored` change no HP, total, insight, XP or streak. Approving one changes them on the next render.
- **Duplicates:** capturing the same message again creates no new row. A deleted import never comes back, and pasting the same text from the same sender twice creates one row.
- **Category fallback:** an unknown or archived parsed category lands in `transfers`.
- **Done for every UI story:** motion, l10n, TalkBack labels, `Semantics`, colour never the only signal, 200% font scale, focus order with a sheet focus trap, and contrast. l10n keys use the `sms*` prefix, and `ui/` holds no string literals.
- **Local gate:** `flutter analyze` (zero issues) and `flutter test` before a story is done. A story that touches `android/` also runs the Kotlin JVM tests and `flutter build apk --release --flavor fdroid`.

## Technical Decisions

- **Layers:** parsing, normalisation, classification and game-time logic are pure functions in `domain/parsing/rules/` and `domain/game/rules/`. Kotlin stores raw messages only; it never parses and never filters `-P` headers. `ui/` imports only `domain/**/model/`.
- **Game time (Story 3.0):** `Transaction.capturedAt` is nullable UTC epoch ms and immutable, like `createdAt` and `origin`. Captured messages get `min(receivedAtMs, now)`; manual and paste rows get null. Game time is `capturedAt ?? createdAt`, defined once in `terms.dart`. A period is judged only once `now ≥ period.end + 3 days`, and only on transactions whose game time falls before that point. "Day logged" still uses `createdAt`. The new column needs a drift migration: bump `schemaVersion` from 1 to 2 with `make-migrations` and commit the snapshot and the generated test.
- **Normalisation:** `normalizeSender` trims, uppercases and strips `^[A-Z]{2}-` and `-[PSTG]$`. A valid key matches `^[A-Z0-9-]{3,25}$`. `test/fixtures/sender_normalisation.yaml` is the shared vector for the Dart test and the Kotlin JVM test.
- **Parser:** `parseSms(senderKey?, body, registry)` is ported from Kharcha (MIT, credited in `CREDITS.md`). It tries the bank's format rows first, then the generic patterns, and returns a `ParsedSms` (`Money`, direction, merchant, category slug, confidence) or null. `FormatRow` is the only format shape, and bank formats are data, never per-bank functions. `autoAddThreshold = 0.9` is defined once.
- **Sender rules:** `SenderRule{senderKey UNIQUE, bankId?, origin: registry|user, disabledAt?}`. The pure `reconcileSenderRules` computes additions, and `SenderRepository.applyRegistry()` is the only writer. It runs at app start, in the onboarding command and after a backup import. Removing a rule sets `disabledAt` and the rule never returns. Registry changes never ship as migrations.
- **Hashes and matching:** `normalizeBody` trims, converts line endings to `\n` and collapses whitespace runs; both hashes and every content match use it.
  - Captured hash: `sha256(utf8("sms\n"+senderKey+"\n"+normalizeBody(body)+"\n"+receivedAtMs))`.
  - Paste hash: `sha256("paste\n"+trimmedUppercasedRawSender+"\n"+normalizeBody(body))`.
  - `importSms` is idempotent on a UNIQUE `sourceHash`.
  - A content match (same `senderKey` and normalized body) applies only to a paste against any existing row, and to a captured message against an unclaimed paste row. The captured message claims that row by taking over its `sourceHash` and setting `capturedAt`.
- **Tombstones:** rows with a `sourceHash` are never hard-deleted. Deleting one sets `status = ignored`.
- **Kotlin capture (`src/notify/`, opted into through Gradle `notifyFlavors`; v1 has only `fdroid`):**
  - `BankSmsListener` accepts only notifications from the default SMS package that are not group summaries.
  - Messages come from `MessagingStyle`, or from title and text as a fallback, through one pure extraction function. The listener keeps a seen-set of 500.
  - It keeps a message only when the Kotlin `normalizeSender` port gives a valid key that is exactly equal to one in the mirror.
  - `PendingStore` holds pending messages, the mirror and the seen-set in `noBackupFilesDir`, under one lock with atomic writes, an `epoch` and monotonic ids. It caps at 2000 messages and counts the overflow in `dropped`.
  - Channel `budgetmane/sms` exposes `fetchPending`, `ack`, `ackDropped`, `clearPending`, `setSenderKeys`, `recoverListener`, `status`, `openAccessSettings` and `openAppDetails`. `budgetmane/sms_events` emits ticks, and `budgetmane/platform` returns `BuildConfig.HAS_NOTIFY`.
  - `recoverListener` disables and re-enables the listener component back to back. It never uses `requestRebind`.
- **Single owners on the Dart side:**
  - `smsSenderMirrorProvider` is the only caller of `setSenderKeys`, and it pushes only from loaded data.
  - `SmsImportNotifier.drain()` is the only importer. It runs single-flight with a rerun flag and a lock that `BackupService` can hold. It checks its guard before every page and acks only processed messages. A `DataError` leaves the message pending to retry.
  - `smsCaptureAvailableProvider`, through the pure `classifySmsCapture`, is the only source of `available`, `off` or `unavailable(noNotifyFlavor | lowRamLegacy | noDefaultSmsApp)`.
  - Only `SmsImportNotifier` opens Settings.
  - Only the settings command that turns `readSms` from on to off calls `clearPending()`.
- **Settings:** `AppSettings` drops `lastScanAt`, `rescanAfterRestore`, `smsPermissionAsked` and `smsRationaleSeen`, and adds `notificationAccessAsked`. Stale keys are ignored when read.
- **Multi-table writes:** onboarding (settings plus `applyRegistry`) is one command in a single `db.transaction`. Repositories never call each other.
- **Manifest (AD-10):** release manifests turn off platform backup with explicit excludes. `verify<Variant>Permissions` fails the build on `INTERNET`, any SMS permission, missing backup rules, a listener in a flavor that has not opted in, or a missing `SENDTO smsto` `<queries>` entry. `androidx.core` is pinned to 1.18.0 with `strictly`.

## UX & Interaction Patterns

- **Inbox tab:** lists review rows newest first. "Paste SMS" is the `button-secondary` in the app bar. The empty state reads "All clear." and keeps Paste SMS available.
- **Badge:** an ARB plural on the Inbox tab, read by TalkBack as "Inbox, 3 messages need review". Home's `reviewPrompt` slot uses the same count.
- **Review card:**
  - It shows merchant, amount, date, category and a confidence hint, with the raw SMS in a monospace `surface-raised-2` block.
  - Approve (`button-primary`) sits beside Edit and Ignore, all at least 48dp.
  - Ignore offers an 8 s Undo, and ignored rows stay findable under All transactions → Ignored.
  - A swipe only reveals labelled buttons and never acts on release.
- **Paste SMS sheet:** sender and message fields, prefilled from the clipboard when it holds text.
- **Importing:**
  - A linear progress bar appears under the app bar after 300 ms.
  - The result snackbar reads "4 added · 2 to review", and TalkBack announces it once.
  - Pull-to-refresh on Home and Inbox shows "Nothing new" when nothing was imported.
  - When messages were dropped, a one-time snackbar says some were missed and can be pasted.
- **Capture off or unavailable:** a card offers Paste SMS, plus "Turn on SMS capture" when capture is `off`. On API 33+, when access has been asked for but is still off, step-by-step "Allow restricted settings" guidance appears with "Open app settings". The user is never blocked.
- **Onboarding:** the SMS step comes after default currency and before theme, and is registered only on notify flavors. It explains the feature in one short paragraph, offers "Turn on SMS capture" and an auto-add toggle (default on), and presents paste as the alternative.

## Cross-Story Dependencies

- **Before Epic 1 is merged:** Stories 3.0–3.4 are pure Dart and repository work and can start at Epic 1's Lanes-open milestone. Stories 3.5–3.10 need Epic 1 merged.
- **Within Epic 3:**
  - Story 3.0 must land before Stories 3.5 and 3.9.
  - Story 3.8 may come first. It creates `sender_normalisation.yaml`, and Story 3.1 adds the Dart test over it.
  - Story 3.9 depends on Stories 3.0, 3.3, 3.4, 3.5 and 3.8, and Story 3.10 depends on Story 3.9.
  - Story 3.8 opens with a device spike. A finding that contradicts AD-9 stops development and triggers a correct-course.
- **Device stories (3.8–3.10):** they need Kotlin skills and an Android 13+ device that can install a sideloaded APK. If they are blocked, Lane B may pull Epic 5, or Stories 6.1–6.3 from Epic 6, ahead of them.
- **Other epics:**
  - Story 1.9 makes `transfers` impossible to archive, and Story 1.6 sets the badge's 0 and 99+ rules.
  - Story 3.11 reuses Epic 2's damage queue.
  - Story 6.4 (restore) holds the drain lock, sets `restoringProvider`, runs `applyRegistry` and resets `notificationAccessAsked`. Its start trigger follows `recoverOnLaunch`.
