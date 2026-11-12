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

- source_spec: `spec-icici-upi-debit-format-row.md`
  summary: When a message's `senderKey` is blank or unregistered (a paste with no or an unknown sender, or a capture from a user-added sender), try every bank's format rows before the generic patterns, so a bank-row message parses without its bank's sender.
  evidence: The paste sheet's sender is optional, and a user can add a sender the registry lacks; with a blank or unregistered `senderKey`, `parseSms` uses only the generic patterns, so the ICICI UPI debit (and the BOB and Union row messages) still fail to parse when pasted without a sender or captured from a user-added sender. The user chose the row-only fix (2026-11-04); this changes AD-9's parsing rule and Story 3.5's paste rule, so it needs a correct-course first. Risks: a matching row with an invalid amount returns null with no generic fallback (`parse_sms.dart:209`), so one bank's row could block another bank's message; registry order picks the winning row; a row with no merchant group names its own bank as the merchant (`parse_sms.dart:324`); and a blank-sender paste dedupes by `sourceHash` only, so re-pasting an already-captured message would add a duplicate.

- source_spec: `spec-icici-upi-debit-format-row.md`
  summary: Say in the Paste SMS failure message, or in the sender field's hint, that a bank SMS may need its sender, so a blank-sender paste of a bank-row message tells the user what to add.
  evidence: A blank-sender paste of an ICICI, BOB or Union row message shows only "Couldn't find a transaction in this message." (`smsPasteUnreadable`), and the sender field says "(optional)". Review finding blind 2. It predates this change (Story 3.5), and the change's matrix pins that message.

- source_spec: `spec-icici-upi-debit-format-row.md`
  summary: Count or show captured messages from active bank senders that fail to parse, instead of acking them silently, so a missed bank format gets noticed and can be pasted.
  evidence: `SmsImportNotifier` acks an unparsed message with no count or log (`lib/state/sms/sms_import_notifier.dart:337-339`), which is how a real ICICI debit from 2026-11-02 was lost. AD-9 acks unparsed messages by design, so this needs a correct-course. Review finding blind 8.

- source_spec: `spec-icici-card-spend-format-row.md`
  summary: Let the ICICI UPI debit row's payee group match a line break (`[\s\S]+?` instead of `.+?`), as the card row's merchant group now does.
  evidence: With `.+?`, a reflowed body with a line break inside the payee name skips the row. The generic patterns then find the message ambiguous and return null, so the debit is dropped. Review findings blind 1 and verification-gap other 1; this story's intent forbids changing the UPI row.

- source_spec: `spec-icici-card-spend-format-row.md`
  summary: Stop a credit-card bill payment from double counting the card's spends in debit totals, for example by treating payments to the user's own card as transfers that totals leave out.
  evidence: Captured ICICI card spends now count as debits (0.95, auto-add), and the bill paid from a captured bank account is another debit. `totalsFor` sums every counted debit whatever its category, so a period's debit total includes that spending twice. The architecture spine defers "account transfers, an accounts entity", so this needs an architecture decision. Review finding blind 5.

- source_spec: none
  summary: Seed a built-in Investments category through a migration (reusing an existing `investments` slug instead of duplicating it) and add parser keyword rules for Groww, Zerodha, Angel One/Angel Broking, INDmoney, Upstox, Kuvera, Paytm Money, ET Money, Dhan, Smallcase, and mutual fund / SIP / BSE StAR MF / NSE / ICCL clearing debits.
  evidence: Split from the 2026-11-12 on-device feedback run (user chose to build the review category chip and merchant memory first). Investment debits currently fall back to Transfers because `categorySlugFor` (`lib/domain/parsing/rules/parse_sms.dart:180`) has no investment rules and `kCategorySeeds` has no Investments category.

- source_spec: none
  summary: Show the last backup date and nudge the user to export a backup when none has been exported in N days, keeping manual Export/Restore (AD-11) unchanged.
  evidence: Split from the 2026-11-12 on-device feedback run. Uninstalling wiped the user's budgets and ledger, which AD-10 makes expected (platform backup off), and the user had no recent manual export to restore.

- source_spec: `spec-review-category-chip-and-merchant-memory.md`
  summary: Add `MerchantRuleRepository: merchant_rules` to the architecture spine's Structural Seed (Repository ownership), and record the `merchant_rules` table (schema v3) and the `RecategorizeCommand` (`transactions` + `merchant_rules` in one `db.transaction`) beside the onboarding command in AD-3.
  evidence: The spec adds the `merchant_rules` table with `MerchantRuleRepository` as its only writer and forbids editing `ARCHITECTURE-SPINE.md` in app work, so the spine's ownership list still names eight tables.

- source_spec: `spec-investments-category-and-merchant-keywords.md`
  summary: Record in the architecture spine that a drift data migration (`from3To4`, schema v4) writes `categories` and `transactions` from `AppDatabase`, as a second AD-3 exception beside `BackupService` import, and that AD-12 covers data-only schema bumps.
  evidence: The v4 migration seeds Investments and moves waiting review rows with raw SQL, outside `CategoryRepository` and `TransactionRepository`, and app work may not edit `ARCHITECTURE-SPINE.md`. Review finding blind 3 (pass 2).

- source_spec: `spec-investments-category-and-merchant-keywords.md`
  summary: Widen the investment keywords to joined exchange forms (BSEMF, NSEMFSS), `MF` after a fund house name, the registrars CAMS and KFintech, and brokers such as 5paisa, Fyers, ICICI Direct, HDFC Securities, Kotak Securities, Motilal Oswal and Sharekhan.
  evidence: Many SIP debits arrive as NACH auto-debits under these names and still land in Transfers; the human-approved keyword list omits them. Review finding blind 7 (pass 2).

- source_spec: `spec-investments-category-and-merchant-keywords.md`
  summary: Check whether real transactional bank SMS carry mutual-fund promo tails; if they do, a person-to-person payee's debit with such a tail is misfiled as Investments by the wording rule (medium, unverified).
  evidence: `categorySlugFor` matches the wording rule against the whole body, and only a merchant keyword earlier in the table rescues it. Settle by collecting real HDFC, SBI and ICICI debit SMS with promo text. Review finding blind 1 (pass 2).
