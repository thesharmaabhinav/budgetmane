# Spine validation: BudgetMane, 2026-10-21

**Target:** `ARCHITECTURE-SPINE.md` (status final, updated 2026-10-21, uncommitted amendment for the notification-listener pivot)
**Gate:** `lint_spine.py` (0 findings) + 4 independent reviewers: rubric walker, versions & reality check, adversary, drift / brownfield.
**Spine changed by this run:** no.

## Verdict

**Not ready for Epic 3.** AD-1 to AD-8 and AD-12 hold and match the shipped Epics 1–2 code. The rewritten AD-9 leaves the native capture state undefined: the sender-key mirror, the seen-set, `PendingStore` ids and `dropped`. It also relies on two Android API assumptions that the platform contradicts. Close the critical findings and the AD-9 high findings before Story 3.8 starts.

| Reviewer | Verdict | C | H | M | L | File |
| --- | --- | --- | --- | --- | --- | --- |
| Rubric walker | pass-with-fixes | 1 | 2 | 8 | 11 | `review-rubric-validate.md` |
| Versions & reality | pass-with-fixes | 0 | 3 | 6 | 5 | `review-versions-validate.md` |
| Adversary | not ready (AD-9) | 2 | 4 | 6 | 6 | `review-adversary-validate.md` |
| Drift / brownfield | pass-with-fixes | 0 | 3 | 7 | 9 | `review-drift-validate.md` |

The counts are each reviewer's own. The findings below are deduplicated across reviewers.

## Critical

**C1. The sender-key mirror has no defined lifetime, and Dart never re-checks the sender** (AD-9 Mirror, AD-2). *Raised by:* rubric, adversary, drift.
- The spine never says whether the mirror is saved to disk or when it is pushed apart from rule changes. After a reboot or an OEM kill, the listener can start with an empty mirror and drop every bank SMS silently. That breaks CAP-2.
- The drain never checks a captured message's `senderKey` against the active `SenderRule`s, so a sender the user removed is still imported until the mirror catches up.
- AD-2's closed list of persisted facts says nothing about the native stores (`PendingStore`, the mirror, the seen-set).
- *Fix:*
  - Persist the mirror next to `PendingStore` and push it on app start, in onboarding and on every rule change.
  - Make the drain discard messages whose `senderKey` isn't active.
  - Extend AD-2 to name the native capture stores as disposable caches that are not game state.

**C2. Re-posted notifications create duplicate rows and bring ignored rows back** (AD-9 Fields/Importing). *Raised by:* adversary, rubric M2.
- In the fallback path `receivedAtMs = postTime`, which changes on every re-post. The 500-entry seen-set is not said to survive a process restart, so the same SMS gets a new `sourceHash`. That defeats deduplication and tombstones.
- *Fix:* persist the seen-set, or hash fallback messages without `postTime` and dedupe on `(senderKey, normalizeBody)` within a time window.

## High

**H1. `requestRebind` does not recover an OEM-killed listener** (AD-9 Connect, Deferred). *Raised by:* versions.
- AOSP `ManagedServices.setComponentState` does nothing unless the app called `requestUnbind` first.
- *Fix:* toggle the listener component with `setComponentEnabledSetting`, or call unbind then rebind. Confirm on a device spike, and correct the Deferred row.

**H2. `Telephony.Sms.getDefaultSmsPackage()` returns null on API 30+ without `<queries>`** (AD-9 Filter). *Raised by:* versions.
- Without the `<queries>` entry, every notification is rejected while access shows as granted.
- *Fix:*
  - The `src/notify/` manifest declares `<queries>` for `android.provider.Telephony.SMS_DELIVER`.
  - The AD-10 CI check asserts it is present.
  - A null default package is discarded and reported in `status()`.

**H3. The Deferred Google Play row contradicts Play's SMS policy.** *Raised by:* versions.
- Play forbids getting SMS data through "alternative methods". Reading bank SMS through notification access is such a method, and no separate Play policy for notification access was found.
- This weakens the first reason the change proposal gives for the pivot ("store / policy risk"). The privacy reason still stands.
- *Fix:*
  - Rewrite the row: a `play` flavor ships paste-only, or applies for the "SMS-based money management" exception.
  - Record this as a risk in the memlog and the SPEC.
  - Decide whether the pivot rationale needs restating.

**H4. Turning capture off doesn't stop the listener** (AD-9 Mirror, Settings). *Raised by:* rubric H1, adversary H3.
- With `readSms = false`, the listener keeps buffering up to 2000 messages and imports them later. That contradicts AD-9's own Prevents line.
- The mirror push is not tied to onboarding, so messages still on screen at grant time can be dropped.
- *Fix:*
  - Push an empty mirror (or a disabled flag) whenever capture is off, and clear `PendingStore`.
  - Push the mirror before `openSmsCaptureSettings()` in onboarding.

**H5. A message the repository rejects is never acked** (AD-9 Outcomes). *Raised by:* rubric.
- A validation failure counts as *failed*, so the message is retried on every drain and pushes real messages toward `dropped`.
- *Fix:* count a domain-validation rejection as *processed* (unparsed) and keep *failed* for I/O errors only.

**H6. Late drains bypass AD-8's grace window.** *Raised by:* adversary.
- `createdAt` is the drain time, so a debit drained after `period.end + 3 days` can't fail a survived period, and sticky awards can unlock.
- *Fix:* for captured messages, judge grace on `receivedAtMs`, or store `createdAt = min(drain time, receivedAtMs + ε)`.

**H7. `PendingStore` has two native writers and no serialisation rule.** *Raised by:* adversary H1, rubric M4.
- The listener and `ack` both write the file, and nothing pins them to one process, so messages can be lost.
- *Fix:* all access goes through one synchronized Kotlin object in the app's main process (no `android:process`).

**H8. Paste and capture content matching is too strict.** *Raised by:* adversary.
- Notification text differs from the pasted SMS in newlines and spaces, and `normalizeBody` doesn't collapse whitespace. Claims miss, and the same spend hits the bar twice.
- *Fix:* `normalizeBody` collapses runs of whitespace. Add a fixture of notification-versus-paste pairs.

**H9. The memlog was not updated for the pivot.** *Raised by:* drift, rubric, versions.
- It has no 2026-10-21 entries, and about 12 READ_SMS-era decisions are still marked `[ADOPTED]`.
- The memlog is the decision authority, so a later Update run would bring the inbox design back. The SPEC and UX memlogs have the same gap.
- *Fix:* append the 2026-10-21 decisions and mark each superseded entry.

**H10. CI no longer gates merges.** *Raised by:* drift.
- Since `d6315b2` ("removing git checks", 2026-10-20), `build.yml` runs only on `workflow_dispatch`.
- So the AD-1 architecture test, the AD-10 manifest guard, the AD-12 generated-code diff and the AD-13 reproducibility checks never run on push or on a PR.
- *Fix:* restore the push and PR triggers, or amend AD-13 and record the decision.

## Medium (deduplicated)

- **Restore rollback:** AD-11 step 6 now makes a channel call (`setSenderKeys`) inside the steps 4–6 rollback window, so a channel error undoes a restore that had succeeded. Move the call to step 8 or later.
- **Drain triggers:** cold start is not one.
- **Low-RAM devices:** notification listeners are disabled on low-RAM (Go) devices up to Android 10, which minSdk 24 includes. Add an `unavailable` reason.
- **`androidx.core`:** the version is not pinned, and 1.19.1 needs compileSdk 37. Pin ≤ 1.18.0.
- **Matching rules:**
  - "Loosely matches" is undefined.
  - So is a `MessagingStyle` message that has no sender person.
  - How SMS apps title their notifications is an unrecorded assumption that no real-device capture has checked.
- **`PendingStore` bookkeeping:**
  - `dropped` has no reset rule.
  - Ids can be reused after a store reset.
  - The claim pairing order can't be kept across pages ordered by id.
- **Mirror writers:** two code paths push the mirror, and a rollback leaves the restored keys in it.
- **Backup outside AD-11:** Android Auto Backup and device transfer bypass AD-11. The code already sets `allowBackup="false"`; ratify that in the spine.
- **Kotlin test:** the JVM test of notification field extraction has no workable harness named.
- **Android 15 redaction:** the wording is slightly off. A redacted notification has an empty sender and is dropped before parsing.
- **Code behind the spine** (Story 3.8 owns these):
  - `AppSettings` still has the removed fields and lacks `notificationAccessAsked`.
  - `build.gradle.kts` still has `smsFlavors` and still allows SMS permissions.
  - The `build.yml` permission check covers only `INTERNET` and `READ_SMS`.
  - The `src/notify` rename is staged but not committed.
- **Spine behind the code:**
  - `ui/` imports `flutter_riverpod`, `intl` and `phosphoricons_flutter`, and `architecture_test` allows it. AD-1 should ratify this.
  - The Stack leaves out `phosphoricons_flutter` and the vendored SQLite build hook.
  - AD-9 doesn't say where Dart learns `flavorHasNotify`.
- **Sources out of line:**
  - In `epics.md`, UX-DR19 and UX-DR20 still talk about scans, the paste hash uses the raw body, and the backup name uses `HHmm`.
  - Story 6.4 steps 1, 2, 4, 7 and 9 contradict AD-11.

## Low (deduplicated)

- **Pivot leftovers:**
  - `game-catalog.md:43` still says "SMS inbox".
  - The frontmatter `sources` still cites Kharcha's READ_SMS module.
  - A diagram node is still named `scan`.
  - `readSms` kept its old name but changed meaning.
- **Stale structure:**
  - The Bootstrap note still describes the `dart create` template.
  - The structure tree is missing `ui/shell` and `state/registries`.
  - `main.dart` imports `data/`, which the import table doesn't allow.
- **Unconfirmed or untidy:**
  - The India 2027 date for developer verification is not confirmed by Google.
  - The API 24–26 way to check whether access is on, and the fallbacks for opening Settings, are not given.
  - The restricted-settings hint can show to users who simply declined.
  - No owner is named for `openAppDetails()`.
  - "Reconcile `readSms`" in AD-11 step 6 is ambiguous.
  - The conditional Story 2.12 sits in the backlog, which keeps Epic 2 "in progress".

## Confirmed correct

- Every Stack version matches `pubspec.lock` and pub.dev, and minSdk/targetSdk 24/36 is correct.
- `ACTION_NOTIFICATION_LISTENER_DETAIL_SETTINGS` is API 30+.
- Calling `getActiveNotifications` after `onListenerConnected` works as described.
- Android 13 treats notification access as a restricted setting.
- Android 15 redacts OTP notifications for untrusted listeners.
- Developer verification started on 2026-09-30, with a global rollout in 2027.
- Every architecture edit in section 4.2 of the change proposal is in the spine, and SPEC, UX and Epics 3/5/6 agree with the new AD-9.
- The restore/drain lock and the ack rules hold up under adversarial pairing.

## Recommended next step

Run an **Update** of the spine (`bmad-architecture update`). In order:
1. Log the 2026-10-21 decisions and supersessions in the memlog.
2. Close C1, C2 and H1–H8 in AD-9, AD-2 and AD-11.
3. Rewrite the Play row in Deferred and decide on the pivot rationale.
4. Ratify the shipped code (the AD-1 `ui/` imports, the Stack, `allowBackup`).
5. Decide whether CI triggers come back.

Then apply the epic and story fixes (Story 6.4, UX-DR19/20) through `bmad-correct-course` or the story specs.
