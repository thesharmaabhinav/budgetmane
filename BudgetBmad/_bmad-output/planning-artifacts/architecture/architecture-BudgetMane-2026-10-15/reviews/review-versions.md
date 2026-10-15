# Review — Versions & Reality Check (ARCHITECTURE-SPINE.md)

- **Reviewed:** 2026-10-15
- **Lens:** For each committed decision, was it checked against the web, the existing project, or the current starter, or was it asserted from training data?
- **Verdict:** Mostly sound, with changes needed. One stack entry is wrong: `sqlite3_flutter_libs` is EOL and must be dropped. Two version pins are a major version behind (`file_picker`, `share_plus`). The migration command needs updating. One upcoming SDK change is not covered: Material moves out of the SDK.

## Findings

### F1 — `sqlite3_flutter_libs` is obsolete (HIGH, must change)

- **Spine says:** `drift / drift_dev / sqlite3_flutter_libs` at `^2.34.3 / matching / current`.
- **Verified:**
  - drift 2.32.0 moved to `package:sqlite3` 3.x.
  - sqlite3 3.x bundles SQLite through Dart **build hooks** and needs no extra dependency or build configuration. Its changelog says to "drop your dependencies on `sqlite3_flutter_libs`".
  - `sqlite3_flutter_libs` is now `0.6.0+eol`, and pub.dev marks it "Not used anymore". Since 0.6.0 it does nothing.
  - drift's current Flutter setup page lists `drift ^2.35.0`, `drift_flutter ^0.3.1`, `path_provider ^2.1.6`, `drift_dev ^2.35.0` and `build_runner ^2.16.1`. It does not mention `sqlite3_flutter_libs`.
- **Change:**
  - Replace the companion with `drift_flutter: ^0.3.1`. This also opens the DB in the app documents directory.
  - Bump to `drift: ^2.35.2` and `drift_dev: ^2.35.1`, and add `build_runner: ^2.16.1`.
  - Note that native SQLite now comes from the sqlite3 build hook, which bundles SQLite 3.54.0 as of sqlite3 3.7.1.
  - Reproducible-build impact: the hook compiles or downloads SQLite at build time. Check that it works in the F-Droid build environment, where builds are offline and from source, and pin the hook's source mode if needed.
- **Sources:**
  - https://pub.dev/packages/sqlite3_flutter_libs
  - https://pub.dev/packages/sqlite3/changelog
  - https://pub.dev/packages/drift/changelog
  - https://drift.simonbinder.eu/setup/

### F2 — `VACUUM INTO` support (OK)

- **Status:** Added in SQLite 3.27.0 (2019-02-07). The bundled SQLite is 3.53–3.54, so this is fine.
- **Caveat for AD-11:** the target file must not exist, or must be empty. Delete any stale temp file before export.
- **Sources:**
  - https://sqlite.org/releaselog/3_27_0.html
  - https://sqlite.org/lang_vacuum.html

### F3 — `file_picker` ^8.1.7 is 5 majors behind (MEDIUM, should change)

- **Verified:** latest is 13.1.0.
  - 11.0 moved to static `FilePicker.*` methods.
  - 12.0 federated Android into `android_file_picker`, made `saveFile` require `fileName` and `bytes`, and removed `FilePickerResult`. It also requires Flutter 3.38 / Dart 3.10.
  - 13.0 removed the deprecated params.
- **Impact:** GymMane's `backup_zip.dart` code written against 8.x will not port as-is. Pin `^13.1.0` and adapt the code rather than inheriting GymMane's pin.
- **Source:** https://pub.dev/packages/file_picker/changelog

### F4 — `share_plus` ^12.0.2 is 1 major behind (LOW-MEDIUM)

- **Verified:** latest is 13.3.1. Version 13.0 requires Flutter 3.41.6 and Dart 3.11. Version 12 requires AGP ≥ 8.12.1 and Kotlin 2.2.0, which the Flutter 3.47 template (AGP 9.1.0, KGP 2.4.0) satisfies.
- **Change:** pin `^13.3.1`.
- **Source:** https://pub.dev/packages/share_plus/changelog

### F5 — `archive` ^4.0.9 (LOW)

- **Verified:** latest is 4.5.2, which is the same major. The caret resolves upward. Pin `^4.5.2` to record the reality-checked floor.
- **Source:** https://pub.dev/packages/archive

### F6 — `intl` ^0.20.2 (LOW)

- **Verified:** Flutter stable's `flutter_localizations` requires `intl: ^0.20.3`, and 0.20.3 is the latest. `^0.20.2` resolves, but it states a floor the SDK does not allow. Write `^0.20.3`, or `any` so the SDK pin governs.
- **Sources:**
  - https://raw.githubusercontent.com/flutter/flutter/stable/packages/flutter_localizations/pubspec.yaml
  - https://pub.dev/packages/intl

### F7 — `drift_dev schema dump` (LOW, should change)

- **Verified:** `dart run drift_dev schema dump <db.dart> drift_schemas/` is still valid. However, drift now recommends `dart run drift_dev make-migrations`, which dumps schemas and generates step-by-step migrations and tests together. AD-12 already asks for "step migration + snapshot + generated migration test", which is what `make-migrations` does.
- **Change:** name `make-migrations` in AD-12 and configure `schema_dir` in `build.yaml`.
- **Sources:**
  - https://drift.simonbinder.eu/migrations/
  - https://drift.simonbinder.eu/migrations/exports/

### F8 — Flutter 3.47.x / Dart ^3.13.4 (OK, with caveats)

- **Flutter:** 3.47 has been stable since 2026-08-12. The stable CHANGELOG's latest hotfix is 3.47.7. It ships Dart 3.13.x, and Dart stable is now at 3.13.5 (2026-09-29), with 3.13.4 released 2026-09-15.
- **Not confirmed:** the exact Dart patch bundled with each 3.47.x hotfix. `flutter` is not on PATH on this machine, so `flutter --version` could not be run. If a 3.47.x build bundles Dart < 3.13.4, `^3.13.4` fails to resolve. Either confirm with `flutter --version` on the dev and CI machines, or loosen the constraint to `^3.13.0`.
- **Provenance:** the existing `pubspec.yaml` is a `dart create` **console template**: "A sample command-line application" with `path`, `lints` and `test`. It is not a Flutter app. The spine's "(existing pubspec.yaml)" justification therefore only proves which Dart SDK was installed. The project must be re-scaffolded with `flutter create --platforms=android`, which also picks up `flutter_lints` in place of `lints`.
- **"Bump to 3.50":** the next stable is the "Fall stable release in November" per the 3.47 blog. Its version number is not confirmed, so say "next stable" rather than assume 3.50.
- **Sources:**
  - https://flutter.dev/blog/whats-new-in-flutter-3-47
  - https://raw.githubusercontent.com/flutter/flutter/stable/CHANGELOG.md
  - https://raw.githubusercontent.com/dart-lang/sdk/stable/CHANGELOG.md

### F9 — Material/Cupertino leaving the SDK (MEDIUM, missing from spine)

- **Verified:** in Flutter 3.47, standalone `material_ui` / `cupertino_ui` reached 1.0. The in-SDK libraries are "scheduled for formal deprecation in the upcoming Fall stable release in November". The migration is `dart fix --apply --code=migrate_design_widgets`. Localizations moved too: `GlobalMaterialLocalizations.delegates` now covers Cupertino and Widgets.
- **Impact:** the spine plans to bump to the November stable, and the UI shell is GymMane-derived Material. The bump will raise deprecation warnings on every `package:flutter/material.dart` import.
- **Change:** decide now whether `ui/` imports `material_ui` (recommended for a greenfield app) and add it to the Stack table and AD-1's "may import" column.
- **Source:** https://flutter.dev/blog/whats-new-in-flutter-3-47

### F10 — `flutter_riverpod` ^3.4.1 (OK)

- **Status:** latest is 3.4.3, and the caret resolves. Optionally pin `^3.4.3`.
- **Source:** https://pub.dev/packages/flutter_riverpod

### F11 — `path_provider` ^2.1.6 (OK)

- **Status:** latest is 2.1.6. It may become a transitive dependency via `drift_flutter`, but it is still needed for backup temp paths.
- **Source:** https://pub.dev/packages/path_provider

### F12 — Android minSdk 24 / target SDK (OK, make target explicit)

- **minSdk:** the Flutter stable defaults are `minSdkVersion 24`, `compileSdk 36` and `targetSdk 36`, with NDK 28.2.13676358. The spine's 24 matches.
- **Target SDK:** Play requires **targetSdk 36 (Android 16)** for new apps and updates from 2026-08-31, with extensions possible until 2026-11-01. "Current Play requirement" is correct but vague, so write `36` explicitly.
- **Rationale:** "as GymMane and Kharcha" is weak. GymMane's `flutter_launcher_icons` uses `min_sdk_android: 21`. The real reason is the Flutter default.
- **Sources:**
  - https://raw.githubusercontent.com/flutter/flutter/stable/packages/flutter_tools/gradle/src/main/kotlin/FlutterExtension.kt
  - https://developer.android.com/google/play/requirements/target-sdk

### F13 — INTERNET permission in release builds (OK)

- **Verified:** the Flutter app template declares `INTERNET` only in `src/debug/AndroidManifest.xml` (and `profile`). The `main` manifest has no `<uses-permission>`. AD-10's premise holds.
- **Caveat:** plugin manifests can still merge `INTERNET` in, which is why AD-10's CI check of the merged release manifest is the right control. Keep it.
- **Sources:**
  - https://raw.githubusercontent.com/flutter/flutter/stable/packages/flutter_tools/templates/app/android.tmpl/app/src/debug/AndroidManifest.xml.tmpl
  - https://raw.githubusercontent.com/flutter/flutter/stable/packages/flutter_tools/templates/app/android.tmpl/app/src/main/AndroidManifest.xml.tmpl

### F14 — Google Play READ_SMS policy (OK)

- **Verified:** READ_SMS is restricted to default SMS, Phone or Assistant handlers. "SMS-based money management (e.g. budgeting)" is a listed exception use case, subject to Play review via the Permissions Declaration Form. Apps that don't qualify must remove the permission. The Spyware policy forbids exfiltrating non-financial SMS.
- **Conclusion:** AD-9's design (a `play` flavor without READ_SMS until approval, plus a sender allowlist in Kotlin) matches the policy.
- **Source:** https://support.google.com/googleplay/android-developer/answer/10208820

### F15 — Kotlin "the Flutter template's bundled version" (OK)

- **Verified:** the Flutter 3.47 dependency matrix is KGP 2.4.0, AGP 9.1.0, Gradle ≥ 9.3.1 and Java 17.
- **Optional:** record these in the Stack table for reproducible builds.
- **Source:** https://flutter.dev/blog/whats-new-in-flutter-3-47

## Recommended Stack table edits

| Item | Spine | Recommended |
| --- | --- | --- |
| SQLite native | sqlite3_flutter_libs (current) | remove; `drift_flutter ^0.3.1` (sqlite3 3.x build hooks) |
| drift / drift_dev | ^2.34.3 / matching | ^2.35.2 / ^2.35.1 (+ build_runner ^2.16.1) |
| file_picker | ^8.1.7 | ^13.1.0 (API changes vs GymMane code) |
| share_plus | ^12.0.2 | ^13.3.1 |
| archive | ^4.0.9 | ^4.5.2 |
| intl | ^0.20.2 | ^0.20.3 (SDK-pinned) |
| Dart | ^3.13.4 | confirm via `flutter --version`, or ^3.13.0 |
| Material | (implicit SDK) | decide `material_ui` ^1.x |
| target SDK | current Play req | 36 |
| AD-12 command | `drift_dev schema dump` | `dart run drift_dev make-migrations` |
