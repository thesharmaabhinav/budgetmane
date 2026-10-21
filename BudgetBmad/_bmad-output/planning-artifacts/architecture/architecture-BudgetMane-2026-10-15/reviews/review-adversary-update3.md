# Adversarial review (update 3): closure of review-adversary-validate.md and attack on the new AD-9 / AD-8 / AD-10 / AD-11 / AD-13 rules

- **Spine:** `ARCHITECTURE-SPINE.md` (updated 2026-10-21)
- **Scope:** (1) whether each finding in `review-adversary-validate.md` is closed by the new rule text; (2) holes in the new rules: the persisted mirror and `smsSenderMirrorProvider`, empty-push clearing, Connect re-run on key add, `epoch` / `ack` / `droppedSeen`, seen-set persistence, `normalizeBody` and the `senderKey`-based captured hash, `capturedAt` as game time, drain as sender-rule authority, AD-11 steps 6/7/9, component-toggle recovery, low-RAM, `MissingPluginException` as the flavor signal, on-demand CI plus Gradle enforcement. Epics 1, 3 and 6 and `sprint-status.yaml` were read as the units that build on the spine.
- **Method:** as before: two units that each obey every AD as written but still diverge, then the Rule text that closes the gap.
- **Verdict:** **Not ready for Stories 3.8 and 3.9 yet, but close.** C1, H1, H4, M1, M3 to M6 and L1 to L5 are closed. One new critical seam: the "empty push clears `PendingStore`" effect, combined with "push on every emission including the first", lets a standard Riverpod build wipe every buffered capture on each cold start and on restore. Three high seams: the evaluator can still unlock survival awards before the grace window ends (so H2's goal is not met), the onboarding mirror condition reads a setting that onboarding only writes at Finish, and the drain loops forever when a whole page fails.

| Severity | Count |
| --- | --- |
| Critical | 1 |
| High | 3 |
| Medium | 10 |
| Low | 8 |

## Closure of review-adversary-validate.md

| Old finding | Status | Note |
| --- | --- | --- |
| C1 sender rules enforced only by mirror | **Closed** | Mirror persisted in `PendingStore`; drain is the authority (Outcomes: *Dropped*). |
| C2 re-posts get a new `receivedAtMs` | **Partial** | `Notification.when` and a persisted seen-set help, but `when` is itself unstable for apps that rebuild the builder on each post. See M2 below. |
| H1 concurrent writers | **Closed** | Default process, one lock, write-through. |
| H2 late drains bypass grace | **Partial** | Game time is right, but nothing stops the evaluator from judging a period before grace ends. See H1 below. Also claimed paste rows (M4) and post-grace edits (M10). |
| H3 mirror timing / buffering after turn-off | **Partial** | Turn-off closed. Grant-time capture broken differently: see H2 below. |
| H4 body/address equality | **Closed** | Whitespace collapse plus `senderKey` in the hash. Caveat: `normalizeBody` is now load-bearing for tombstones but not frozen (L1). |
| M1 loose match / null sender | **Closed** | Exact match. Minor contradiction left in the null-sender clause (L2). |
| M2 `dropped` reset | **Partial** | `droppedSeen` added, but when it is sent and how it interacts with clearing is undefined (M3). |
| M3 id reuse after reset | **Closed** | `epoch`. |
| M4 pairing vs paging order | **Closed** | Drain order. |
| M5 two mirror writers / rollback | **Closed** | One provider, re-push after invalidation. New risk it introduced is the critical C1 below. |
| M6 Auto Backup | **Closed** | AD-10 Platform backup plus Gradle check. |
| L1 restore not a drain trigger | **Closed** | Step 9 and rerun flag. |
| L2 guard checked only on entry | **Closed** | Re-checked per page. |
| L3 captured `occurredAt` / integer encoding | **Closed** | |
| L4 enabled vs bound | **Closed** | `listenerConnected` plus component toggle (new risk: M7). |
| L5 older backup loses acked captures | **Closed** (spine) | Deferred row; Story 6.4 copy not yet updated (L7). |
| L6 epics behind the spine | **Open** | Further behind now (L7). |

**Totals:** 13 closed, 4 partial, 1 open.

---

## Critical

### C1: An empty mirror push from a loading or transient state wipes every buffered capture

**Units:** Story 3.9 `smsSenderMirrorProvider`, and the Story 3.8 `setSenderKeys` handler. AD-11 step 7 sits between them.

- **How each obeys:**
  - The provider "derives the set from the active `SenderRule`s when `readSms` is on … otherwise the set is empty" and "pushes on every emission, including the first after app start and after the database provider is invalidated". Its inputs are `settingsProvider` (async) and the sender-rule watch stream (async). The idiomatic Riverpod build is `ref.watch(settingsProvider).valueOrNull?.readSms ?? false` plus `rules.valueOrNull ?? const []`. While either input is `AsyncLoading`, that derives an empty set, and the rule says to push every emission.
  - Kotlin obeys "an empty push clears `PendingStore` and resets `dropped`".
- **How they diverge:**
  - **Every cold start:** the first emission is from loading inputs, so the provider pushes `{}` and Kotlin deletes every message captured while the app was closed. A moment later it pushes the real keys. Capture with the app closed is the main use case, and it would import nothing. Story 3.9's tests use a fake channel and synchronous overrides, so they pass.
  - **Restore:** AD-11 step 7 invalidates the database provider. The rebuild goes through loading, pushes `{}` and clears the store. That contradicts step 6 ("`PendingStore` is left alone; its messages dedupe by `sourceHash`") and Story 6.4 line 154 ("messages still pending on this device are drained after the restore").
  - **Restoring a backup whose `readSms` was false** (taken before capture was enabled) clears the store legitimately under the rule, again contradicting step 6.
  - A careful author who pushes only on `AsyncData` does none of this. Two compliant builds diverge on the core capture path.
- **Proposed rule (AD-9 Mirror, Effects of a push; AD-11 step 6):**
  > `smsSenderMirrorProvider` pushes only when both inputs have data. It never pushes from a loading or error state. Replacing the mirror never deletes pending messages. Pending messages are cleared only by `SmsChannel.clearPending()`. `SmsImportNotifier` calls it only from the command that turns `readSms` from on to off, and that command also resets `dropped`. A restore never clears pending messages, even when it reconciles `readSms` to false. Those messages wait until `readSms` is turned on, or are cleared when the user turns capture off again.

---

## High

### H1: The evaluator can unlock survival awards before grace ends, so late SMS still can't break a period that is already "survived"

**Units:** Epic 4 `AwardEvaluator` (the single listener on `gameSnapshotProvider`, which ticks at every period boundary) and the Story 3.9 drain, which inserts `capturedAt`-dated debits days later.

- **How each obeys:** AD-8 Grace says which transactions a closed period is judged on (game time < `end + 3 days`). It doesn't say *when* a period may be judged. The `survived period` term only needs the period to have "closed with `hp ≥ 0`". So at the boundary tick, the evaluator sees a closed period with `hp ≥ 0` and inserts `survivor` and the streak awards. Unlocks are sticky.
- **How they diverge:** the user opens the app one day after the boundary. The snapshot is built from the database before `drain()` finishes (the drain waits for `recoverOnLaunch` and the first mirror push). So the evaluator judges the period without the pending debits. The drain then inserts them with in-period game time. Survival flips to false and XP drops, but the award stays. Even with no race, any SMS the listener receives on day 2 of the grace window arrives after the unlock. The grace window is meant to admit exactly these late debits, yet it never affects unlocks. This is H2's scenario, just moved earlier.
- **Proposed rule (AD-8 Terms and Grace):**
  > A period is **judged** only when `now ≥ period.end + 3 days`. Before that, its survival is *pending*: it is neither survived nor broken. It doesn't extend or break `periodStreak`, and it earns no period-close XP. No award whose condition depends on its survival can be satisfied. Period-close XP is dated per XP dating once the period is judged. A test asserts that a debit drained on day 2 of grace prevents `survivor`.

### H2: The onboarding mirror condition reads `readSms`, which onboarding writes only at Finish, so grant-time capture depends on build order and leaving the step clears it

**Units:** Story 3.10's SMS step and the onboarding command (Story 1.14: "writes every registered step's values and `onboardingDone = true` inside one `db.transaction`"), and Story 3.9's `smsSenderMirrorProvider`.

- **How each obeys:** the provider pushes keys when "`readSms` is on and either onboarding is done or the onboarding SMS step is showing".
  - **Build A** reads persisted `readSms`. That is false until Finish, so the "step showing" clause is dead.
  - **Build B** treats "step showing" as enough, since the user tapped "Turn on SMS capture".
- **How they diverge:**
  - **Build A:** the mirror is empty when access is granted, so the Connect pass keeps nothing. A bank SMS that arrives on the theme step (after the SMS step) is discarded. At Finish the key add re-runs Connect, which recovers only what is still on screen. A user who swiped the notification away loses it.
  - **Build B:** the mirror holds keys while the step shows. When the user moves to the theme step the step stops showing, so the provider pushes `{}`, and with the current Effects rule that clears what Connect buffered at grant. If the listener is unbound at Finish, the key-add re-run is a no-op (L6), and the "3 added · 1 to review" result is lost.
  - The Draining trigger "onboarding once capture becomes available" is also dead: the guard returns while `onboardingDone` is false. So the drain can run only after the command commits.
- **Proposed rule (AD-9 Mirror; AD-9 Triggers):**
  > During onboarding, the mirror input is the onboarding draft: keys are pushed from the moment the user taps "Turn on SMS capture" until onboarding finishes or is abandoned, whatever step is showing. After that, the mirror follows the persisted `readSms` and `onboardingDone`. (The trigger list says "when the onboarding command commits and capture is `available`", not "onboarding once capture becomes available".)

### H3: Failed messages are re-fetched first, so a page of failures makes the drain loop forever

**Units:** AD-9 Paging ("loops while `more`") and Ack ("a failed message stays pending"), with `fetchPending(limit)`, which always returns the lowest ids.

- **How each obeys:** the drain fetches 500, imports them, and acks the processed ones. A `DataError` (disk full, a locked database, a schema bug that rejects one shape) leaves those ids pending. `more` is true while more than 500 messages remain.
- **How they diverge:** when every message on a page fails (disk full is the realistic case), the next `fetchPending(500)` returns the same 500. Nothing is acked, `more` stays true, and the guard still passes, so the drain spins on the platform channel while holding the single-flight lock. Every `sms_events` tick sets the rerun flag. A restore then waits forever at AD-11 step 1. With fewer failures the drain terminates, but each pass re-tries the same failures first.
- **Proposed rule (AD-9 Kotlin channel; Paging):**
  > `fetchPending(afterId, limit)` returns messages with `id > afterId`. One drain starts at `afterId = 0` and advances it to the last id of each page, so it visits each message at most once. A page with zero processed messages ends the drain, and only the next trigger retries. A drain that ends because of failures doesn't set the rerun flag.

---

## Medium

### M1: "Clears `PendingStore`" is ambiguous about the seen-set, epoch and mirror

**Units:** two Kotlin authors of the empty-push effect.

- **How each obeys:** `PendingStore` "holds the pending messages, the mirror and the seen-set".
  - Author A clears only the pending messages.
  - Author B clears the whole object, which drops the seen-set and maybe regenerates the epoch.
- **How they diverge:** under B, turning capture off and on, or any empty push, forgets the seen-set. Fallback-path re-posts with a new `when` (M2) then duplicate rows. A regenerated epoch makes an in-flight drain's ack a no-op, so already-imported messages come back on the next drain. That is harmless only because of `sourceHash`. Under A neither happens.
- **Proposed rule:** (with C1)
  > `clearPending()` deletes the pending messages and sets `dropped = 0`. The seen-set, the mirror, the epoch and the id counter are kept. The epoch changes only when the store file is unreadable at load.

### M2 (C2 partial): `Notification.when` is not stable across re-posts for apps that rebuild the notification

**Units:** the Story 3.8 fallback extraction (`receivedAtMs = when`) and the persisted seen-set keyed `(address, body, receivedAtMs)`.

- **How each obeys:** `NotificationCompat.Builder` sets `when = currentTimeMillis()` at construction. SMS apps without `MessagingStyle` often rebuild the builder on each re-post (dismissing a heads-up, a new message in another thread, re-sync after boot) without calling `setWhen`.
- **How they diverge:**
  - **Rebuilt notification:** the re-post has a new `when`, so it misses the seen-set and gets a new hash, which means a duplicate auto row or a resurrected ignored row. That is C2 again for these apps.
  - **Changed text field:** a re-post can also change which text field is filled. The collapsed form has only `EXTRA_TEXT`, which is often ellipsized, and the expanded form has `EXTRA_BIG_TEXT`. Then the body differs too.
  - A JVM test with a fixed `when` passes.
- **Proposed rule (AD-9 Fields, Seen-set):**
  > On the fallback path, the seen-set key is `(sbn.key, address, normalizeBody(body))` with no time, and a message seen under that key keeps the `receivedAtMs` of its first sighting. A fallback body that ends in an ellipsis and is a prefix of a seen body under the same `sbn.key` is skipped. The Kotlin `normalizeBody` port runs against a shared vector, like `normalizeSender`. The Story 3.8 device spike records whether each tested SMS app keeps `when` stable.

### M3 (M2 partial): `droppedSeen` timing is undefined

**Units:** a Story 3.9 drain that acks per page and shows the snackbar at the end, and the rerun flag.

- **How they diverge:**
  - **No ack after the snackbar:** the last page's ack happens before the snackbar is shown, so there is no later ack to carry `droppedSeen`. One author adds an empty-ids ack at the end. Another sends `droppedSeen` with the last page's ack, before anything is shown.
  - **Double snackbar:** a rerun drain that starts before the end-of-drain ack reads the same `dropped` and shows the snackbar twice.
  - **Underflow:** after a clear resets `dropped` to 0, a late `droppedSeen` underflows.
- **Proposed rule:**
  > The drain ends with `ack(epoch, [], droppedSeen: n)`, where `n` is the `dropped` value read in this drain. It sends this immediately after enqueueing the snackbar, still inside the single-flight lock. Kotlin subtracts `min(n, dropped)`. The snackbar is enqueued at most once per drain and only for `n > 0`.

### M4: A claimed paste row keeps `capturedAt = null`, so game time depends on whether the user pasted first

**Units:** Story 3.5 claim ("replacing only its `sourceHash`; `origin`, `status` and every other column are kept") and AD-8 game time (`capturedAt ?? createdAt`).

- **How they diverge:** a bank debit on the last day of period P is captured but not yet drained.
  - **User X** doesn't paste. The drain inserts a row with in-period game time, which breaks survival.
  - **User Y** pastes the same SMS four days after `P.end` and approves it. The row's game time is the paste time, which is outside grace. The drain then claims the paste row, so its game time stays late and P survives.

  The same message gives opposite results depending on the order. A user can also farm by pasting late instead of waiting for the drain.
- **Proposed rule (AD-9 Content match case 2; AD-8 Immutable inputs):**
  > A claim sets `capturedAt = receivedAtMs` when it is null, and that is its single set. `origin` stays `paste`. Game time remains `capturedAt ?? createdAt`.

### M5: No story owns the `capturedAt` column, and Story 1.4 (complete v1 schema) is already done

**Units:** Story 1.4 (`done`, transactions table without `capturedAt`), plus Story 3.9 and Epic 4's grace story, each of which needs the column.

- **How they diverge:** both stories, or neither, add the column and the migration. Two `make-migrations` steps for one column conflict, and with neither the grace rule has no input. AD-12 requires a version bump.
- **Proposed rule (AD-8 or Structural Seed, plus correct-course):**
  > `Transaction.capturedAt` (nullable UTC epoch ms) is added by one drift migration owned by Story 3.5, the first story to write `importSms`. It has no backfill, because no `sms` rows exist before Epic 3.

### M6: `MissingPluginException` is also thrown transiently, so a timing glitch in an opted-in flavor reads as "this flavor has no capture"

**Units:** `classifySmsCapture` (`flavorHasNotify` false exactly when `status()` throws `MissingPluginException`) and AD-11 step 6 ("if the capture state is not `available`, set `readSms` to false").

- **How they diverge:** the exception is also thrown when the handler isn't registered yet. That happens when `status()` runs before `configureFlutterEngine` attaches the handler (a `main()` call before `runApp`), in a background isolate, after the engine detaches, and in tests without a mock. Any of these makes an `fdroid` build `unavailable`.
  - The UI says "this build imports by paste only".
  - A restore that runs while this state is cached sets `readSms` to false permanently.
  - The re-derive triggers include "after any channel error". So a `MissingPluginException` from any method flips the state.
- **Proposed rule (AD-9 Availability):**
  > `SmsChannel` is registered in `configureFlutterEngine` before Dart `main` runs. `flavorHasNotify` is decided once per process, by the first `status()` call after `runApp`. After a success it stays true, and a later `MissingPluginException` is treated as a channel error (state `off`, never `unavailable`). AD-11 step 6 sets `readSms` to false only when the state came from a successful `status()` call in this process.

### M7: Component-toggle recovery can fight a bind in progress

**Units:** AD-9 Recovery (toggle on app start and on resume when enabled but not connected) and the Story 3.10 return-from-Settings flow.

- **How they diverge:** the user grants access and returns, which fires a resume. The system is still binding (it takes hundreds of milliseconds), so `listenerConnected` is false and the app toggles the component off and on. That cancels the bind and starts another. If the user also bounces through the restricted-settings page, each resume toggles again. Then:
  - The Connect pass of a bind that was cut off is interrupted part-way. That is safe under the lock, but some on-screen messages may never be captured.
  - Behaviour on some OEMs is unknown. Disabling a listener component may drop it from the approved list.

  One author debounces and another doesn't. Both comply.
- **Proposed rule:**
  > Recovery toggles at most once per app process and never within 5 s of `listenerEnabled` changing from false to true. It runs only when `listenerConnected` is still false 2 s after resume. Story 3.8's device spike confirms on each tested OEM that a toggle keeps the listener approved.

### M8: Low-RAM classification is limited to API ≤ 29, but Settings hides notification access on low-RAM devices on later APIs too

**Units:** `classifySmsCapture(…, lowRam, apiLevel, …)` and the "Turn on SMS capture" flow.

- **How they diverge:** AOSP Settings reports notification access as unsupported whenever `isLowRamDevice()` is true. That covers Android Go devices on API 30+, which are common in India. On those devices the state is `off`. The button opens a screen that is missing or says "not available". After that, the API ≥ 33 restricted-settings guidance shows forever, sending the user down the wrong path. A device that *can* grant access has no issue.
- **Proposed rule (to be verified by the Story 3.8 spike):**
  > The state is `unavailable` whenever `lowRam` is true and `listenerEnabled` is false, on any API level. If the spike shows a Go device on API 30+ that can grant access, narrow the rule to the API levels where access is blocked.

### M9: The local gate doesn't run the Kotlin JVM tests or the Gradle check, and nothing ties a release tag to a passing `build.yml`

**Units:** AD-13 "When CI runs" (the local gate is `flutter analyze` plus `flutter test`; `build.yml` is dispatched before a tag), plus Story 3.1 (`normalizeSender` and the shared vector) and Story 3.8 (the Kotlin port).

- **How they diverge:**
  - **Kotlin drift goes unnoticed:** Story 3.1 adds a vector case. `flutter test` passes, but the Kotlin JVM test (a Gradle `testDebugUnitTest`) doesn't run in the gate. Kotlin now disagrees with Dart, and the story is marked done. The gap shows up only when someone dispatches `build.yml`, possibly many stories later.
  - **Manifest check skipped:** the AD-10 manifest check runs only on release builds, which nobody runs locally for a Dart-only story.
  - **Tag not tied to a passing run:** `release.yml` runs analyze, test and the signed build, but not the mutation test, the `*.g.dart` diff or the reproducibility check. "`build.yml` is dispatched and must pass" names no commit, so a tag can follow a later, untested commit.
- **Proposed rule (AD-13):**
  > The local gate for a story that touches `android/`, `test/fixtures/sender_normalisation.yaml` or `domain/parsing/rules/` also runs `cd android && ./gradlew :app:testFdroidDebugUnitTest` and `flutter build apk --release --flavor fdroid`. `release.yml` calls `build.yml` as a reusable workflow (`workflow_call`) on the tagged commit and signs only if it passes.

### M10: The grace text promises more than the rule delivers: edits and deletes after grace still change survival, and unlocks are sticky

**Units:** the AD-8 Grace sentence ("A later back-dated edit still changes HP but never survival") and Story 1.11 edit/delete.

- **How they diverge:** grace filters transactions by game time, not by when they were edited.
  - An overspent period P has an SMS debit with in-period game time. After grace, the user ignores it, cuts its amount, moves it to another category, or edits its `occurredAt` into P+1. P now survives, and the evaluator unlocks `survivor`.
  - The user then reverts the edit. HP and XP return to what they were, but the award stays.

  An evaluator that follows the rule literally allows this. A tester who reads the sentence expects it to be impossible.
- **Proposed rule (AD-8 Grace), pick one:**
  > (a) Accept: replace "never survival" with "Edits to a transaction can change a closed period's survival; unlocks earned that way are kept (accepted v1 risk)", and add a test that documents it. (b) Close: persist `PeriodJudgement(budgetId, periodStart, survived)` when a period is first judged (H1). It is a fact under AD-2, it is included in backups, and later edits never change it.

---

## Low

### L1: `normalizeBody` is now load-bearing for tombstones and claims but isn't frozen

Changing it after release changes every captured and paste hash. Ignored rows would then resurrect, and unclaimed paste rows would read as claimed.

**Rule:** "Any change to `normalizeBody` or to either hash formula ships with a migration that recomputes `sourceHash` for every row, leaving claimed rows' hashes intact."

### L2: The null-sender clause contradicts itself

AD-9 Fields maps a null sender person to `conversationTitle`, then says "messages from the device user are skipped". But in `MessagingStyle`, a null sender person *is* how the device user's messages are marked.

**Rule:** "A message is from the device user when its sender person is null or equals `MessagingStyle.getUser()` by key. Skip it, unless the style is not a group conversation and its title normalises to a mirrored key, in which case use `conversationTitle`." The Story 3.8 spike records which apps send a null person for incoming messages.

### L3: Future or zero timestamps

A `MessagingStyle` timestamp of 0, or a skewed time (wrong SMSC or device time), puts `capturedAt` far in the future. The debit then falls outside every closed period's grace window and lands in a future period.

**Rule:** "`receivedAtMs ≤ 0` falls back to `postTime`. `occurredAt` and `capturedAt` are `min(receivedAtMs, importNow)`. The hash keeps the raw `receivedAtMs`."

### L4: The drain reads sender-rule authority at an undefined time

A rule removed mid-drain drops later pages but not earlier ones.

**Rule:** "The drain reads the active `SenderRule` set once per page, after the guard re-check."

### L5: The Gradle check can verify that the backup attributes are present, not that the rules "exclude everything"

**Rule:** "The check requires `allowBackup="false"` and that the referenced `dataExtractionRules` and `fullBackupContent` resources contain no `<include>` elements, with a root `<exclude domain=…>` for each domain."

### L6: Connect re-run on key add needs a connected listener instance

When the listener isn't connected, the re-run is silently a no-op, and nothing re-runs it later.

**Rule:** "If not connected, the key-add re-run is deferred to the next `onListenerConnected`, which always runs Connect."

### L7: The epics are further behind the spine (old L6 still open)

- **Story 3.8:** `postTime` instead of `when`; a `(sbn.key, address, body)` seen-set; loose matching; `requestRebind`; `status()` without `listenerConnected` or `lowRam`; `ack(ids)` without `epoch`; no persisted mirror or seen-set; `classifySmsCapture` with 2 arguments.
- **Story 3.9:** the old hash formula on the raw address and body; no `capturedAt`; no drain-side sender authority; the old mirror push.
- **Story 3.10:** "listener keeps buffering while access stays on" contradicts the turn-off clearing.
- **Story 6.4:** step 6 still pushes sender keys, and the confirm copy is missing.
- **Story 1.8:** `AppSettings` still has `lastScanAt` and lacks `notificationAccessAsked`.

**Rule:** none needed in the spine. Run correct-course before Story 3.1.

### L8: `sms_events` while restoring

A tick during a restore sets the rerun flag (L1 fix), and step 9 also calls `drain()`, so two drains run back to back. That is harmless, but it puts a duplicate "Nothing new" snackbar at risk.

**Rule:** "Step 9's `drain()` clears the rerun flag; the rerun runs only if a tick arrives after step 9 starts."

---

## Checked and not raised

- **Two raw senders, one `senderKey`, in the captured hash:** a collision needs an identical normalised body *and* an identical `receivedAtMs` in milliseconds. For two operator routes of one bank header, that means the same message. For `-P` against `-T`, the `-P` copy is dropped on the raw address before hashing.
- **`capturedAt` back-dating by the user:** the SMS app sets the timestamp from the message. Changing the device clock affects `createdAt` equally, so there is no new farming path beyond M4 and M10.
- **Drain authority against the mirror on removal:** a removed key's pending messages are dropped and acked, and the seen-set prevents re-capture. Re-enabling re-runs Connect for what is still on screen. Consistent with Story 3.7.
- **Restore rollback and mirror:** step 7-style invalidation re-pushes from the provider. This is correct once C1 is fixed.
- **`epoch` against ack across pages:** a stale-epoch ack is a no-op, and `sourceHash` absorbs the re-fetch.
- **Persisted mirror going stale while the engine is dead:** harmless now that the drain is the authority.
