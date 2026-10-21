---
review: versions-and-reality-check
target: ARCHITECTURE-SPINE.md (updated 2026-10-21, after the validate findings were resolved)
reviewer: independent (versions & reality)
date: 2026-10-21
prior: reviews/review-versions-validate.md (its confirmations are not repeated here)
verdict: pass-with-fixes (2 high findings to fix before Story 3.8 is written against AD-9 Recovery / Fields)
---

# Versions & Reality Check, update 3: BudgetMane spine

## Method

- Read the spine (403 lines), the `git diff` against HEAD and `.memlog.md` entries 84-100. Only claims that are new since `review-versions-validate.md` are checked.
- AOSP sources were downloaded with `?format=TEXT` from android.googlesource.com:
  - `ManagedServices.java` from `main` and from every release branch `nougat-release` … `android16-release`
  - `NotificationManagerService.java`, `PackageManagerService.java` (`main`, `android15-release`), `Notification.java`, `NotificationListenerService.java`, `Telephony.java` and `telephony/common/.../SmsApplication.java`
- Downloaded `androidx.core:core:1.18.0` from Google Maven and read its `aar-metadata.properties`, its POM and the class constant pools.
- Read the AGP 9.1.0 release notes, the Auto Backup guide, and the Play policy pages answer/16558241 and answer/10208820.
- Repo files read: `pubspec.yaml`, `pubspec.lock`, `android/settings.gradle.kts`, `android/gradle/wrapper/gradle-wrapper.properties`, `android/gradle.properties`, `android/app/build.gradle.kts`, `android/app/src/main/AndroidManifest.xml`, `third_party/sqlite/README.md`. Also the local Gradle cache and the pub cache.

## Confirmed (no action)

| Claim (spine line) | Evidence |
| --- | --- |
| A `<queries>` entry for `SMS_DELIVER` is enough for `getDefaultSmsPackage` on API 30+ (l.147) | `Telephony.java` javadoc quotes exactly that block. `SmsApplication.getApplication` then queries the same package for `WAP_PUSH_DELIVER`, `RESPOND_VIA_MESSAGE` and `SENDTO` (`SmsApplication.java:256-445`), but package visibility is granted per package, so one matching intent filter makes the other components visible too. On API 29+ the default package comes from `RoleManager.getSmsRoleHolder` (`SmsApplication.java:538-546`). |
| `NotificationManagerCompat.getEnabledListenerPackages` in androidx.core 1.18.0 (l.166) | The method name is in the constant pool of `androidx/core/app/NotificationManagerCompat.class` in `core-1.18.0.aar`. |
| `NotificationCompat.MessagingStyle` APIs the Fields rule needs (l.149-150) | `extractMessagingStyleFromNotification`, `getMessages`, `getConversationTitle`, `isGroupConversation` and `getUser` are on `MessagingStyle`. `getPerson`, `getTimestamp` and `getText` are on `Message`. All are in the 1.18.0 class files. |
| `ActivityManager.isLowRamDevice()`; low-RAM NLS restriction applies at API ≤ 29 (l.166, l.205) | `NotificationListenerService.java:103-104` (main): "…cannot get notification access or be bound by the system on low-RAM devices running Android Q (and below)". `isLowRamDevice` is API 19, below minSdk 24. |
| `isGroupConversation` semantics (l.150) | `Notification.java` ~l.9148-9157: for apps targeting P or later it returns the explicit flag, so named non-group 1:1 conversations are possible. For apps targeting below P it returns true whenever a title is set. On the listener side, the compat extractor restores the stored extra. |
| `conversationTitle` on 1:1 styles | `setConversationTitle` javadoc (~l.8953-8965): the title may be null. From R on it is ignored for display when a shortcut is set, but the extra is still present. So using it as a fallback is legal, with the caveat in M1. |
| `Notification.when` documented meaning (l.151) | `Notification.java:317-342`: "Notification of a new chat message should be stamped when the message was received." This is guidance to apps, not something the platform enforces (see H2). |
| androidx.core 1.18.0 needs compileSdk 36; 1.19+ needs 37 (l.326) | `aar-metadata.properties` of 1.18.0: `minCompileSdk=36`, `minAndroidGradlePluginVersion=8.9.1`. The POM depends on `kotlin-stdlib 2.1.20`. Maven metadata lists 1.19.0 and 1.19.1, and the prior review recorded `minCompileSdk=37` for 1.19.1. |
| 1.18.0 works with AGP 9.1.0, KGP 2.4.0 and Gradle 9.3.1 | AGP 9.1.0 release notes: minimum and default Gradle 9.3.1; KGP minimum 2.2.10; API ≤ 37. 1.18.0 needs AGP ≥ 8.9.1 and stdlib 2.1.20 ≤ KGP 2.4.0. |
| Stack matches the repo | `android/settings.gradle.kts:22-23` sets AGP 9.1.0 and KGP 2.4.0. `gradle-wrapper.properties` sets gradle-9.3.1. `build.gradle.kts:40,50-51` sets compileSdk 36, minSdk 24 and targetSdk 36. `pubspec.yaml` constraints equal the Stack column, including `phosphoricons_flutter ^1.1.1`, `flutter_lints ^6.0.0` and `integration_test` (SDK). `third_party/sqlite/README.md` says SQLite 3.54.0 is bundled by `sqlite3 3.7.1`. The lock pins were re-confirmed by the prior review. |
| Play SMS policy (l.403) | answer/16558241 still says: "You may not use alternative methods (including other permissions, APIs, or third-party sources)…". answer/10208820 still lists "SMS-based money management" (READ_SMS, RECEIVE_SMS, RECEIVE_MMS, RECEIVE_WAP_PUSH; budgeting example) under the "temporary exception" heading. Neither page mentions notification access. |
| Developer-verification row (l.400) | It was reworded per the prior L1. Not re-checked. |

## Findings

### Critical

None.

### High

**H1. The component-toggle recovery is narrower than stated, and on API 35+ it can silently revoke notification access**

- **Location:** AD-9 → Listener → Recovery (l.161); Deferred "OEM battery managers" (l.396).
- **Claim:** "toggles the listener component off and on with `setComponentEnabledSetting(…, DONT_KILL_APP)` so the system rebinds it."
- **Evidence:**
  1. **The broadcasts are coalesced.**
     - With `DONT_KILL_APP`, `PackageManagerService` does not broadcast at once. It adds the component to `mPendingBroadcasts` and sends one `PACKAGE_CHANGED` after `BROADCAST_DELAY` = 1 s, or 10 s during boot (`PackageManagerService.java:944-945, 4062-4103`, main and android15-release).
     - A disable and an enable inside that window therefore produce one broadcast, delivered while the component is enabled again.
     - NMS forwards that broadcast to `ManagedServices.onPackagesChanged` (`NotificationManagerService.java:2028, 10314`), which calls `rebindServices(false, USER_ALL)` (`ManagedServices.java:1051-1052`).
     - The toggle is in effect "send `PACKAGE_CHANGED`". It does not unbind and bind again.
  2. **It binds only what the system thinks is unbound.**
     - `rebindServices(false, …)` does not unbind an approved component (`ManagedServices.java:1454-1487`).
     - `registerServiceLocked` returns early with "Not registering … is already bound" when the binding tag is still in `mServicesBound`. After `onServiceDisconnected` (process killed), the tag stays there and the system relies on `BIND_AUTO_CREATE` to restart it.
     - So the toggle recovers only a listener whose binding the system has dropped, for example after `onBindingDied` when the rebind was skipped, or after an unbind. It does not help when the system still holds the binding but the process is gone.
  3. **API 35+ revocation hazard.**
     - From `android15-release` onward (absent in `nougat` … `android14-release`; present in `android15-release`, `android16-release` and `main`), `onPackagesChanged` calls `trimApprovedListsForInvalidServices` (`ManagedServices.java:1042-1045, 1311-1335`).
     - That method removes an approved component when `componentHasBindPermission` is false.
     - `componentHasBindPermission` uses `getServiceInfo` without `MATCH_DISABLED_COMPONENTS` (`ManagedServices.java:975-981, 1842-1853`), so it returns null for a **disabled** component.
     - If the coalesced broadcast is delivered while the listener is still disabled, the system **deletes the user's notification-access grant**. This happens when the enable call is delayed past 1 s: an `await` between the calls, a crash or process kill between them, or two separate channel calls.
     - The state then becomes `off`, and the user must re-grant access through restricted settings.
  4. **Startup race.**
     - `listenerConnected` is an in-process flag. On a cold start where the system is about to reconnect the listener (`BIND_AUTO_CREATE`), the app can see "enabled but not connected" and toggle needlessly.
     - That is harmless only if point 3 is avoided.
- **Fix:**
  - State in AD-9 that both `setComponentEnabledSetting` calls run back-to-back in one synchronous Kotlin method, with no suspension or handler hop between them, and that the enable call runs in a `finally` block.
  - Never toggle within a few seconds of process start. Wait for a grace period such as 3 s for `onListenerConnected`.
  - Add to the Story 3.8 spike: API 35/36 with an artificial 2 s gap, to prove the revocation risk; and a force-stop and kill case, to show which cases the toggle actually recovers.
  - Reword the Deferred row from "recovers a listener that is enabled but not connected" to "recovers a listener whose binding the system dropped; a killed process with a live binding is restarted by the system".
  - Add a memlog `(version)` entry with these AOSP references.

**H2. The `receivedAtMs` used for dedupe and the hash is not stable across re-posts on the non-MessagingStyle path**

- **Location:** AD-9 → Fields (l.151: "`receivedAtMs` is `Notification.when`, or `postTime` only when `when` is 0"); Seen-set (l.152); capture hash (l.188); "identical messages at different times stay separate rows" (l.200).
- **Evidence:**
  - The platform default for `when` is the **build time** of the `Notification` object. `Notification()` sets `this.when = System.currentTimeMillis()` (`Notification.java:2741-2750`).
  - `Notification.Builder` keeps that value unless the app calls `setWhen`, and the platform itself distinguishes "app-provided" from default (`hasAppProvidedWhen()`: `when != 0 && when != creationTime`, `Notification.java:4333-4335`).
  - The javadoc's "stamp a chat message when it was received" (l.330) is guidance only.
  - An SMS app that rebuilds its notification (a new message in the same thread, reboot re-post, mark-read sync, channel change) and does not call `setWhen(smsDate)` gives a new `when` each time. The tuple `(address, body, receivedAtMs)` then misses the seen-set and the pending store, the capture `sourceHash` differs, and AD-9 deliberately keeps "identical messages at different times" as separate rows. Each re-post becomes a **duplicate debit**, which drains HP.
  - `Message.timestamp` on the MessagingStyle path is also app-chosen ("Time at which the message arrived", `Notification.java` ~l.9773), but every platform example passes the stored message time. The risk there is lower.
  - No public source documents Google Messages' or Samsung Messages' `when` behaviour (searched). Only the Story 3.8 spike can settle it.
- **Fix:**
  - On the non-MessagingStyle path, do not let `when` alone define identity. For example, key the seen-set on `(sbn.key, address, normalizeBody(body))`. Store the **first-seen** `when` (or `postTime`) as `receivedAtMs`, and reuse it on later re-posts of the same key and body.
  - Alternatively, accept fallback-path messages only as `review` with a content match against recent rows.
  - Add re-post scenarios (second message in the thread, reboot, mark-read elsewhere) to the Story 3.8 spike's checklist for both Google Messages and Samsung Messages, and record whether `when` and `Message.timestamp` stay constant.

### Medium

**M1. A null sender `Person` means "the device user" in the platform contract, but AD-9 treats it as the other party**

- **Location:** AD-9 → Fields (l.150: "A message with a null sender person takes `conversationTitle` as `address` … Messages from the device user are skipped.")
- **Evidence:**
  - `Notification.MessagingStyle.Message` constructors (`Notification.java` ~l.9042, 9064, 9758, 9775, 9794): "sender … Should be `null` for messages by the current user, in which case the platform will insert the user set in `MessagingStyle(Person)`."
  - `getMessageFromBundle` (~l.10036-10055) leaves the sender null when neither `KEY_SENDER_PERSON` nor `KEY_SENDER` is present.
  - So, under the contract, a null sender **is** the device-user signal. The spine maps it to the other party and also says device-user messages are skipped, without defining how to detect them.
  - Messages carrying `KEY_REMOTE_INPUT_HISTORY` (inline replies) are also the user's own.
- **Fix:**
  - Define detection: a message is from the device user when `isRemoteInputHistory`, or when its `Person` has the same key (else name) as `style.user`.
  - Keep the null-sender to `conversationTitle` fallback only as an explicit workaround for non-conforming apps, and record which apps need it from the Story 3.8 fixtures.
  - Note that in a conforming app the fallback would attribute the user's own sent text to the bank. Impact is low, because Indian bank headers can't be replied to and such bodies rarely parse.

**M2. AD-10 "dataExtractionRules … that exclude everything" needs explicit rules, and the Gradle check must read the XML**

- **Location:** AD-10 → Platform backup (l.218) and Enforcement (l.223).
- **Evidence:**
  - The Auto Backup guide (developer.android.com/identity/data/autobackup) says: "For apps targeting Android 12 (API level 31) or higher … On devices from some device manufacturers, specifying `android:allowBackup="false"` disables cloud-based backup … but doesn't disable device-to-device transfers." That confirms the spine's reason for adding `dataExtractionRules`.
  - The same page says: "If there are no rules for a particular backup mode, such as if the `<device-transfer>` section is missing, that mode is fully enabled". It documents a third section, `<cross-platform-transfer platform="ios">`.
  - There is no single "exclude everything" switch. Exclusion means `<exclude>` rules for each domain (`root`, `file`, `database`, `sharedpref`, `external`, `device_root`, `device_file`, `device_database`, `device_sharedpref`) in **each** section.
  - The guide does not say how D2D behaves with an all-exclude section, so it needs a device test.
  - `fullBackupContent` matters only on API ≤ 30, where `allowBackup="false"` already disables everything. It is harmless.
  - Repo state:
    - `android/app/src/main/AndroidManifest.xml:4` has only `allowBackup="false"`. There is no `res/xml/` directory.
    - The Gradle check (`build.gradle.kts:138-145`) tests only `allowBackup`. This is pending code, not a spine error.
- **Fix:**
  - Specify the rules file in AD-10 as `<cloud-backup>`, `<device-transfer>` and `<cross-platform-transfer>`, each with `<exclude>` for every domain listed above. Do not use an empty section.
  - Have the Gradle check resolve `@xml/…` from the merged resources and assert that the rules are present, not just the attribute.
  - Add an `adb shell bmgr backupnow` plus D2D (`adb shell bmgr` transport `d2d`, or a real Pixel transfer) check to the story that implements it.

### Low

**L1. The Play row now contradicts AD-9 and AD-10 as written**

- **Location:** Deferred → Play (l.403) against AD-9 Flavors (l.203: "No flavor ever declares `READ_SMS`…") and AD-10 (l.222).
- **Evidence:** the "SMS-based money management" exception covers READ_SMS, RECEIVE_SMS, RECEIVE_MMS and RECEIVE_WAP_PUSH only (answer/10208820), and it sits under "temporary exception". "Capture on Play would need the exception" therefore implies a READ_SMS flavor, which AD-9 and AD-10 forbid unconditionally.
- **Fix:** append "…which would require amending AD-9 (READ_SMS ban) and AD-10's SMS-permission check for that flavor".

**L2. Calling `getDefaultSmsPackage()` on every post is expensive**

- **Location:** AD-9 → Filter (l.147: "read on every post").
- **Evidence:**
  - Each call runs `SmsApplication.getApplicationCollectionInternal`. That is at least six `PackageManager` binder queries (SMS_DELIVER, WAP_PUSH_DELIVER, RESPOND_VIA_MESSAGE, SENDTO, plus the changed/provider/sim-full receivers) and a `RoleManager` call (`SmsApplication.java:256-445, 475-546`).
  - It runs on the listener's main thread for **every** notification from **every** app, before the package filter can reject it.
- **Fix:** cache the package. Refresh it in `onListenerConnected`, on a short TTL such as 60 s, and on any miss where the posting package looks like a messaging app. Or compare `sbn.packageName` against the cached value first and re-read only when it differs and the TTL has expired.

**L3. "Declared explicitly" does not pin androidx.core against conflict resolution**

- **Location:** Stack (l.326).
- **Evidence:**
  - Gradle picks the highest requested version.
  - `share_plus 13.3.1` already requests `androidx.core:core-ktx:1.16.0` (pub cache `share_plus-13.3.1/android/build.gradle.kts:67`).
  - A future plugin upgrade that requests 1.19.x would silently lift the app to a version needing compileSdk 37. The AAR metadata check would then fail the build. That failure is loud but surprising.
- **Fix:** declare it as `implementation("androidx.core:core:1.18.0") { version { strictly("1.18.0") } }`, or say in the Stack note that a plugin bump may force the compileSdk 37 decision.

**L4. Informational version notes**

- AGP 9.1.1 exists (the 9.1 release notes cite "Android Gradle plugin 9.1.1 supports Android API level 37.0"), and the AGP release page lists 9.4.0 (September 2026) as the newest.
- The repo's 9.1.0 is valid with Gradle 9.3.1. Moving to 9.4 needs Gradle ≥ 9.6.0. No action is needed for v1. Record the pin rationale if AD-13 reproducibility is reviewed.
- `android.newDsl=false` (`gradle.properties`) is temporary: the AGP 9.4 page says AGP 10 makes the new Variant API mandatory. Note it for the toolchain bump.

**L5. The code still lags the spine (already tracked)**

- `build.gradle.kts:13-15, 56-57, 100-151` still uses `smsFlavors` and `src/sms/`.
- `src/notify/` is empty.
- There is no `<queries>`, no `dataExtractionRules`, and no listener-service or `SMS_DELIVER` checks.
- memlog line 100 assigns this to Story 3.8. No spine change is needed. Make sure Story 3.8 also covers M2's XML rules.

## Counts

- Critical: 0
- High: 2
- Medium: 2
- Low: 5

## Sources

- AOSP ManagedServices (main and release branches): https://android.googlesource.com/platform/frameworks/base/+/refs/heads/main/services/core/java/com/android/server/notification/ManagedServices.java (compare `refs/heads/android14-release` against `android15-release` for `trimApprovedListsForInvalidServices`)
- AOSP PackageManagerService: https://android.googlesource.com/platform/frameworks/base/+/refs/heads/main/services/core/java/com/android/server/pm/PackageManagerService.java
- AOSP NotificationManagerService: https://android.googlesource.com/platform/frameworks/base/+/refs/heads/main/services/core/java/com/android/server/notification/NotificationManagerService.java
- AOSP Notification.java: https://android.googlesource.com/platform/frameworks/base/+/refs/heads/main/core/java/android/app/Notification.java
- AOSP NotificationListenerService.java: https://android.googlesource.com/platform/frameworks/base/+/refs/heads/main/core/java/android/service/notification/NotificationListenerService.java
- AOSP Telephony.java: https://android.googlesource.com/platform/frameworks/base/+/refs/heads/main/core/java/android/provider/Telephony.java
- AOSP SmsApplication.java: https://android.googlesource.com/platform/frameworks/base/+/refs/heads/main/telephony/common/com/android/internal/telephony/SmsApplication.java
- androidx.core 1.18.0 AAR and POM: https://dl.google.com/android/maven2/androidx/core/core/1.18.0/core-1.18.0.aar, https://dl.google.com/android/maven2/androidx/core/core/maven-metadata.xml
- AGP 9.1.0 release notes: https://developer.android.com/build/releases/agp-9-1-0-release-notes ; current AGP: https://developer.android.com/build/releases/gradle-plugin
- Auto Backup / data extraction rules: https://developer.android.com/identity/data/autobackup
- Play policy: https://support.google.com/googleplay/android-developer/answer/16558241 and https://support.google.com/googleplay/android-developer/answer/10208820
- MessagingStyle references: https://developer.android.com/reference/androidx/core/app/NotificationCompat.MessagingStyle.Message
