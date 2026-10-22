# Epic 3 Context: Import from bank SMS

<!-- Generated from planning artifacts. Regenerate with compile-epic-context if planning docs change. -->

## Goal

Let the user import transactions from Indian bank SMS without typing them, with no SMS permission and nothing leaving the phone. The `fdroid` build captures bank SMS from the default SMS app's notifications through a notification listener, and every build can paste an SMS. Confident parses are added automatically when auto-add is on; the rest wait in the Inbox review queue, and dedupe plus tombstones stop duplicates and deleted imports from coming back. The epic also adds the Senders screen, an SMS onboarding step (with restricted-settings help and a paste fallback), and auto-add and SMS-capture settings. It ships as `v0.3`, the dogfood release.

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
- Story 3.11: Integration with health bars (tracked here; Story 2.12 is superseded)
- Story 3.12: Promote banks to verified (deferred; outside this epic's definition of done)

## Requirements & Constraints

- **Permissions:** no flavor declares `READ_SMS`, `RECEIVE_SMS` or any other SMS permission, and no release manifest declares `INTERNET`. Capture uses notification access only; paste works in every flavor.
- **Capture scope:** capture starts when access is granted; notifications still on screen then are imported. There is no history import; older messages are pasted. Messages buffered while the app is closed import on the next start or resume.
- **Status:** a captured message is `auto` only when `autoAdd` is on and confidence ≥ 0.9, else `review`. A paste is always `review`. `review` and `ignored` rows never move HP, totals, insights, XP or streaks (shared `isCounted`). Approve sets `status = manual`.
- **Duplicates:** re-capturing a message creates no row, a deleted import never returns, and pasting the same text from the same sender twice creates one row.
- **Category fallback:** an unknown or archived parsed slug resolves to `transfers`.
- **Bank coverage:** every RBI scheduled commercial bank is in the registry. A `verified` bank needs debit and credit fixtures asserting amount, direction and confidence band.
- **UI definition of done:** motion, l10n with `sms*` keys (no string literals in `ui/`), TalkBack labels, `Semantics`, colour never the only signal, 200% font scale, focus order with sheet focus trap, contrast.
- **Local gate:** `flutter analyze` (zero issues) and `flutter test`; stories touching `android/` also run the Kotlin JVM tests and `flutter build apk --release --flavor fdroid`.

## Technical Decisions

- **Layers:** normalisation, body normalisation, parsing, sender reconciliation and capture classification are pure functions in `domain/parsing/rules/`; game time is in `domain/game/rules/terms.dart`. Kotlin stores raw messages only: no parsing, no `-P` filtering.
- **Game time:** `Transaction.capturedAt` (nullable UTC ms) is immutable like `createdAt` and `origin`; only a captured import or a paste claim sets it, to `min(receivedAtMs, createdAt)`. Game time is `capturedAt ?? createdAt`. A period is judged only once `now ≥ period.end + 3 days`, on transactions whose game time is before that; until then it is pending. "Day logged" still uses `createdAt`.
- **Sender keys:** `normalizeSender` trims, uppercases, strips `^[A-Z]{2}-` and `-[PSTG]$`; valid keys match `^[A-Z0-9-]{3,25}$`. `test/fixtures/sender_normalisation.yaml` is the shared vector for the Dart and Kotlin tests. Changing `normalizeSender` requires a migration that re-normalises `sender_rules`.
- **Parser:** `parseSms(senderKey?, body, registry)` (ported from Kharcha, MIT, credited) tries the bank's `FormatRow`s, then generic patterns; returns `ParsedSms` (`Money`, direction, merchant, category slug, confidence) or null, never throws. Bank formats are data; `autoAddThreshold = 0.9` is defined once.
- **Sender rules:** `SenderRule{senderKey UNIQUE, bankId?, origin: registry|user, disabledAt?}`. `SenderRepository` is the only writer; `applyRegistry()` runs at app start, in the onboarding command and after backup import. Removal sets `disabledAt` and is permanent. Registry changes never ship as migrations.
- **Importing** (`TransactionRepository.importSms`, idempotent on UNIQUE `sourceHash`):
  - Captured hash `sha256(utf8("sms\n"+senderKey+"\n"+normalizeBody(body)+"\n"+receivedAtMs))`, `occurredAt = receivedAtMs`.
  - Paste hash `sha256("paste\n"+trimmedUppercasedRawSender+"\n"+normalizeBody(body))`, `occurredAt` = paste time.
  - `normalizeBody` (trim, `\n` line endings, collapse whitespace) is used by both hashes and every content match; `rawBody` keeps raw text. Rows store raw `sender` and `senderKey` as strings.
  - Content match (same `senderKey` + normalized body) applies only to a paste against any row, and to a captured message against an unclaimed paste row, which it claims (takes over `sourceHash`, sets `capturedAt`). Otherwise `sourceHash` is the only dedupe between captured messages.
- **Tombstones:** rows with a `sourceHash` are never hard-deleted; delete sets `status = ignored`.
- **Kotlin capture** (`src/notify/`, opted in by Gradle `notifyFlavors`; v1 only `fdroid`): accepts non-summary notifications from the default SMS package (visible via a `SENDTO smsto` `<queries>` entry); extracts via one pure function (`MessagingStyle`, else title/text); a 500-entry seen-set makes re-posts store once; keeps only keys exactly in the mirror. `PendingStore` lives in `noBackupFilesDir` under one lock with atomic writes, an `epoch`, monotonic ids, a 2000 cap and a `dropped` count. Channels: `budgetmane/sms`, `budgetmane/sms_events` (ticks), `budgetmane/platform` (`BuildConfig.HAS_NOTIFY`). `recoverListener` toggles the component off/on, never `requestRebind`.
- **Single owners in Dart:** `smsSenderMirrorProvider` is the only `setSenderKeys` caller and pushes only from loaded data. `SmsImportNotifier.drain()` is the only importer: single-flight with a rerun flag and a lock `BackupService` can hold, guard re-checked per page, acks only processed messages (a `DataError` leaves it pending). `smsCaptureAvailableProvider` (via pure `classifySmsCapture`) alone holds `available | off | unavailable(noNotifyFlavor | lowRamLegacy | noDefaultSmsApp)`. Only `SmsImportNotifier` opens Settings; only the settings command turning `readSms` off calls `clearPending()`.
- **Settings:** `AppSettings` has `notificationAccessAsked` and no inbox-scan fields; stale keys are ignored.
- **Multi-table writes:** the onboarding command (settings + `applyRegistry`) is one `db.transaction` and never calls the channel.

## UX & Interaction Patterns

- **Inbox tab:** review rows newest first; "Paste SMS" is the app-bar `button-secondary` so Approve is the only primary. Empty state "All clear." keeps Paste SMS. Pull-to-refresh imports, showing "Nothing new" when empty.
- **Badge and prompt:** Inbox `nav-badge` in review marigold, read as "Inbox, 3 messages need review"; Home's `reviewPrompt` uses the same count. Both are ARB plurals.
- **Review card:** merchant, amount, date, category, confidence hint, raw SMS in a monospace `surface-raised-2` block; Approve (`button-primary`) beside Edit and Ignore, all ≥ 48dp. Ignore has an 8 s Undo; ignored rows live under All transactions → Ignored. Swipe only reveals labelled buttons. Review rows announce "needs review" and carry a text chip.
- **Paste SMS sheet:** sender and message fields, message prefilled from the clipboard when it holds text.
- **Importing:** linear progress bar under the app bar past 300 ms; result snackbar ("4 added · 2 to review") announced once by TalkBack; one-time snackbar for dropped messages suggesting paste. Bars changed by captured SMS animate silently; Approve announces the new value.
- **Capture off/unavailable:** a card offers Paste SMS, plus "Turn on SMS capture" when `off`. On API 33+, when access was asked for but is still off, show "Allow restricted settings" steps with "Open app settings". The user is never blocked.
- **Onboarding:** SMS step after default currency, before theme, only on notify flavors: one short explanation, "Turn on SMS capture", auto-add toggle (default on), paste as the alternative. Home's empty state adds "Turn on SMS capture" when capture is off.

## Cross-Story Dependencies

- Stories 3.0–3.4 are pure Dart/repository work; Stories 3.5–3.10 need Epic 1 merged. Story 3.0 must land before Stories 3.5 and 3.9.
- Story 3.8 seeds `sender_normalisation.yaml` (Story 3.1's format) and may run before Stories 3.1–3.7; its device spike stops development and triggers a correct-course if a finding contradicts the capture architecture.
- Story 3.9 depends on Stories 3.0, 3.3, 3.4, 3.5 and 3.8; Story 3.10 depends on 3.9; Story 3.7's capture filter updates through 3.9's mirror sync.
- Device stories (3.8–3.10) need Kotlin skills and an Android 13+ device that accepts a sideloaded APK. If blocked, Lane B may pull Epic 5 or Stories 6.1–6.3 ahead.
- Other epics: Story 1.9 makes `transfers` unarchivable; Story 1.6 sets the badge's 0 and 99+ rules; Story 3.11 reuses Epic 2's damage queue. Story 6.4 (restore) holds the drain lock, sets `restoringProvider`, runs `applyRegistry`, and drains once at the end; the app-start drain follows `recoverOnLaunch` once it lands.
