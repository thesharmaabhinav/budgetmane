# Deferred Work

- source_spec: `spec-1-1-bootstrap-the-flutter-android-project.md`
  summary: Have CI build the `fdroid` release and fail if the merged manifest contains `android.permission.INTERNET`.
  evidence: Debug and profile manifests add INTERNET and plugins merge their own manifests; no test or workflow checks the release manifest. Belongs to Story 1.2 (CI guardrails).
- source_spec: `spec-1-6-app-shell-with-extension-points.md`
  summary: Port GymMane's shader-based `EdgeBlur` (with `edge_fade.frag` and its fallback) for the nav pill and top edge, as DESIGN.md's Elevation section describes.
  evidence: Not in Story 1.6's ACs; the human chose a glass pill with a sliding blob and deferred the edge blur (2026-10-17).
- source_spec: `spec-1-6-app-shell-with-extension-points.md`
  summary: Extract the startup system-UI calls in `main()` (portrait lock, edge-to-edge) into a testable helper, await the orientation future, and test both.
  evidence: No test calls `main()` or checks the `SystemChrome` channel calls, so deleting `setEnabledSystemUIMode` would fail nothing; the manifest still locks orientation.
- source_spec: `spec-1-6-app-shell-with-extension-points.md`
  summary: Check light-theme navigation-bar icon contrast on API 24–25 under edge-to-edge with a transparent nav bar (unverified, medium if true).
  evidence: `systemNavigationBarIconBrightness` needs API 26 and minSdk is 24, so white 3-button nav icons may sit on the light `pageBg`; settle by running on an API 24/25 emulator and keeping a translucent nav-bar color below API 26 if needed.
- source_spec: `spec-1-7-f-droid-reproducibility-spike.md`
  summary: Run `integration_test/sqlite_source_test.dart` on an Android emulator in CI (for example with `android-emulator-runner`) against a profile or release build, so a hook-built `libsqlite3.so` that fails to load can't pass CI.
  evidence: No workflow runs `integration_test/`, and the test ran once by hand on an x86_64 `api36` emulator. The hash, build-id and repro checks show the library is bundled, not that it loads. This fits Story 1.15's release workflow.
- source_spec: `spec-1-10-add-a-transaction.md`
  summary: Accept a `,` decimal separator in the transaction sheet's amount and converted fields when the keyboard emits one (unverified, medium if true).
  evidence: `parseMoney` and `convert` accept only `.`, and `TextInputType.numberWithOptions(decimal: true)` may show `,` on some Android keyboards in comma-decimal locales, which would make every fractional entry fail as `ledgerAmountInvalid`. Settle by typing a fraction on Gboard and Samsung Keyboard with a German system locale; a fix must also decide how `1,000` grouping is read.

- source_spec: `spec-3-8-sms-notification-listener-and-flavor.md`
  summary: Plain-style (non-MessagingStyle) SMS notifications collapse two identical messages from one conversation, because AD-9 keys the seen-set by `(sbn.key, address, body)`.
  evidence: Review finding 14 (Story 3.8). The spike saw MessagingStyle on every emulator image, so the plain path is a fallback; revisit in AD-9 if a real-phone or OEM SMS app posts plain notifications.
- source_spec: `spec-3-8-sms-notification-listener-and-flavor.md`
  summary: `BankSmsListener.toFields` and the Activity-bound `SmsChannel` routes have no automated test.
  evidence: Review finding 15. They need Android or Robolectric, which AD-13 avoids; the device matrix covers them manually.
- source_spec: `spec-3-8-sms-notification-listener-and-flavor.md`
  summary: Add the Kotlin JVM test command (`./gradlew :app:testFdroidDebugUnitTest`) to AGENTS.md "Running and verifying".
  evidence: Review finding 9. AD-13's local gate requires it for stories touching `android/`, but AGENTS.md lists only analyze and test; agent-context edits are deferred.
