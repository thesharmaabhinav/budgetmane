---
title: 'Story 3.9: Import captured SMS'
type: 'feature'
created: '2026-10-22'
status: 'done'
baseline_commit: '3fd1c7a0d19f17b1b09689bfdb949e9238c0d3d6'
baseline_revision: '3fd1c7a0d19f17b1b09689bfdb949e9238c0d3d6'
review_loop_iteration: 0
followup_review_recommended: false
context:
  - '{project-root}/_bmad-output/implementation-artifacts/epic-3-context.md'
  - '{project-root}/_bmad-output/planning-artifacts/architecture/architecture-BudgetMane-2026-10-15/ARCHITECTURE-SPINE.md'
warnings: ['oversized']
deferred: []
---

<intent-contract>

## Intent

**Problem:** Story 3.8's listener buffers bank SMS in Kotlin, but nothing pushes the sender-key mirror and nothing drains the buffer. Captured messages never reach the ledger, and the Senders screen's changes never reach capture.

**Approach:** add the pieces AD-9 defines, each with a single owner. Wire the triggers (start, resume, tick, pull-to-refresh) and the UI feedback (progress, result and dropped snackbars).
- **`smsSenderMirrorProvider`** is the only caller of `setSenderKeys`.
- **`SmsImportNotifier.drain()`** owns the guard, single-flight, paging, ack and the drain lock.
- **`restoringProvider`** holds the AD-11 restore flag.

Build Story 3.9 as written in `epic-3-import-from-bank-sms.md` (its ACs are the contract); the spine (AD-9, AD-11) wins on conflict.

## Boundaries & Constraints

**Always:**
- **`restoringProvider`** (`lib/state/backup/restoring_provider.dart`): a non-autoDispose `NotifierProvider<RestoringNotifier, bool>`.
  - It starts `false` and has `set(bool)`. Story 6.4's `BackupService` becomes its only writer; this story writes it only in tests.
- **Active-key source:** `activeSenderKeysProvider` (`lib/state/sms/sms_sender_mirror_provider.dart`) is a `StreamProvider<Set<String>>` of the active rule keys over `senderRepositoryProvider.watchAll()`.
- **Sender mirror:** `smsSenderMirrorProvider`, in the same file, is a non-autoDispose `NotifierProvider<SmsSenderMirror, void>`, and the only caller of `setSenderKeys`.
  - **When it pushes:** only when `flavorHasNotifyProvider` resolves `true`. It pushes on every loaded emission, never from a loading or error state, and never de-duplicates. A rebuild after `databaseProvider` is invalidated pushes again on its first loaded emission.
  - **What it pushes:**
    - with `onboardingDone && readSms`: the active keys from `activeSenderKeysProvider`;
    - otherwise: an empty set, which needs no sender data. Story 3.10 adds the during-onboarding rule.
  - **Errors:** a push's `SmsChannelError` is logged in debug builds and swallowed.
  - **`firstPush`:** `Future<void> get firstPush` completes after the first push attempt (success or failure), or once the flavor flag is known to be `false` or failed.
  - **Clearing:** it never calls `clearPending`.
- **Drain types:** `lib/domain/parsing/model/drain_result.dart` holds `DrainResult({int added, int toReview, int dropped, int epoch})`.
  - `added` counts inserted `auto` rows; `toReview` counts inserted `review` rows. Claims and duplicates count in neither.
  - `dropped` is the last page's store `dropped`, and `epoch` is the last page's epoch.
- **`SmsImportNotifier`** becomes `Notifier<SmsImportState>`, with `SmsImportState({bool draining, DrainReport? report})` and `DrainReport(DrainResult result, bool userInitiated, int seq)`. Recovery, `openSmsCaptureSettings` and `openAppDetails` are kept as they are.
- **`Future<DrainResult?> drain({bool userInitiated = false})`:**
  - **Guard:** it returns `null` with no channel call when any of these holds: `readSms` is off, `smsCaptureAvailableProvider` is not `AsyncData(SmsCaptureAvailable)`, `onboardingDone` is false, or `restoringProvider` is true. When the guard trips only because of `restoringProvider`, it also sets the rerun flag. The guard is re-checked before every page; a trip mid-drain ends the drain with the counts so far.
  - **Single-flight:** a call while a drain runs sets the rerun flag and returns the running drain's future.
    - A call while the lock is held by `runExclusive` (and not by a drain) sets the rerun flag and returns `null`.
    - When a drain or restore ends with the rerun flag set, exactly one more drain runs.
    - `restoringProvider` changing to `false` runs that pending rerun.
  - **Lock:** `Future<T> runExclusive<T>(Future<T> Function() body)` is the same single-flight lock. It waits for a running drain to finish and then holds the lock (for Story 6.4).
  - **Paging:** each drain starts at `afterId = 0`, calls `fetchPending(afterId:)`, sets `afterId` to the last id of each page, and loops while `more`.
    - Active rule keys (`SenderRepository.all()`, `isActive`), categories (`CategoryRepository.getAll()`) and settings are read once per page.
  - **Per message, in id order:**
    - **Dropped:** `isPromotional(address)`, or `normalizeSender(address)` is null, or the key is not active.
    - **Unparsed:** `parseSms(key, body, banks)` returns null, or `importSms` throws a `DomainError`.
    - **Imported otherwise:** `importSms(CapturedImport(senderKey: key, rawSender: address, body, receivedAtMs, parsed, categoryId: resolveImportCategoryId(...), status: autoAdd && parsed.confidence >= autoAddThreshold ? auto : review, nowMs: clock.nowUtcMs()))`.
    - **Processed:** `Inserted`, `Claimed`, `Duplicate`, dropped and unparsed are processed.
    - **Failed:** a `DataError` from `importSms` marks the message failed. It is logged in debug builds, not acked, and the drain continues.
  - **Ack:** after each page it calls `ack(page.epoch, processedIds)` when that list is non-empty.
  - **Zero processed:** a page with zero processed messages ends the drain and clears any rerun flag that drain set.
  - **Channel errors:** any `SmsChannelError` (fetch or ack) stops the drain, keeps imported rows, calls `smsCaptureAvailableProvider.notifier.refresh()`, and returns the counts so far. The drainer never sets the capture state.
  - **State:** `draining` is true while a drain runs. When a drain that called the channel ends, the notifier sets `report` to a new `DrainReport` (with `seq` incremented). `userInitiated` is true if any merged call was user-initiated.
- **`Future<void> ackDropped(int epoch, int n)`** calls the channel and swallows `SmsChannelError`.
- **Triggers:**
  - **App start:** `bootstrap` reads `smsSenderMirrorProvider` once, then `smsImportNotifierProvider`. The notifier's `build` awaits `firstPush`, then calls `drain()`.
  - **Resume:** runs `recoverListener()`, then `drain()`.
  - **Tick:** when the flavor has notify, the notifier listens to `ticks()` and drains on each tick; stream errors are swallowed.
  - **Pull-to-refresh:** a `RefreshIndicator` on Home's and Inbox's `ListView`s calls `drain(userInitiated: true)`.
- **Feedback:** `SmsImportFeedback` (`lib/ui/screens/sms/sms_import_feedback.dart`) is a `ConsumerWidget` wrapping `AppShell` in `main.dart`'s onboarded branch. It `ref.listen`s to `report` and shows a floating snackbar (`ledgerSnackBarMargin`, 4 s, `persist` under accessible navigation) for each new `seq`:
  - **Imported:** when `added + toReview > 0`, it shows "4 added · 2 to review" (`smsImportAddedAndReview`), "4 added" (`smsImportAdded`) or "2 to review" (`smsImportToReview`), all ARB plurals. The text carries a `semanticsLabel` sentence (`smsImportResultSemantics`: "4 transactions added and 2 waiting for review."), so TalkBack reads it once through the snackbar's live region.
  - **Nothing new:** when nothing was imported and `userInitiated`, it shows "Nothing new".
  - **Dropped:** when `dropped > 0`, it shows a one-time snackbar after any result: "Some messages were missed while BudgetMane was closed for a long time. Paste them from your Inbox." (`smsImportDropped`). It then calls `ackDropped(epoch, dropped)`, so the next drain reports 0.
- **Progress:** `SmsImportProgress` (`lib/ui/widgets/sms_import_progress.dart`) shows an indeterminate `LinearProgressIndicator` (ember on `surface-raised-2`) once `draining` has been true for 300 ms.
  - It hides at once when the drain ends; a drain shorter than 300 ms shows nothing.
  - It is placed at the top of Home's and Inbox's content, above the scroll view, below the status-bar inset.
  - It is excluded from semantics; the result snackbar is the announcement.
- **l10n:** new `sms*` keys with descriptions; `flutter gen-l10n`. There are no string literals in `ui/`.

**Never:**
- Kotlin changes;
- the onboarding step or Settings toggles (Story 3.10);
- `BackupService` or `recoverOnLaunch` (Story 6.4);
- `clearPending` calls;
- a schema change;
- parsing in `ui/`;
- the drainer setting `smsCaptureAvailableProvider`'s state;
- de-duplicating mirror pushes.

## I/O & Edge-Case Matrix

| Scenario | Input / State | Expected |
|---|---|---|
| Cold start, pending, readSms on | rules load after the first frame | the first `setSenderKeys` is the loaded active keys (no empty push before it); `clearPending` never called; then a drain imports the pending messages |
| readSms off / not onboarded | — | the mirror pushes `{}`; drain returns `null` with no channel call |
| DB invalidated | `ref.invalidate(databaseProvider)` | the mirror pushes the loaded keys again |
| Rule removed | Senders remove `HDFCBK` | the mirror pushes the keys without `HDFCBK`; a pending `HDFCBK` message is dropped and acked |
| Happy drain | 2 pages (`more`) of valid messages, autoAdd on | `afterId` 0 then the last id of page 1; rows `origin sms`, `occurredAt = receivedAtMs`, `capturedAt = min(received, now)`, the AD-9 hash; status `auto` when confidence ≥ 0.9, else `review`; acks per page |
| autoAdd off | confident parse | `review` |
| `-P`, invalid key, inactive key | — | dropped and acked, no row |
| Unparseable / DomainError | — | unparsed and acked, no row |
| DataError on one message | others fine | the failed one is not acked; the others are acked; the next drain retries it |
| Page all failed | every write throws `DataError` | the drain ends, no rerun; nothing acked |
| Re-capture | the same message drained twice; a matching ignored row | one row; the ignored row stays `ignored` |
| Claim | an unclaimed paste row matches | claimed (counts in neither `added` nor `toReview`) |
| Concurrent calls | a drain running; a tick and a pull arrive | no second concurrent drain; exactly one rerun after it; the pull awaits the running result |
| Restoring | `restoringProvider` true | `null`, no channel call; set to false → one drain runs |
| Lock held | `runExclusive` holding | drain returns `null`; after release plus a rerun trigger, it drains |
| Guard flips mid-drain | `readSms` turned off between pages | it stops before the next fetch |
| Revocation | `fetchPending` throws `SmsChannelError` | the drain stops, rows already imported stay, `refresh()` is called, `draining` is false |
| Late SMS | a debit `receivedAt` inside a past period, drained after its grace window | the period is judged on `capturedAt` (debt, not survived) |
| Feedback | 4 auto + 2 review | snackbar "4 added · 2 to review" with the sentence semantics |
| Pull, nothing new | — | "Nothing new" |
| Dropped | page `dropped = 3` | the missed-messages snackbar; `ackDropped(epoch, 3)` called once |
| Progress | drain 100 ms / 1 s | none / bar shown after 300 ms, hidden at the end |

</intent-contract>

## Code Map

- `lib/state/sms/sms_import_notifier.dart` -- the existing `Notifier<void>` with `recoverListener`, `openSmsCaptureSettings`, `openAppDetails` and `_rederive`; `build()` already registers `AppLifecycleListener(onResume)` and schedules recovery. Extend it rather than replace it; keep its existing tests passing (`test/state/sms/sms_import_notifier_test.dart`).
- `lib/data/sms/sms_channel_client.dart` -- `fetchPending`, `ack`, `ackDropped`, `setSenderKeys`, `ticks()` and `PendingSms`/`PendingSmsPage`; every failure is a `SmsChannelError` (`lib/data/errors/sms_channel_error.dart`).
- `lib/state/sms/sms_capture_available_provider.dart` -- `smsChannelClientProvider`, `flavorHasNotifyProvider` and `smsCaptureAvailableProvider` (`.notifier.refresh()`); `lib/domain/parsing/model/sms_capture_state.dart` -- `SmsCaptureAvailable`.
- `lib/data/repositories/transaction_repository.dart` -- `importSms(CapturedImport)` → `Inserted`/`Claimed`/`Duplicate`; it throws `DomainError`/`DataError`. `lib/domain/parsing/model/sms_import.dart` -- `CapturedImport` fields.
- `lib/domain/parsing/rules/sender.dart` (`normalizeSender`, `isPromotional`), `parse_sms.dart` (`parseSms`, `autoAddThreshold`), `lib/domain/parsing/model/banks.dart`, `lib/domain/ledger/rules/import_category.dart` (`resolveImportCategoryId`).
- `lib/state/sms/paste_sms_command.dart` -- the same parse → resolve → import flow, to mirror.
- `lib/data/repositories/sender_repository.dart` (`all()`, `watchAll()`), `lib/state/sms/sender_repository_provider.dart`; `lib/state/categories/categories_provider.dart` (`categoryRepositoryProvider`); `lib/state/settings/settings_provider.dart` (`settingsProvider`: `readSms`, `autoAdd`, `onboardingDone`); `lib/state/clock_provider.dart`; `lib/state/database_provider.dart`.
- `lib/main.dart` -- `bootstrap` (it reads `smsImportNotifierProvider` at ~L58) and `BudgetManeApp` (the onboarded branch builds the shell).
- `lib/ui/screens/home/home_screen.dart` (the `ListView` in a `Stack`) and `lib/ui/screens/inbox/inbox_screen.dart` (`ListView` in a `Builder`) -- add `RefreshIndicator` and `SmsImportProgress`.
- `lib/ui/screens/transaction_sheet/deleted_snackbar.dart` -- `ledgerSnackBarMargin`.
- `lib/state/game_snapshot_provider.dart` and `lib/domain/game/rules/terms.dart` -- the Late SMS test (game time = `capturedAt ?? createdAt`, the grace window).
- Test support:
  - `test/support/fake_sms_channels.dart` (`FakeSmsChannel` records calls). Extend it with an in-memory pending store, `fetchPending`, `ack`, `ackDropped`, `setSenderKeys` (record pushes), a tick `StreamController`, and per-method errors.
  - `test/support/lifecycle.dart` (`pauseAndResume`), `test_database.dart`, `fixed_clock.dart`, `onboarded.dart`.
- `test/architecture_test.dart` -- layer rules (`state/` may import `data/` and `domain/`; `ui/` only `state/` and `domain/**/model/`).

## Tasks & Acceptance

**Execution:**
- [x] `lib/state/backup/restoring_provider.dart`.
- [x] `lib/domain/parsing/model/drain_result.dart`.
- [x] `lib/state/sms/sms_sender_mirror_provider.dart`, plus `test/state/sms/sms_sender_mirror_provider_test.dart` (the cold-start test, readSms off, not onboarded, invalidation re-push, rule removal, no-notify flavor, error swallowed).
- [x] `lib/state/sms/sms_import_notifier.dart` -- `SmsImportState`, `DrainReport`, `drain`, `runExclusive`, `ackDropped`, the triggers; plus `test/state/sms/sms_drain_test.dart`, covering every drain row of the matrix (including Late SMS and re-capture), and the existing notifier tests kept green.
- [x] `test/support/fake_sms_channels.dart` -- the pending-store fake.
- [x] `lib/main.dart` -- `bootstrap` reads the mirror; the onboarded branch wraps the shell in `SmsImportFeedback`.
- [x] `lib/ui/screens/sms/sms_import_feedback.dart`, `lib/ui/widgets/sms_import_progress.dart`; `home_screen.dart` and `inbox_screen.dart` get pull-to-refresh and progress.
- [x] `lib/l10n/app_en.arb` and the regenerated `lib/l10n/app_localizations*.dart`.
- [x] `test/ui/screens/sms_import_feedback_test.dart`:
  - the result snackbar text and semantics;
  - "Nothing new" on pull;
  - the dropped snackbar and its single `ackDropped`;
  - the progress bar before and after 300 ms;
  - pull-to-refresh on Home and on Inbox triggering a drain;
  - revocation clearing the bar.

**Acceptance Criteria:**
- Given the full test suite, when it runs, then every matrix row is covered and passes.
- Given `flutter analyze`, when it runs, then it reports no issues (including `test/architecture_test.dart`).

## Spec Change Log

## Review Triage Log

### 2026-10-22 — Review pass
- verdicts: 42 findings — high 0, medium 4, low 31, false 7, maybe-false 0
- findings:
  - `low` `reject` (intent 1) The tests use a Dart fake, not the Kotlin store or a device. The Kotlin store is Story 3.8's, with its own JVM tests; `readSms` can't be turned on until Story 3.10, so a device run proves nothing yet.
  - `low` `patch` (intent 2) `ackDropped` is called before the note shows. Fixed: the ack runs from the snackbar's `closed` future (see edge 10).
  - `low` `reject` (intent 3) TalkBack is checked through the semantics label, not an announcement. The snackbar's live region announces its label once; widget tests can't observe platform announcements.
  - `false` `reject` (intent 4) The progress bar isn't "under the app bar". The tab screens have no app bar (Story 3.5 triage); the spec places it at the top of the content.
  - `low` `reject` (intent 5) A zero-processed page clears a rerun instead of not setting one. This is intended: AD-9 ends such a drain so a failing write can't spin, and the next tick, resume or pull drains again.
  - `medium` `patch` (intent 6) A lock-held rerun runs only when the restore flag flips. Fixed with edge 3: `runExclusive` drains a pending rerun on release.
  - `false` `reject` (intent 7) The hash is checked through the production helper. `capturedSourceHash` is pinned against known sha256 hex in Story 3.5's `source_hash_test`.
  - `low` `reject` (intent 8) The `bootstrap` listen wiring is untested. Its effect is latent until Story 3.10 (`SmsImportFeedback` listens once onboarded, and `readSms` is off before that); add the test with Story 3.10's during-onboarding rule.
  - `false` `reject` (intent 9) The mirror pushes an empty set before onboarding. AD-9 says "Otherwise it pushes an empty set".
  - `low` `reject` (intent 10) Process: sprint status and checkboxes. These are tracking files, synced outside the build.
  - `low` `patch` (verification-gap 1) The start drain's ordering after the first push is untested. Fixed: a shared call-log assertion that `setSenderKeys` comes before `fetchPending`.
  - `low` `patch` (verification-gap 2) The mirror's error branch is untested. Fixed: a test that a `watchAll()` error gives no push and `firstPush` still completes.
  - `low` `reject` (verification-gap 3) `bootstrap` keeping providers listened is untested. Same as intent 8.
  - `low` `patch` (verification-gap 4) The Inbox progress placement is untested. Fixed: an Inbox-tab progress test.
  - `low` `patch` (verification-gap 5) A `DataError` while reading rules or categories is untested. Fixed: a drain test.
  - `medium` `patch` (blind 1) A rerun is lost when a restore ends while `runExclusive` holds the lock. Same as intent 6; fixed.
  - `low` `reject` (blind 2) `runExclusive` can be starved by rerun drains. A rerun chains only while triggers keep arriving during each short local drain; a waiter queue adds state, and Story 6.4 can revisit it.
  - `low` `reject` (blind 3) Unexpected errors surface unhandled. The only non-`DomainError`/`DataError` path is a missing `transfers` category, which the seed and Story 1.9 rule out.
  - `low` `reject` (blind 4) A pull gives no feedback when guarded out. The AC specifies feedback only when capture is available; surfacing guard reasons is Story 3.10's capture-off card.
  - `low` `reject` (blind 5) One always-failing page blocks later pages. A single failing message doesn't block (the others are processed and acked); it needs a full 500-message page that all fails, where AD-9 deliberately stops.
  - `low` `patch` (blind 6) The dropped note can show twice and is acked before it's visible. Fixed: the ack runs on `closed`, and the same `(epoch, dropped)` pair is not re-shown while pending.
  - `low` `patch` (blind 7) Persisted snackbars can't be dismissed under TalkBack. Fixed: `showCloseIcon: persist`.
  - `low` `reject` (blind 8) The tick subscription isn't reset on dispose. The notifier watches nothing and is kept alive by `bootstrap`, so it never rebuilds.
  - `false` `reject` (blind 9) A drain is skipped while capture state refreshes. `refresh()` never sets a loading state; it replaces the `AsyncData` via `AsyncValue.guard`.
  - `low` `reject` (blind 10) Two progress indicators show during a pull. This is cosmetic, and the spec doesn't rank them.
  - `false` `reject` (blind 11) The Late SMS test doesn't test lateness. The test asserts `createdAt > graceEnd` and `gameTime == receivedAt`; judging on `createdAt` would exclude the row and give survived, so the debt assertion pins `capturedAt`.
  - `low` `patch` (blind 12) New paths are untested. The mirror error branch and the rules `DataError` are covered by verification-gaps 2 and 5; `persist` by blind 7. The catch-all is rejected (blind 3), and `activeSenderKeysProvider`'s no-retry follows the inbox and senders providers.
  - `low` `reject` (blind 13) `home_screen_test` builds the real importer. A missing plugin is a typed `SmsChannelError` the notifier swallows, and the suite passes repeatedly.
  - `low` `reject` (blind 14) The spec drifted (`bootstrap` read vs listen). The fix edits this build's spec; the code comment records why it listens.
  - `low` `reject` (blind 15) Active keys are computed twice. Both are one-line `isActive` filters over the same repository, and the drain is the AD-9 authority.
  - `low` `reject` (edge 1) The catch-all completes with an error. Same as blind 3.
  - `false` `reject` (edge 2) `resolveImportCategoryId` can throw `StateError`. It's unreachable: `transfers` is seeded and can't be archived.
  - `medium` `patch` (edge 3) A restore-end rerun is lost under the held lock. Same as intent 6; fixed.
  - `low` `reject` (edge 4) Starvation. Same as blind 2.
  - `low` `reject` (edge 5) The flavor flag fails at start, so ticks are never subscribed. `HAS_NOTIFY` is a `BuildConfig` constant read over a local channel, and resume still drains.
  - `low` `reject` (edge 6) The ticks stream closes on engine teardown, after which the notifier is gone too. Resume and pull still drain.
  - `low` `patch` (edge 7) A pull during revocation shows "Nothing new". Fixed: no user-initiated "nothing new" report when the drain ended on a channel error with nothing imported.
  - `low` `reject` (edge 8) A poison page. Same as blind 5.
  - `low` `patch` (edge 9) A report set before the feedback widget subscribes is lost. Fixed: the stateful listener handles a report already present at mount, without re-showing on rebuild.
  - `low` `patch` (edge 10) The dropped ack runs before the note shows. Same fix as blind 6.
  - `medium` `patch` (edge claim 1) The rerun claim. Same as intent 6; fixed.
  - `false` `reject` (edge claim 2) The dropped-ack timing claim. This is now addressed by edge 10; as filed, it is a restatement, not a separate defect.

## Design Notes

- **Where the feedback lives:** the snackbars come from one listener above the shell, so a drain triggered by a tick or a resume is reported once, whichever tab is showing. The tabs' transparent `Scaffold`s display them through the app's root `ScaffoldMessenger`.
- **The lock:** "the lock can be awaited and held by BackupService" is `runExclusive`. A drain that finds the lock held by a non-drain only records a rerun; the restore's end (`restoringProvider` → false) then runs it. This matches AD-11 step 9, which clears the flag and drains once.
- **`readSms`:** it stays `false` until Story 3.10 adds the toggle, so on real devices capture imports nothing until then; this story's behaviour is proved by tests that set `readSms` directly.

## Verification

**Commands:**
- `flutter --version` -- expected: 3.47.7 (put `C:\Users\abhin\flutter\bin\cache\dart-sdk\bin` first on PATH)
- `flutter gen-l10n` -- expected: no errors
- `flutter analyze` -- expected: No issues found
- `flutter test` -- expected: all pass

**Manual checks (if no CLI):**
- Device: optional for this story. With an emulator and `adb emu sms send`, after Story 3.10 sets `readSms`, a bank SMS lands in Home or the Inbox. It is not required to pass this build, because `readSms` cannot yet be turned on from the UI.

## Auto Run Result

Status: done

**Summary:** Captured bank SMS now reach the ledger.
- **Mirror:** `smsSenderMirrorProvider` is the only caller of `setSenderKeys`.
  - It pushes the active sender keys when the user is onboarded and `readSms` is on; otherwise it pushes an empty set.
  - It pushes only from loaded data, and again on every later emission, including after the database is invalidated.
- **Drain:** `SmsImportNotifier.drain()`:
  - checks the AD-9 guard (`readSms`, capture available, onboarded, not restoring), re-checked before each page;
  - runs single-flight with a rerun flag, plus a `runExclusive` lock for Story 6.4;
  - pages from `afterId = 0`;
  - drops `-P`, invalid and inactive senders, and marks unparsed messages, all acked;
  - imports through `importSms`: `auto` when autoAdd is on and confidence ≥ 0.9, else `review`;
  - leaves a message pending when its write throws a `DataError`;
  - stops on a channel error and re-derives the capture state.
- **Restore flag:** `restoringProvider` is added (AD-11).
- **Triggers:** start (after the first mirror push), resume, `sms_events` ticks, and pull-to-refresh on Home and Inbox.
- **Feedback:** "4 added · 2 to review", read by TalkBack as a sentence; "Nothing new" after a pull; a one-time missed-messages note, acked after it closes. A progress bar shows after 300 ms.

**Files changed:**
- Domain: `lib/domain/parsing/model/drain_result.dart` (new).
- State:
  - `lib/state/backup/restoring_provider.dart` and `lib/state/sms/sms_sender_mirror_provider.dart` (new);
  - `lib/state/sms/sms_import_notifier.dart` -- `SmsImportState`, `DrainReport`, `drain`, `runExclusive`, `ackDropped` and the triggers.
- App: `lib/main.dart` -- `bootstrap` keeps the mirror and the importer listened; the onboarded shell is wrapped in `SmsImportFeedback`.
- UI:
  - `lib/ui/screens/sms/sms_import_feedback.dart` and `lib/ui/widgets/sms_import_progress.dart` (new);
  - `home_screen.dart` and `inbox_screen.dart` -- pull-to-refresh and the progress bar.
- l10n: `lib/l10n/app_en.arb` (`smsImport*`) and the regenerated `app_localizations*.dart`.
- Tests:
  - new: `test/state/sms/sms_drain_test.dart`, `sms_sender_mirror_provider_test.dart`, `test/ui/screens/sms_import_feedback_test.dart`;
  - extended: `test/support/fake_sms_channels.dart` (an in-memory pending store and a call-order log);
  - adjusted: `home_screen_test.dart`.

**Spec deviations, made by the implementer and kept:**
- **`bootstrap` listens rather than reads:** it `listen`s to the mirror and the importer, because in Riverpod 3 a provider that is only read goes inactive and would never push.
- **The guard waits for capture state:** it awaits a still-loading capture state instead of tripping on it.
- **Empty pages:** an empty page ends the drain normally; only an all-failed non-empty page clears the rerun.
- **`firstPush` on a failed load:** it also completes when the sender keys fail to load.

**Review findings:** 42 findings, 1 pass (high 0, medium 4, low 31, false 7).
- **Patched:** 15 rows. The 4 medium rows share one root cause: a lost rerun when the restore flag is cleared while `runExclusive` holds the lock. The fixes:
  - `runExclusive` drains a pending rerun when it releases the lock;
  - a pull that hits revocation no longer shows "Nothing new";
  - a report published before the feedback widget mounts is still shown, once;
  - the dropped note is acked when it closes and isn't shown twice;
  - the close icon on persisted snackbars;
  - five added tests: the push-before-fetch order, the mirror's error branch, a rules `DataError`, Inbox progress, and the accessible-navigation snackbar.
- **Deferred:** none.
- **Rejected:** 27, each with its reason in the triage log. The main ones:
  - unreachable invariant errors (the seeded `transfers` category);
  - lock starvation (needs a waiter queue);
  - a full poison page;
  - the device and fake surfaces (`readSms` can't be on until Story 3.10);
  - the untested `bootstrap` listen (add with Story 3.10);
  - spec and tracking bookkeeping.

**Follow-up review recommended:** false. One medium entry (the lost-rerun root cause) was patched with a test; the rest were low. Patched by verdict: high 0, medium 4 rows (1 entry), low 11.

**Verification:**
- Flutter 3.47.7.
- `flutter gen-l10n`: clean.
- `flutter analyze`: no issues.
- `flutter test`: 1346 pass, and two earlier full runs also passed.
- Every matrix row is covered by a passing test.
- No device run: `readSms` can't be turned on until Story 3.10.

**Residual risks:**
- **Not proven on a device:** capture → ledger hasn't run on a real device. The tests use a fake of the Kotlin store, so Story 3.10's device run is the first real check.
- **Lock starvation:** `runExclusive` can wait behind chained rerun drains during an SMS burst. Story 6.4 should check this.
- **Fragile `bootstrap` wiring:** keeping the providers listened is untested and easy to regress; add a test with Story 3.10.
- **Sprint status:** `sprint-status.yaml` still lists `3-9-import-captured-sms: backlog`.
