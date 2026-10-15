# Reality-check review: versions and claims in the spec-reconcile update (2026-10-15)

Reviewer brief: check whether each newly committed decision was confirmed on the web, in the existing project, or in the current starter, rather than asserted from training data. Focus: AD-9 (TRAI DLT headers, SMS inbox reading), AD-12/AD-13 (F-Droid reproducible builds with flavors and committed generated code), and uuid/crypto versions.

**Verdict:** mostly sound. The TRAI suffix scheme is confirmed, and so is F-Droid's support for flavored Flutter builds. Three gaps need a line each in the spine: (1) READ_SMS is a "restricted setting" for APKs sideloaded from GitHub Releases on Android 13+/15+; (2) the header rules are slightly over-specified on header shape and under-specified on non-DLT senders; (3) Android 17's OTP hold and the incremental scan window. uuid and crypto are behind the latest releases. The caret ranges still resolve to the current versions, so no build breaks.

---

## 1. TRAI DLT header format (AD-9 normalisation)

### Confirmed
- **Suffixes.** The category suffixes `-P` (promotional), `-S` (service), `-T` (transactional) and `-G` (government) are mandatory from 2025-05-06 under the TCCCPR 2025 amendment. The operator appends them during DLT scrubbing, based on the registered template.
  - Sources: https://www.storyboard18.com/how-it-works/why-your-sms-now-looks-like-a-code-trais-new-message-format-explained-70270.htm, https://www.tanla.com/udayreddy/trai-mandates-new-message-suffixes-heres-what-you-need-to-know, https://www.telerivet.com/blog/india-sms-compliance-trai-dlt-registration-and-tcccpr-guide, https://help.zoho.com/portal/en/kb/campaigns/faqs/sms-campaigns/dlt-registration
- **Prefix.** The two-letter operator/circle prefix followed by `-` is confirmed: "the sender ID will be prefixed with 2 letters depending on which carrier was used" (https://www.plivo.com/docs/sms/concepts/dlt-registration-process).
- **Category retirement.** The "Service Explicit" category was retired, and those messages now default to `-P` (storyboard18).
- **Example.** `VM-HDFCBK-T` fits the published pattern (storyboard18 gives `VM-BANK-T`).

### Findings
- **F1 (Medium): bank alerts can carry `-S` as well as `-T`.** Sources describe `-T` as "bank OTPs and alerts", but `-S` covers service messages. Banks register many alert templates as service-implicit, so `-S` is common for debit/credit alerts. The spine handles this correctly: it strips any `[PSTG]` and drops only `-P`. The risk sits elsewhere. "Service Explicit is now `-P`" means some bank *service* messages a user might want, such as EMI or card reminders, now arrive as `-P` and are silently dropped. Transaction alerts should never be `-P`, so the risk is low.
  - **Fix:** keep the rule. Add one bank fixture per suffix variant (`-T` and `-S`) to the registry test, so the strip is pinned by data and not only by the regex.
- **F2 (Medium): header length and shape are not guaranteed to be 6 characters.**
  - Most vendor docs say alphanumeric headers are exactly 6 characters and promotional numeric headers are 6 digits, with an industry-code first digit where banking is `1` (https://help.zoho.com/portal/en/kb/campaigns/user-guide/sms-campaigns/articles/sending-bulk-sms-to-indian-contacts, https://developer.exotel.com/docs/sms-support/sender-id).
  - Other sources contradict this. Storyboard18 shows `TN-SBI-T` (3 characters) and says brands keep names like `ICICIBANK` (9). EnableX claims numeric headers are 10 digits (https://www.enablex.io/insights/a-step-by-step-guide-to-dlt-registration/).
  - The spine's `^[A-Z0-9-]{3,25}$` is permissive enough and makes no 6-character assumption, which is good. But nothing in the sources confirms the 25 upper bound. It is a sanity cap, not a TRAI rule.
  - **Fix:** add a comment in `sender.dart` saying `{3,25}` is a defensive cap, not a DLT rule. Make sure `banks.dart` allows **multiple headers per bank**. Real banks use several, for example SBI with `SBIINB`/`SBIUPI`/`CBSSBI`/`ATMSBI` and ICICI with `ICICIB`/`ICICIT`. The plural "headers" in AD-9 suggests this, so state it explicitly.
- **F3 (Medium): non-DLT senders are not defined.** The spine does not say what `normalizeSender` returns for these cases:
  - **Long codes** like `+9198xxxxxxxx` or `98xxxxxxxx`, which some co-operative or small banks and some international/roaming paths use. `+` fails the validity regex.
  - **Prefix-less headers**, such as an OEM or dual-SIM display that drops the `XX-`.
  - **RCS business messages.** These are stored by Google Messages, not in `content://sms`, so `READ_SMS` will never see them.

  None of these can be confirmed as common from the sources found. They are unverified risks, not refuted claims.
  - **Fix:** state in AD-9 that "an invalid normalised sender is ignored by the scan, and paste is the fallback". Add one shared test vector each for `HDFCBK` (no prefix → `HDFCBK`), `+919876543210` (→ invalid) and `VM-123456-P` (dropped). Note RCS-only bank alerts as a known gap in Deferred.

## 2. F-Droid reproducible builds with flavors and committed generated code (AD-12, AD-13)

### Confirmed
- **Flavored Flutter builds.** F-Droid builds flavored Flutter apps. For example, Aves `deckers.thibault.aves.libre` builds with `./flutterw build apk -t lib/main_libre.dart --flavor libre --split-per-abi` and outputs `build/app/outputs/flutter-apk/app-*-libre-release.apk` (https://gitlab.com/fdroid/fdroiddata/-/raw/master/metadata/deckers.thibault.aves.libre.yml). F-Droid's reproducible-builds doc mentions flavors only when locating output APKs (https://f-droid.org/docs/Reproducible_Builds/).
- **GymMane's recipe.** GymMane's existing F-Droid recipe is the model AD-13 cites (https://gitlab.com/fdroid/fdroiddata/-/raw/master/metadata/com.gymmane.app.yml). It is reproducible, with `Binaries` from GitHub `v%v` and `AllowedAPKSigningKeys`. It uses the `flutter@stable` srclib with the version read from `.github/workflows/build-apk.yml`, `pub get --enforce-lockfile`, a `jni` `--build-id=none` patch, and per-ABI versionCodes (61/62/63 for 1.5.0). This matches `versionCode × 10 + abi`.
- **Committed generated code.** I found no F-Droid policy against committed generated Dart. Its inclusion rules target prebuilt binaries, and `*.g.dart` is source. GymMane already commits generated `lib/l10n/app_localizations.dart`.

### Findings
- **F4 (Low-Medium): the flavor changes the recipe and the artifact names, and AD-13 does not say so.**
  - The `jni` build-id patch is GymMane-specific. It is only needed if a dependency pulls in `jni`. BudgetMane's stack, with drift_flutter, file_picker and share_plus, may or may not pull it in, so check `pubspec.lock`.
  - **Fix:** in AD-13, state these rules:
    - The CI and F-Droid build commands are `flutter build apk --release --flavor fdroid --split-per-abi --split-debug-info=build/symbols`.
    - Release asset names must match F-Droid `Binaries` (`app-<abi>-fdroid-release.apk` → renamed per GymMane convention).
    - Add `flutter: default-flavor: fdroid` to `pubspec.yaml`, so plain `flutter run` works once `productFlavors` exist.
    - Apply the `--build-id=none` patch to any native-code plugin that ends up in the lockfile, and confirm against diffoscope before the first F-Droid submission.
- **F5 (Low): committed `*.g.dart` can drift from `drift_dev`.** The F-Droid build does not rerun build_runner. A stale committed file builds fine but silently diverges from the table definitions.
  - **Fix:** add a CI job that runs `dart run build_runner build --delete-conflicting-outputs` then `git diff --exit-code`.

## 3. READ_SMS on targetSdk 36 for a non-Play app (AD-9 flavors, distribution)

### Confirmed
- **READ_SMS still works.** It is a normal runtime (dangerous) permission at API 36. No Android 16 change removes it for non-Play apps. Play's SMS/Call Log policy does not apply to F-Droid.
- **targetSdk 36** is the current Play minimum for new apps and updates from 2026-08-31, per a secondary source (https://www.appsonair.com/blogs/android-16-api-level-36-target-sdk-requirement-what-you-need-to-do-before-august-31). It was already verified in the memlog.

### Findings
- **F6 (High): GitHub Releases APKs hit "restricted settings" for SMS.**
  - Android 13 introduced restricted settings, and Android 15's CDD lists the **SMS runtime permission** as restricted for apps installed by a non-session installer. That covers an APK opened from a browser or file manager, which is exactly the GitHub Releases path. The grant is blocked until the user opens App info → ⋮ → "Allow restricted settings".
    - Sources: https://9to5google.com/2024/09/12/android-15-sideloaded-apps-restrictions/, https://androidauthority.com/android-15-restricted-settings-sideloading-3481098, https://www.kaspersky.com/blog/android-restricted-settings/49991
  - The F-Droid client installs through `PackageInstaller` sessions and is normally exempt. A GrapheneOS thread reports exceptions for older clients (https://discuss.grapheneos.org/d/847/2).
  - The spine assumes a plain runtime-permission request works on every v1 channel. On a GitHub-sideloaded install, the system dialog may never show, or the toggle may be greyed out.
  - **Fix:** in AD-9, `smsInboxAvailableProvider` (or the onboarding flow) must handle the permission state "denied and cannot ask". It should show localized instructions for "Allow restricted settings" and fall back to paste. In AD-11 step 5, reconciliation already re-reads the real permission, which is good. Add an onboarding test for the restricted path.
- **F7 (Medium): Google developer verification.**
  - Enforcement began on 2026-09-30 in Brazil, Indonesia, Singapore and Thailand. A global rollout, which would include India, the primary market, is planned for 2027. It blocks installs from unregistered developers on certified devices, sideloads and F-Droid included.
    - Sources: https://thehackernews.com/2026/06/google-sets-sept-30-deadline-for.html, https://pinggy.io/blog/f_droid_2_0_android_developer_verification/
  - v1 distribution is F-Droid + GitHub only, so this is a distribution risk the spine doesn't mention.
  - **Fix:** add a Deferred/risk row. Before the 2027 rollout reaches India, decide whether to register the `applicationId` and signing key with Google's developer verification. One `applicationId` and one key (AD-13) make registration simple.
- **F8 (Low): Android 17 OTP hold.** On Android 17, for all apps regardless of target, SMS Retriever and WebOTP-format OTP messages are hidden from SMS-provider queries for 3 hours for non-recipient apps (https://developer.android.com/about/versions/17/behavior-changes-all). Bank transaction alerts are not usually in these formats, so the impact is low. An OTP+debit hybrid message would be missed by the incremental window (`lastScanAt − 120 s`), though a 90-day full scan would still catch it.
  - **Fix:** a note in AD-9 that the incremental window can miss provider-filtered messages, and that the manual full scan recovers them. No design change.

## 4. uuid and crypto versions (Stack)

| Package | Spine | Latest on pub.dev (2026-10-15) | Status |
| --- | --- | --- | --- |
| uuid | ^4.5.1 | 4.6.0 (published ~3 months ago) | Caret resolves to 4.6.0; floor is stale |
| crypto | ^3.0.6 | 3.0.7 (published ~11 months ago) | Caret resolves to 3.0.7; floor is stale |

Sources: https://pub.dev/packages/uuid, https://pub.dev/packages/crypto

- **F9 (Low):** bump to `uuid ^4.6.0` and `crypto ^3.0.7`, and replace the memlog's "from training data — verify at bootstrap" note with this check.

## Summary of severities

| ID | Severity | Area | Fix in one line |
| --- | --- | --- | --- |
| F6 | High | SMS permission, GitHub APK channel | Handle "restricted settings" denial in onboarding and `smsInboxAvailableProvider`; fall back to paste |
| F3 | Medium | AD-9 normalisation | Define the outcome for long-code, prefix-less and invalid senders; add shared test vectors; note RCS gap |
| F2 | Medium | AD-9 header shape | Mark `{3,25}` as a defensive cap; registry supports many headers per bank |
| F1 | Medium | AD-9 suffix | Fixtures cover both `-T` and `-S` bank alerts |
| F7 | Medium | Distribution | Add developer-verification risk row (India 2027) |
| F4 | Low-Medium | AD-13 | Spell out the `--flavor fdroid` command, artifact names, `default-flavor`, build-id patch audit |
| F5 | Low | AD-12 | CI regenerate-and-diff gate for committed `*.g.dart` |
| F8 | Low | AD-9 scan | Note the Android 17 OTP hold vs. incremental window |
| F9 | Low | Stack | uuid ^4.6.0, crypto ^3.0.7 |

Unverified (no authoritative source found): TRAI's own text for the header length bound; whether any Indian bank still delivers alerts from long codes; the F-Droid client's session-installer status on every Android version.
