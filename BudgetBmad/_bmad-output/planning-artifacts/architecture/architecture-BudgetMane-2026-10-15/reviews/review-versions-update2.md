# Fact-check review: AD-9 (flavors and availability states, Kotlin channel) and AD-11 (export and validation)

- **Date:** 2026-10-16
- **Spine:** `ARCHITECTURE-SPINE.md`, AD-9 lines 142, 149 and 167-174; AD-11 lines 190-191
- **Method:** web search, primary docs (developer.android.com, source.android.com CDD, sqlite.org), AOSP source read directly (PermissionController and the ECM service, `main` branch), and a local SQLite 3.50.4 run for the VACUUM INTO and read-only checks.

## Verdict

**Pass with required changes.** The AD-11 claims hold. The AD-9 paging design holds. The AD-9 `restricted` inference has to change:

- The API floor is wrong. SMS became a restricted setting in Android 15 (API 35), not Android 13.
- The "denied without showing a dialog" signal is wrong on the first request. Android 15+ shows its own Restricted-setting dialog the first time.
- "Installer isn't a store" doesn't match what the platform actually checks.

One advisory, the Android 17 OTP filter, matters as soon as targetSdk moves to 37.

---

## 1. Inferring the `restricted` state (AD-9, line 172)

### 1a. No public API reports it. CONFIRMED

The real check is `EnhancedConfirmationManager.isRestricted()`. It is `@SystemApi` and needs `MANAGE_ENHANCED_CONFIRMATION_STATES`, so a third-party app can't call it. Inferring the state is the only option.

- https://android.googlesource.com/platform/prebuilts/fullsdk/sources/+/refs/heads/androidx-xr-arcore-release/android-35/android/app/ecm/EnhancedConfirmationManager.java

### 1b. API floor: SMS is restricted from Android 15 (API 35), not 13. INCORRECT (spine change)

- Android 13's restricted settings covered only accessibility and notification-listener services.
- The Android 15 CDD (section 2.2.5, requirements 9.8/H-0-1 to H-0-4, marked "added in Android 15") first requires restricting the SMS runtime permission group and the SMS role for "Covered Applications".
- In AOSP, the ECM blocking path in `GrantPermissionsActivity.blockRestrictedPermissions()` is gated on `SdkLevel.isAtLeastV()`, which is API 35. On API 33-34, READ_SMS for a sideloaded app is an ordinary runtime permission.

**Consequence:** with `API ≥ 33`, an API 33-34 user who has permanently denied SMS matches the inferred signature. That user would be sent "Allow restricted settings" steps for a menu that doesn't gate SMS on their OS.

Sources:
- https://source.android.com/docs/compatibility/15/android-15-cdd (2.2.5 Restricted Settings, 9.8/H-0-1..4)
- https://9to5google.com/2024/09/12/android-15-sideloaded-apps-restrictions/
- https://android.googlesource.com/platform/packages/modules/Permission/+/refs/heads/main/PermissionController/src/com/android/permissioncontroller/permission/ui/GrantPermissionsActivity.java

### 1c. "Denied without showing a dialog" is wrong on the first request. INCORRECT (spine change)

AOSP `GrantPermissionsActivity.blockRestrictedPermissions()` works like this for an ECM-restricted permission group:

- **First request:** the system strips SMS from the request and launches the ECM "Restricted setting" dialog (`ecm.createRestrictedSettingDialogIntent(...)`, `startActivityForResult(..., ECM_REQUEST_CODE)`). So a dialog **is** shown, and the app's activity pauses.
- **Later requests:** once the dialog has been shown (`wasEcmDialogAlreadyShown` → `isClearRestrictionAllowed`), the restricted groups are dropped silently and logged as `Suppressed`. No dialog appears.

In both cases the app gets `denied`. `shouldShowRequestPermissionRationale` stays `false`, because the normal permission prompt never ran.

The signal that actually tells `restricted` apart from `permanentlyDenied` is this:

- **`permanentlyDenied`:** rationale went `false` → `true` (after the first real denial) → `false` (after the second).
- **`restricted`:** rationale is **never** `true` across a denial.

Detecting "no dialog shown" through timing or lifecycle is unreliable, and it is wrong on the first attempt.

Source: https://android.googlesource.com/platform/packages/modules/Permission/+/refs/heads/main/PermissionController/src/com/android/permissioncontroller/permission/ui/GrantPermissionsActivity.java (lines ~472-585)

### 1d. "The installer isn't a store" doesn't match the platform rule. PARTIALLY INCORRECT (spine change)

AOSP `EnhancedConfirmationService.isPackageEcmGuarded()` decides "guarded" in this order:

1. Allow-listed or preinstalled packages and installers are never guarded.
2. An explicitly stored ECM state wins.
3. **`InstallSourceInfo.getPackageSource()` == `PACKAGE_SOURCE_LOCAL_FILE` or `PACKAGE_SOURCE_DOWNLOADED_FILE` → always guarded.** This is the GitHub-APK case, installed through the system package installer from a browser or file manager.
4. Otherwise the app is guarded **only if the device image defines a trusted-installer allowlist** (`<enhanced-confirmation-trusted-installer>` in `enhanced-confirmation.xml`) and the installing package is neither on it nor preinstalled. Pure AOSP ships an empty allowlist, so every session installer is trusted. An OEM or GMS image may ship a non-empty one.

What this means for BudgetMane:

- `getPackageSource()` (API 33+) is readable for the app's own package without `INSTALL_PACKAGES`; that restriction applies only to `getOriginatingPackageName()`. It's a much better signal than comparing the installer name to a list of stores. `LOCAL_FILE` or `DOWNLOADED_FILE` on API 35+ means restricted is very likely.
- **F-Droid client installs:** F-Droid uses a session installer, so it doesn't report `LOCAL_FILE`. On AOSP-style images (empty allowlist) its installs are **not** guarded. On images whose allowlist doesn't include F-Droid, they **are** guarded. An F-Droid forum report of an F-Droid-installed app hitting restricted settings on Android 15 matches this. The spine must not treat "installed by F-Droid" as exempt.
- So `getPackageSource()` can confirm `restricted`, but it can't rule it out. The behavioural signal from 1c has to stay the deciding test.

Sources:
- https://android.googlesource.com/platform/packages/modules/Permission/+/refs/heads/main/service/java/com/android/ecm/EnhancedConfirmationService.java (`isPackageEcmGuarded`, `PROTECTED_SETTINGS` lists READ_SMS, RECEIVE_SMS, SEND_SMS and permission_group.SMS)
- https://developer.android.com/reference/android/content/pm/InstallSourceInfo (`getPackageSource`, added in API 33; the INSTALL_PACKAGES note is on `getOriginatingPackageName` only)
- https://forum.f-droid.org/t/sideloading-restrictions-or-removal-in-future-how-it-effects-f-droid/21089

### 1e. Android 16 and 17

- I found no primary-source change to restricted settings or ECM for SMS in Android 16 or 17. The `PROTECTED_SETTINGS` set and the guarded logic above are from AOSP `main` as of today.
- Android 17 (API 37) adds **SMS OTP protection**, covered as an advisory in section 4.
- Google developer verification (enforced from 2026-09-30 in BR, ID, SG and TH; global in 2027) is already in the spine's Deferred table (line 323). No change is needed.
- Community claims that Android 16 "hard-restricts" SMS for sideloaded apps (an MIT App Inventor forum post, which itself quotes AI output) are unverified. They agree with the Android 15 behaviour anyway.

### Suggested replacement text for line 172

> `restricted`: on Android 15+ (API ≥ 35), SMS is an Enhanced Confirmation Mode restricted setting for apps installed from a local or downloaded file, and, on images with a trusted-installer allowlist, for apps from installers not on it (F-Droid included). Android doesn't report it, so it is inferred: API ≥ 35, the request returned denied, and `shouldShowRequestPermissionRationale` has **never** been true for SMS (a persisted flag). `InstallSourceInfo.getPackageSource()` ∈ {LOCAL_FILE, DOWNLOADED_FILE} strengthens the inference but is not required. The first request may show the system "Restricted setting" dialog; later ones are silent. Onboarding shows localized "Allow restricted settings" steps (App info → ⋮ → Allow restricted settings, then grant SMS) and falls back to paste. After the user allows restricted settings, a re-request shows the normal prompt, so `restricted` must be re-evaluated on resume and never cached permanently.

The line-174 rule that `requestSmsPermission()` does nothing when the state is `restricted` then needs a small change. On resume, recheck (`checkSelfPermission`, then re-request once) so a user who completed the steps can leave the `restricted` state.

## 2. Detecting `permanentlyDenied` with `shouldShowRequestPermissionRationale`. CONFIRMED, with a caveat

- The Android docs (Request runtime permissions → Handle permission denial) still say that if the user taps Deny more than once, the system stops showing the dialog and treats it as a permanent denial. There is still no direct API for this; the docs point only to `adb shell dumpsys package` for debugging.
- The standard pattern is still valid: rationale `true` after the first denial, then `false` after a later denial with no prompt shown.
- **Caveats:**
  - Rationale is also `false` before the first request, and when the user dismisses the dialog without choosing (back or tap outside), which doesn't count as a denial. The state must be derived from the before-and-after transition, not from a single read.
  - Section 1c shows that the "rationale never true" path belongs to `restricted` on API 35+. Without that distinction the two states collide, and this is the spine change already listed in section 1.
- The docs also say "a permission might be denied automatically" (policy, admin, ECM). That supports re-checking on every scan, which AD-9 already does.

Source: https://developer.android.com/training/permissions/requesting

## 3. SQLite `VACUUM INTO`, read-only `PRAGMA integrity_check`, drift and sqlite3. CONFIRMED

- **`VACUUM INTO` fails on an existing file.** Confirmed. sqlite.org says the INTO file "must not previously exist, or else it must be an empty file, or the VACUUM INTO command will fail with an error". A local run (SQLite 3.50.4) returned `output file already exists` on the second run. An existing **empty** file is accepted, so deleting leftovers first is correct and the simplest rule.
- **Interrupted output may be corrupt.** sqlite.org warns that an interrupted VACUUM INTO "might be incomplete and corrupt". The delete-leftovers rule and the delete-on-failure rule in AD-11 cover this.
- **Journal mode of the output.** In the local run, the output of a WAL-mode source opened as `journal_mode=delete`, with header bytes 18-19 = 1. A read-only open of the copy therefore needs no `-wal` or `-shm` files. Good for the validation step.
- **`PRAGMA integrity_check` on a read-only connection.** Confirmed. It is a read-only check. Locally, `file:b.db?mode=ro` → `integrity_check` returned `ok`. It doesn't detect foreign-key violations; `PRAGMA foreign_key_check` does. That's optional hardening, not needed for the spine.
- **ROWIDs.** sqlite.org notes VACUUM may change ROWIDs of tables **without** an explicit `INTEGER PRIMARY KEY`. Drift's `integer().autoIncrement()` ids are INTEGER PRIMARY KEY, so they're unaffected. Any table that keys on implicit rowid must not rely on it surviving export.
- **drift and sqlite3 on Android.** `drift_flutter` 0.3.1 (latest) depends on `sqlite3: ^3.0.0`; the latest is 3.7.1. `sqlite3_flutter_libs` and `sqlcipher_flutter_libs` are now `+eol` stubs, because sqlite3 3.x bundles SQLite through build hooks. A recent bundled SQLite is well past 3.27.0, the version that introduced VACUUM INTO. The Android system SQLite is never used, and that matters because minSdk 24's system SQLite (3.9) has no VACUUM INTO. A read-only open is available with `sqlite3.open(path, mode: OpenMode.readOnly)`, or a `NativeDatabase` on a read-only-opened handle. No spine change.

Sources:
- https://www.sqlite.org/lang_vacuum.html
- https://www.sqlite.org/src/info/92f70e0fa3c9de7f
- https://www.sqlite.org/pragma.html#pragma_integrity_check
- https://pub.dev/packages/drift_flutter

## 4. Paging the SMS content provider by `(date, _id)` with a `since`/`afterId` cursor. CONFIRMED (feasible)

- `Telephony.Sms` exposes `date` (received time, epoch ms) and `_id` (BaseColumns, unique). The pair gives a total order, so keyset paging is sound even when `date` isn't monotonic in `_id` (backup-restored messages, clock changes).
- The query is `selection = "date > ? OR (date = ? AND _id > ?)"`, args `[sinceMs, sinceMs, afterId]`, and `sortOrder = "date ASC, _id ASC"`. The first page, with no `afterId`, uses `date >= ?`. That matches AD-9's "at exactly `sinceMs` with id ≤ `afterId` skipped" rule.
- **Implementation note (not a spine change):** apply the 1500 cap by stopping cursor iteration, not with `LIMIT` in `sortOrder` or `QUERY_ARG_LIMIT`. The SMS provider's support for either isn't documented, and it varies by OEM; `QUERY_ARG_LIMIT` has been reported as rejected by some providers. The loose address filter runs in Kotlin, so the cap and the returned cursor must both refer to the last **returned** (matched) message. The current spine wording already implies this.

Sources:
- https://developer.android.com/reference/android/provider/Telephony.TextBasedSmsColumns
- https://www.b4x.com/android/forum/threads/contentresolver-error-invalid-token-limit.135513/

## Advisory: Android 17 SMS OTP filtering affects the scan window (targetSdk-gated)

Android 17's behaviour changes say that apps targeting API 37+ have standard SMS messages that contain an OTP withheld for three hours. During that time, "SMS provider database queries are filtered". WebOTP and SMS Retriever-format messages are filtered for **all** apps, whatever their targetSdk.

Indian bank alerts sometimes include OTP-like codes, and the platform's classifier isn't documented. A withheld message reappears about 3 h later with its **original** `date`. An incremental scan (`lastScanAt − 120 s`) that ran in between would already have moved past it.

The spine pins targetSdk 36 (line 255), so this is latent today. It will start to apply when targetSdk moves to 37, which Play will require around Aug 2027 for any future `play` flavor.

**Suggested spine change:** add a note to the targetSdk row or the Deferred table: "Bumping targetSdk to 37 requires the incremental scan window to overlap ≥ 3 h (SMS OTP filter)". Alternatively, widen the overlap now; the cost is negligible because imports are idempotent on `sourceHash`.

Sources:
- https://developer.android.com/about/versions/17/behavior-changes-17 (OTP protection for standard SMS messages)
- https://developer.android.com/about/versions/17/behavior-changes-all (SMS OTP protection)

## Findings requiring a spine change

| ID | Severity | Section | Change |
|---|---|---|---|
| R2-1 | High | AD-9 line 172 | Change the floor from API ≥ 33 to API ≥ 35. On 33-34, SMS isn't a restricted setting, and the current rule misclassifies `permanentlyDenied` as `restricted`. |
| R2-2 | High | AD-9 line 172 | Replace "denied without showing a dialog" with "denied and the rationale has never been true (persisted)". On Android 15+, the first request shows the system ECM dialog. |
| R2-3 | Medium | AD-9 line 172 | Replace "installer isn't a store" with `InstallSourceInfo.getPackageSource()` ∈ {LOCAL_FILE, DOWNLOADED_FILE} as a supporting signal. State that F-Droid-client installs may also be restricted on images with a trusted-installer allowlist. |
| R2-4 | Medium | AD-9 line 174 | `restricted` must be re-evaluated on resume and re-requested once, so a user who allowed restricted settings can leave that state. Today `requestSmsPermission()` "does nothing" when the state is restricted. |
| R2-5 | Low (latent) | Version table line 255 / Deferred | Note that targetSdk 37 brings the 3 h SMS OTP query filter, and that the scan overlap must be ≥ 3 h before that bump. |

No changes needed: item 2 (rationale-based permanent-denial detection), item 3 (VACUUM INTO, read-only integrity_check, drift_flutter 0.3.1 / sqlite3 3.x) and item 4 (`(date, _id)` keyset paging).
