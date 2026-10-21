---
review: versions-and-reality-check
target: ARCHITECTURE-SPINE.md (amended 2026-10-21, NotificationListenerService capture)
reviewer: independent (versions & reality)
date: 2026-10-21
verdict: pass-with-fixes (2 high findings must be fixed before Epic 3 stories are written against AD-9)
---

# Versions & Reality Check: BudgetMane spine (2026-10-21 amendment)

## Method

- Read the spine and `.memlog.md`. The memlog's last entry is dated 2026-10-16; **nothing records verification of the 2026-10-21 NotificationListenerService amendment**, so each new Android claim was checked here from primary sources.
- Compared the Stack table against `pubspec.yaml`, `pubspec.lock`, `android/app/build.gradle.kts`, `android/settings.gradle.kts`, `android/gradle.properties` and the local `flutter --version`.
- Queried pub.dev's API for the latest version of every Stack package, and Google Maven for `androidx.core`.
- Read AOSP `main` sources (android.googlesource.com): `NotificationListenerService.java`, `NotificationManagerService.java`, `ManagedServices.java`, `Telephony.java`, `Notification.java`. Also read the `android.provider.Settings` reference page.
- Fetched the Google Play policy pages and the Android developer verification pages.

## Confirmed (no action)

| Claim | Evidence |
| --- | --- |
| Flutter 3.47.7 stable | Local `flutter --version`: 3.47.7, stable, framework 2026-10-08 |
| Dart `sdk: ^3.13.0` | `pubspec.yaml:7`; `pubspec.lock:1005` |
| drift 2.35.2 / drift_dev 2.35.1 / drift_flutter 0.3.1 | lock pins exactly these, and they are the latest on pub.dev (drift_dev 2026-09-30, drift_flutter 2026-07-11) |
| `sqlite3_flutter_libs` EOL, transitive only | lock: `0.6.0+eol` transitive; `sqlite3 3.7.1` with the source build hook (`pubspec.yaml:40-48`) |
| flutter_riverpod 3.4.3, intl 0.20.3, archive 4.5.2, path_provider 2.1.6, file_picker 13.1.0, share_plus 13.3.1, uuid 4.6.0, crypto 3.0.7 | lock pins each one, and each is the latest on pub.dev (2026-10-21) |
| minSdk 24 / targetSdk 36 | `android/app/build.gradle.kts:50-51`. targetSdk 36 meets Play's 2026 target-API floor. Every NLS API used is API ≤ 24 except the detail-settings action, which the spine gates on API 30. |
| `ACTION_NOTIFICATION_LISTENER_DETAIL_SETTINGS` on API 30+ | Settings reference: "Added in API level 30". It takes `EXTRA_NOTIFICATION_LISTENER_COMPONENT_NAME`. `ACTION_NOTIFICATION_LISTENER_SETTINGS` is API 22. |
| `getActiveNotifications()` in `onListenerConnected` | NLS javadoc: "The service should wait for the onListenerConnected() event before performing this operation." (NLS.java ~l.1017) |
| Android 13+ restricted settings cover notification access for some sideloaded installs, with no public detection API | Kaspersky and Chrome Unboxed coverage; GrapheneOS thread; F-Droid client issue #2680 (Android 13, F-Droid 1.17 installs blocked); the "Allow restricted settings" App-info menu. API 33 is the right floor for notification access, unlike READ_SMS's API 35 noted in the memlog. |
| Android 15 redacts sensitive (OTP) notifications for untrusted listeners | NMS.java uses `redactSensitiveNotificationsFromUntrustedListeners()`. Trust requires `RECEIVE_SENSITIVE_NOTIFICATIONS`, platform signing, the app-op, or a CDM association (NMS.java ~l.13173-13198). Android 15 behaviour-changes page; Phone Link breakage reports. |
| MessagingStyle carries per-message timestamp + Person | `Notification.MessagingStyle.Message` (timestamp, Person); `MAXIMUM_RETAINED_MESSAGES = 25` (Notification.java:8843), so reposts carry history. The spine's dedupe on `(address, body, receivedAtMs)` is the right response. |
| Developer verification: regional enforcement from 2026-09-30, global in 2027 | developer.android.com/developer-verification and the Android Developers blog (2026-03-30, with an updated note) |

## Findings

### Critical

None.

### High

**H1. `requestRebind` does not recover an OEM-killed listener**

- **Location:** AD-9 → Listener → Connect ("On app start, when access is enabled, the app calls `requestRebind` so an OEM-killed listener comes back"). Also Deferred → "OEM battery managers unbinding the listener" ("`requestRebind` on app start recovers most cases").
- **Claim:** calling `requestRebind` on app start rebinds a listener that was killed or unbound.
- **Found:**
  - The javadoc says: "Request that the listener be rebound, after a previous call to requestUnbind." (NLS.java ~l.1364)
  - In AOSP the call goes `requestRebind` → `INotificationManager.requestBindListener` → `ManagedServices.setComponentState(component, user, true)` (NMS.java:5379-5392).
  - `setComponentState` returns early when the component is not in `mSnoozing`: `boolean previous = !mSnoozing.contains(userId, component); if (previous == enabled) return;` (ManagedServices.java:1157-1162).
  - A component lands in `mSnoozing` only after `requestUnbind`. So for a listener that the app never unbound itself, the call is a **no-op**. It does not reconnect a service that the OEM killed or that the system dropped.
- **Fix:**
  - Replace the mechanism with one that triggers a real rebind. Options:
    - (a) Toggle the listener component with `PackageManager.setComponentEnabledSetting(DISABLED)` then `(ENABLED)`, `DONT_KILL_APP`. ManagedServices rebinds on the package change. This is the widely used workaround and needs a device spike to confirm on API 24-36.
    - (b) Detect "access granted but not connected" with an in-process `connected` flag set in `onListenerConnected`/`onListenerDisconnected`. When the listener connects but later disconnects, call `requestUnbind()`, then `requestRebind()`.
  - Keep `requestRebind` only in `onListenerDisconnected`, its documented use.
  - Amend the Deferred row so it no longer claims that `requestRebind` "recovers most cases".
  - Add a memlog `(version)` entry with the AOSP evidence.

**H2. `Telephony.Sms.getDefaultSmsPackage()` returns null on API 30+ without a `<queries>` entry**

- **Location:** AD-9 → Listener → Filter. Also Structural Seed `android/app/src/notify/` (the manifest entry).
- **Claim:** the listener accepts a notification only when its package equals `Telephony.Sms.getDefaultSmsPackage()`.
- **Found:**
  - The AOSP javadoc (Telephony.java:366-384) says: "As of Android 11 apps will need specific permission to query other packages. To use this method an app must include in their AndroidManifest: `<queries><intent><action android:name="android.provider.Telephony.SMS_DELIVER"/></intent></queries>`". Without it the method returns null.
  - With targetSdk 36, every notification would then be rejected, and capture would fail silently on Android 11+ while access shows as granted.
  - The current main manifest only queries `PROCESS_TEXT` (`android/app/src/main/AndroidManifest.xml`).
- **Fix:**
  - Add to AD-9 Listener: "the `src/notify/` manifest declares `<queries>` for `android.provider.Telephony.SMS_DELIVER`, required for `getDefaultSmsPackage` on API 30+".
  - Add a Kotlin JVM or instrumented assertion, or an AD-10 CI manifest check, that the merged manifest of any notify-opted flavor contains it.
  - Decide the behaviour when the default package is null (no default SMS app, or a work profile): discard the notification and expose it in `status()`. Do not fall back to accepting every package.

**H3. The Google Play path in Deferred contradicts Play's SMS policy**

- **Location:** Deferred → "Google Play distribution (`play` flavor)" ("No SMS permission declaration is needed; Play's notification-access policy still applies.")
- **Claim:**
  - a Play flavor can reuse `src/notify/` with no SMS declaration;
  - a separate "notification-access policy" governs it.
- **Found:**
  - Play's "Permissions and APIs that Access Sensitive Information" policy (support.google.com/googleplay/android-developer/answer/16558241), section "SMS and Call Log Permissions", says: "You may not use alternative methods (including other permissions, APIs, or third-party sources)" to obtain data attributed to SMS permissions. Its Key Considerations add: "Don't attempt to derive this data using alternative methods."
  - Reading bank SMS bodies through a NotificationListenerService is such an alternative method.
  - No Play "notification-access policy" or declaration form for `BIND_NOTIFICATION_LISTENER_SERVICE` was found. The relevant rule is the SMS one.
  - The sanctioned route is the "SMS-based money management" **temporary exception** for `READ_SMS`/`RECEIVE_SMS` ("apps that track and manage budget"). It is subject to Play review and a Console declaration (answer/10208820).
- **Fix:**
  - Rewrite the row. A Play flavor most likely must **not** opt into `src/notify/`. Either ship paste-only, or apply for the SMS-based money management exception, which would need a separate READ_SMS source set that AD-9 currently forbids ("No flavor ever declares READ_SMS").
  - Keep AD-9's flavor isolation (it already allows a flavor without `src/notify/`).
  - Remove the "no SMS permission declaration is needed" sentence.
  - Mark it post-v1 and record it as a risk, not an additive step.

### Medium

**M1. Notification access is unavailable on low-RAM (Android Go) devices running Android 10 and below**

- **Location:** AD-9 Flavors / availability states (`unavailable | available | off`); Stack minSdk 24.
- **Found:** the NLS class javadoc says: "Notification listeners cannot get notification access or be bound by the system on low-RAM devices running Android Q (and below)." (NLS.java:103-104) minSdk 24 includes Android 7-10 Go devices, which are common in the India target market. On these devices the state stays `off` forever, "Turn on SMS capture" opens a Settings page that cannot grant access, and at API ≥ 33 the restricted-settings help would never show, so the user gets no explanation.
- **Fix:** extend `status()` with `lowRamUnsupported` (`ActivityManager.isLowRamDevice() && apiLevel <= 29`). Extend `classifySmsCapture` so that case maps to `unavailable` (paste only), with a localized reason.

**M2. Notification field fidelity is asserted, not verified**

- **Location:** AD-9 → Listener → Fields / Match; Deferred → RCS row.
- **Claim:** MessagingStyle `Person.name` is the bank sender header, so it loosely matches `senderKey`, and the message timestamp is "stable across re-posts".
- **Found:** this is not in any platform contract. Each SMS app chooses what it puts in `Person.name`: a saved contact name, a formatted or branded name, or the header with or without the `XY-` prefix and `-T` suffix. It also chooses each `Message` timestamp. There is no fixture or memlog entry showing captures from Google Messages, Samsung Messages or MIUI Messages. In 1:1 styles some apps leave `Person` null for incoming messages and put the name only in `conversationTitle`/`EXTRA_TITLE`, which the spine's fallback order does not cover. The RCS claim ("Google Messages posts notifications for them too") is also unsourced.
- **Fix:** add a spike story that dumps `extras` (redacted) from at least Google Messages and Samsung Messages for real bank SMS, and commit them as Kotlin JVM fixtures. Add a fallback: when `Message.person` is null, use `conversationTitle`, then `EXTRA_TITLE`. Note that a user-saved contact name for a bank header defeats matching, and that paste is the fallback.

**M3. Android 15 redaction description is slightly wrong**

- **Location:** Deferred → "Android 15+ sensitive-notification redaction".
- **Claim:** "a redacted one fails to parse and can be pasted".
- **Found:** `redactStatusBarNotification` (NMS.java:13214-13273) replaces MessagingStyle content with a single message whose `Person` name is `""` and whose timestamp is `System.currentTimeMillis()`. It sets `EXTRA_TITLE` to the SMS app label. `getActiveNotifications()` returns the redacted form too (NMS.java:5682). With an empty name the message never reaches parsing: it is discarded at Match, which is the desirable outcome. Redaction is also triggered by the Notification Assistant's `hasSensitiveContent`, not only by OTPs.
- **Fix:** reword it to "a redacted notification has an empty sender and is discarded at Match, so paste is the fallback". Record the source.

**M4. The `androidx.core` version is unpinned, and the latest requires compileSdk 37**

- **Location:** Stack → Kotlin row ("`androidx.core` for `NotificationCompat`").
- **Found:**
  - Google Maven's latest is `androidx.core:core 1.19.1`, whose `aar-metadata.properties` declares `minCompileSdk=37` and `minAndroidGradlePluginVersion=9.1.0`.
  - `core 1.18.0` declares `minCompileSdk=36`.
  - The app's `compileSdk = 36` (`android/app/build.gradle.kts:40`).
  - Adding `androidx.core:core-ktx` without a version pin, or bumping it to latest, fails the AAR metadata check.
- **Fix:** pin `androidx.core` (for example `1.18.0`) in the Stack table and declare it explicitly in the Gradle `dependencies {}` rather than relying on the transitive copy, or raise compileSdk to 37 deliberately. For F-Droid reproducibility, an explicit pin is better in any case.

**M5. The repository disagrees with the amended AD-9/AD-10**

- **Location:** AD-9 Flavors; AD-10 CI; AD-13 Jobs.
- **Found:**
  - `android/app/build.gradle.kts:13-15,56-57,100-102,149-151` still names `src/sms/`, `smsFlavors` and "opts into READ_SMS". AD-9 now says no flavor ever declares READ_SMS.
  - The new AD-10 check, which fails when a non-opted flavor declares a `BIND_NOTIFICATION_LISTENER_SERVICE` service, is not implemented.
  - `src/notify/` is staged only as an empty `.gitkeep` rename.
  - This is expected before Epic 3, but nothing in the spine or memlog records it as pending.
- **Fix:** record a memlog `(question)`/`(event)` naming the story that rewires `smsFlavors` → `notifyFlavors`, adds the listener-service check and keeps the SMS-permission ban unconditional for all flavors.

**M6. Memlog provenance for the amendment is missing**

- **Location:** `.memlog.md` (last entry 2026-10-16). Line 16 still says "will apply for READ_SMS permission", and lines 62/71/78-79 still describe READ_SMS availability states.
- **Found:** no `(version)` or `(decision)` entries back the 2026-10-21 NLS claims. The spine's `updated: 2026-10-21` has no audit trail.
- **Fix:** append entries for the NLS decision and the evidence in this review (H1, H2, H3, M1, M3, M4 sources), and mark the READ_SMS-era entries as superseded.

### Low

**L1. The developer-verification Deferred row overstates certainty**

- **Location:** Deferred → "Google developer verification".
- **Claim:** "Enforcement covers sideloaded and F-Droid installs and reaches India in 2027."
- **Found:**
  - The official page (developer.android.com/developer-verification) names only Brazil, Indonesia, Singapore and Thailand from 2026-09-30, "for users installing apps from participating stores", and says "expanded globally for all apps on certified Android devices in 2027". It gives no India-specific date.
  - XDA (2026-08-19) says the advanced flow (Developer options, a one-time 24-hour wait) lets users install unregistered apps from any source, F-Droid included.
- **Fix:** reword to "global rollout in 2027 (India not dated)". Note the advanced-flow fallback and the limited-distribution account (20 devices). Since F-Droid reproducible builds ship the developer-signed APK, registering the existing `applicationId` and key covers both channels.

**L2. Detecting "listener enabled" on API 24-26**

- **Location:** AD-9 Kotlin channel `status()` → `listenerEnabled`.
- **Found:** `NotificationManager.isNotificationListenerAccessGranted(ComponentName)` is API 27. minSdk is 24.
- **Fix:** specify `NotificationManagerCompat.getEnabledListenerPackages(context).contains(packageName)`, which works on all supported levels.

**L3. `openAccessSettings()` needs a resolve guard**

- **Location:** AD-9 Kotlin channel.
- **Found:** the Settings reference says of `ACTION_NOTIFICATION_LISTENER_SETTINGS`: "In some cases, a matching Activity may not exist, so ensure you safeguard against this". Some OEMs also lack the detail activity.
- **Fix:** try the detail intent (with `EXTRA_NOTIFICATION_LISTENER_COMPONENT_NAME`), then the list intent, then `openAppDetails()`, each guarded with `resolveActivity`/`ActivityNotFoundException`. "Channel failures return as errors" covers the crash, but not the fallback.

**L4. The restricted-settings hint can misfire**

- **Location:** AD-9 Flavors ("when API ≥ 33 and `notificationAccessAsked` is true while the state is still `off`").
- **Found:** a Play-installed or session-installed user who simply declined also sees the "Allow restricted settings" steps. On Android 13 the App-info menu item appears only after the system blocked a grant attempt.
- **Fix:** acceptable as a heuristic. Word the UI copy as "If Android said this setting is restricted…" so it is not wrong for users who declined.

**L5. Stack table gaps and drift**

- `phosphoricons_flutter ^1.1.1` is a direct dependency (`pubspec.yaml:24`) but is not in the Stack.
- `build_runner` is locked at 2.16.2, while pub.dev latest is 2.17.1 (2026-10-14), still inside `^2.16.1`.
- The Kotlin row says "as bundled by the template". The actual toolchain is Kotlin Gradle plugin 2.4.0, AGP 9.1.0 and Gradle 9.3.1 (`android/settings.gradle.kts:22-23`, `gradle-wrapper.properties`), with `android.builtInKotlin=false`.
- **Fix:** add `phosphoricons_flutter`. Record the concrete Kotlin, AGP and Gradle versions, since AD-13 reproducibility depends on them.

## Counts

- Critical: 0
- High: 3
- Medium: 6
- Low: 5

## Sources

- AOSP `NotificationListenerService.java` (main): https://android.googlesource.com/platform/frameworks/base/+/refs/heads/main/core/java/android/service/notification/NotificationListenerService.java
- AOSP `NotificationManagerService.java` (main): https://android.googlesource.com/platform/frameworks/base/+/refs/heads/main/services/core/java/com/android/server/notification/NotificationManagerService.java
- AOSP `ManagedServices.java` (main): https://android.googlesource.com/platform/frameworks/base/+/refs/heads/main/services/core/java/com/android/server/notification/ManagedServices.java
- AOSP `Telephony.java` (main): https://android.googlesource.com/platform/frameworks/base/+/refs/heads/main/core/java/android/provider/Telephony.java
- Settings reference: https://developer.android.com/reference/android/provider/Settings
- Android 15 behaviour changes: https://developer.android.com/about/versions/15/behavior-changes-all
- Play sensitive permissions policy: https://support.google.com/googleplay/android-developer/answer/16558241
- Play SMS/Call Log exceptions: https://support.google.com/googleplay/android-developer/answer/10208820
- Developer verification: https://developer.android.com/developer-verification and https://developer.android.com/blog/posts/android-developer-verification-rolling-out-to-all-developers-on-play-console-and-android-developer-console
- XDA advanced flow (2026-08-19): https://www.xda-developers.com/googles-controversial-advanced-flow-sideloading-rolling-out-ahead-of-stricter-developer-verification/
- F-Droid client restricted-settings issue: https://gitlab.com/fdroid/fdroidclient/-/issues/2680
- Google Maven androidx.core metadata: https://dl.google.com/android/maven2/androidx/core/core/maven-metadata.xml
- pub.dev package API (`https://pub.dev/api/packages/<name>`), queried 2026-10-21
