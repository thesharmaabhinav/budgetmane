# Review: rubric and reconciliation, ARCHITECTURE-SPINE.md (BudgetMane, 2026-10-15)

Reviewer scope: the spine and `.memlog.md`, checked against Kharcha (`mobile/src/lib/*.ts`, `mobile/src/state/LedgerProvider.tsx`, `mobile/src/app/**`, `mobile/modules/kharcha-sms/**/KharchaSmsModule.kt`, README) and GymMane (`pubspec.yaml`, `lib/state/awards_state.dart`, `lib/services/{local_store,home_widget_bridge,backup_zip}.dart`, `android/app/build.gradle.kts`, `.github/workflows/build-apk.yml`). The spine was not edited.

## Verdict

**The core is sound but not ready to bind features yet.** The money, HP, carry, game-derivation and layering decisions (AD-1 to AD-8) are strong and mostly enforceable. The gaps are in three places:

1. The operational envelope: CI, signing, a pinned toolchain and flavor mechanics are thin or contradict GymMane.
2. The aggregates outside the bars: insights, home totals, the scan lifecycle and the category model.
3. A few edge cases inside the adopted ADs that two features would handle differently: the HP ratio when maxHp ≤ 0, the currency of a converted amount, and the budget lifecycle.

Severity counts: High 5, Medium 9, Low 7.

---

## Part 1: Rubric

### 1.1 Divergence points for the feature level

| # | Sev | Where | Finding | Fix |
| --- | --- | --- | --- | --- |
| R1 | **High** | AD-5 / missing AD | AD-5 defines "counted" only for HP. Kharcha's Home ("spent / received this month"), Insights (Week / Month / Year by category) and the Budgets summary each filter the ledger inline. Kharcha's own filters already disagree with AD-5: it counts `review`, excludes credits and uses calendar months. Without a shared rule, the Insights, Home and Budgets features will each choose their own status filter, credit handling and period definition. | Add an AD covering ledger aggregates. One `domain/ledger/counted.dart` predicate (`status ∈ {auto, manual}`) is used by every aggregate. Name the insight ranges in `domain/time/`: week starts on a fixed weekday (Kharcha uses Monday); "Month" means the budget period (periodStartDay) or a calendar month, decided once; Year is calendar or period-based. Decide whether insight totals are gross debits or net of credits. |
| R2 | **High** | AD-6 / AD-7 / AD-8 | Carried debt can make `maxHp(Pₙ) = limit − debt` zero or negative. AD-8's game rules read `hp / maxHp`, and the health-bar UI will also draw that ratio. Each would handle division by zero and negative max differently. | Define `maxHp` as floored at 0 (or at a minimum such as 1 minor unit). Add one `domain/budget/hp_ratio.dart` that returns a clamped ratio with explicit cases for `maxHp ≤ 0` and `hp < 0`. Require both the UI and the game rules to use it. |
| R3 | **High** | AD-4 | `convertedAmountMinor` is a bare int, and its currency is implicitly "the budget's currency". If the transaction is later recategorised to a budget in another currency, or the budget's currency changes, the stored amount is silently read in the wrong currency. It is also undefined whether `needsRate` is persisted or derived. | Store the conversion as `Money converted` (amount and currency). It counts only when `converted.currency == budget.currency`; otherwise it falls back to `needsRate`. State that `needsRate` is derived and never stored, consistent with AD-2. Require `BudgetLimit.limit.currency == Budget.currency`, enforced in `BudgetRepository`. |
| R4 | **High** | Entities / AD-5 / parser | The category model is under-specified against Kharcha. Kharcha has 8 fixed category names, `category NOT NULL`, and the parser's `categoryFor` returns a name, with "Transfers" as the fallback. The spine uses UUID ids, `archivedAt` (which implies user-editable categories) and "uncategorised spends hit no bar" (which implies a nullable category). It is undecided: (a) whether users can create or rename categories; (b) how the pure `domain/parsing` output maps to a category UUID; (c) whether `categoryId` is nullable or falls back to Transfers; (d) what happens when the parser targets an archived category. | Seeded categories get a stable `slug` (UNIQUE). `ParsedSms` returns a slug, and `TransactionRepository` resolves it, with a fallback for unknown or archived slugs. Decide whether `categoryId` is nullable and whether category CRUD is in v1. |
| R5 | Medium | AD-9 / Settings | The SMS scan lifecycle is missing. Kharcha has `lastScanAt`, a 90-day first scan or full rescan, an incremental scan starting at `lastScanAt − 120 s`, an automatic scan on app resume, a manual "Read new bank SMS" action, a single-flight lock and a 1500-message cap. None of this is decided, and `lastScanAt` and `onboardingDone` are missing from the Settings list. Onboarding, Home and app-resume would each implement scanning differently. | Add a single `SmsImportNotifier.scan({full})` that owns the window, the overlap, the lock, the `lastScanAt` update and its trigger points. List all settings keys: `periodStartDay`, `autoAdd`, `readSms`, `lastScanAt`, `onboardingDone`, `defaultCurrency`, theme. |
| R6 | Medium | AD-9 | `status = auto or review from confidence and autoAdd` gives no threshold. Kharcha uses `autoAdd && confidence ≥ 0.9`. Pasted SMS is always `review` in Kharcha, and its hash is `sha256(sender\nbody)` with `occurredAt = now`. The spine's hash formula needs `receivedAtMs`, which a paste does not have. So paste dedup and paste date are undefined, and the `\|` delimiter is ambiguous because a body can contain `\|`. | Put `autoAddThreshold = 0.9` in `domain/parsing/`. Define the paste path: status is always `review`; hash = `sha256(normalizedSender \n body)`; `occurredAt` is the paste time, editable. Use an unambiguous encoding such as `\n` or a length prefix, and note that the hash deliberately differs from Kharcha's. |
| R7 | Medium | AD-9 (Kotlin) | Kharcha's Kotlin side does more than the "allowlist + window" the spine allows. It normalises senders (`trim().uppercase()` and strips `^[A-Z]{2}-`), skips bodies over 4000 characters and caps output at 1500. Kharcha's sender editor uppercases on save and validates `^[A-Z0-9-]{3,25}$`. If normalisation lives in both Kotlin and Dart, the two will drift. | Put sender normalisation in `domain/parsing/sender.dart`. `SenderRepository` stores the normalised address (UNIQUE). Kotlin receives the already-normalised list and applies the same regex, pinned by a shared test vector. Allow the length filter and cap explicitly in the Kotlin side, or move them to Dart. |
| R8 | Medium | AD-6 / AD-8 / entities | The budget lifecycle is undefined. "At most one active budget" has no `active` or `archivedAt` field. Kharcha supports removing a budget and moving a budget to another category; the spine says neither whether removal is a delete or an archive, nor what happens to history and XP. AD-7 "stops at budget creation", but `Budget.createdAt` is not listed, and it is undefined whether a partial first period (budget created mid-period) can count as "survived". | Add `Budget{id, categoryId, currency, carryPenalty, createdAt, archivedAt?}`. A removal archives the budget, and its history still feeds XP. A category change means archive and create. A first partial period is either eligible or not, decided once in AD-8. |
| R9 | Medium | AD-8 / GymMane | GymMane's award UX depends on `pendingAwards` and `awardsSeen` (the celebration queue and the "new" badge). The spine persists only `AwardUnlock(awardId, unlockedAt)`, so where "seen" lives is undecided. A feature will add a column, shared_preferences, or in-memory state that re-celebrates on every launch. | Add `seenAt` (nullable) to `AwardUnlock`, written only by `AwardRepository`, or rule that seen state lives in the settings table. Also decide whether time-driven awards (streaks, period ends) are evaluated on day or period rollover while the app is open, not only "after a write and at app start". |
| R10 | Medium | AD-9 flavors | (a) The rule "SMS UI is hidden" in non-SMS builds would also hide paste-SMS. Kharcha's README explicitly keeps paste-SMS in the no-permission edition, and paste needs no permission. (b) `SMS_ENABLED` has no defined mechanism: Gradle `buildConfigField`, `--dart-define`, or Flutter's `appFlavor`. (c) Placing `SmsChannel` in `src/fdroid/` means the code must move or be duplicated once Play approves. (d) `applicationId` per flavor is unset; the same id with different signers blocks switching between F-Droid and Play. | Split the capability into `smsInboxAvailableProvider` (flavor) and paste-SMS (always on). Pick one flag mechanism, for example `appFlavor` in Dart plus a manifest per flavor. Put the channel in a shared `src/sms/` source set that flavors opt into. Fix `applicationId` (and any suffix) per flavor. |
| R11 | Low | AD-1 | The Rule "`ui/` imports `domain/` types only" is not lint-enforceable, because an import of a file brings its functions as well. A widget can call an `hp()` function and the test passes. | Put types in `domain/**/model/` and functions in `domain/**/rules/`. The architecture test allows `ui → domain/**/model/**` only. |
| R12 | Low | AD-3 | "The notifier triggers AwardEvaluator after commit" depends on every notifier remembering to do it, and backup restore and SMS import are not UI notifiers. | Make `AwardEvaluator` a provider that listens to the drift watch stream behind `GameSnapshot`. Writers then cannot forget. |
| R13 | Low | AD-11 | A restore copies `readSms = true` and `lastScanAt` onto a device or flavor without the permission. | After a restore, reconcile `readSms` with the actual permission and flavor, and clear `lastScanAt` or keep it, decided once. |
| R14 | Low | Entities | The ER diagram's `SENDER_RULE ||--o{ TRANSACTION` implies a foreign key. Kharcha stores a `sender` string, and removing a sender rule keeps its entries. | State that `Transaction.sender` is a string copy, with no foreign key. |
| R15 | Low | Stack | `uuid`, `crypto` (sha256) and `build_runner` are not listed. It is undecided whether drift's generated `*.g.dart` files are committed, which matters for F-Droid reproducibility. | Add the packages, and decide whether generated code is committed or generated in CI. |

### 1.2 Rules that are enforceable and prevent their divergence

- AD-2, AD-4 (apart from R3), AD-6, AD-7 (apart from R2), AD-10 and AD-12 have concrete, testable rules, and each prevents what it says it prevents.
- AD-8's "survived" definition stops reset-farming, and its ratio-only inputs keep game balance independent of currency size. Both are good.
- AD-1 is partly enforceable (R11).
- AD-10's rule relies on "CI checks the merged release manifests", but the spine defines no CI (O1). As written, this check is unenforceable.

### 1.3 Deferred items that could let units diverge

| # | Sev | Item | Problem |
| --- | --- | --- | --- |
| D1 | Medium | Notifications / home-screen widget | They are not just "read-only consumers of providers". GymMane's `home_widget_bridge.dart` renders images and writes them through `home_widget` into platform storage (SharedPreferences), because Android widgets run outside the Flutter engine. A widget therefore persists rendered HP and XP, which conflicts with AD-2's "no shared_preferences". Budget-alert notifications that are scheduled or run in the background need HP computed outside the app's provider graph. **Fix:** in AD-2, allow one explicitly disposable widget snapshot, written only by `WidgetBridge` from domain output, never read back. Or keep the widget out of v1. |
| D2 | Low | Character design | Safe, as long as the character state is a function of AD-8 inputs. Add one line requiring it to use `hp_ratio` (R2). |
| D3 | Low | Specific XP curve, award list, streak definitions | Safe only if "streak" units are fixed: days or periods, per budget or global, and whether `occurredAt` or `createdAt` defines a "day logged". Otherwise two catalog entries will define a streak differently. Fix the units in AD-8; let the catalog tune only the thresholds. |

Encrypted backup, additional languages, timezone travel, recurring transactions and the Play declaration are safe to defer.

### 1.4 Contradictions with the source repos the spine claims to ratify

| # | Sev | Claim | Reality |
| --- | --- | --- | --- |
| C1 | **High** | "Builds are reproducible and signed locally." | GymMane's working F-Droid reproducible pipeline (`.github/workflows/build-apk.yml`) uses a **pinned** Flutter version (`FLUTTER_VERSION: '3.41.9'`), `--enforce-lockfile`, a fixed `PUB_CACHE`, `--split-debug-info`, a jni build-id patch, `--split-per-abi`, CI signing from GitHub Secrets, and `versionCode = flutter.versionCode*10 + abi`. The spine's Stack says "3.47.x — confirm, bump to 3.50", which is unpinned and incompatible with reproducible builds. Local signing also contradicts the GymMane process the spine borrows. |
| C2 | Medium | AD-5 counting is described in the memlog as "from Kharcha statuses". | Kharcha counts `review` entries in budgets, Home and Insights (`status !== 'ignored'`), and budgets ignore credits. The spine's rule (exclude review, credits heal) is a deliberate change of behaviour, not a ratification. Mark it as an intentional deviation so nobody "fixes" it back to match Kharcha. |
| C3 | Medium | "Dart ^3.13.4 (existing `pubspec.yaml`)" | The existing `budgetmane/pubspec.yaml` comes from a `dart create` console template ("A sample command-line application", `bin/`, `path`, `test`), not a Flutter app. The spine never says how the project becomes a Flutter app: `flutter create` in place, deleting `bin/`, the org and applicationId. The Dart constraint should come from the pinned Flutter SDK, not from this file. |
| C4 | Low | "GymMane-derived screens" and the `lib/screens` sources | GymMane screens are bound to `FitState` mixins over a single JSON blob in shared_preferences (`local_store.dart`). Reusing them means rewriting their state wiring to Riverpod. That is fine, but say it so agents do not import GymMane's state pattern alongside the screens. |
| C5 | Low | minSdk 24 "as GymMane and Kharcha" | GymMane's minSdk 24 is confirmed. Kharcha sets no explicit minSdk and uses the Expo default. This is harmless. |

### 1.5 Dimensions with no decision, deferral or open question

The spine has **no Open Questions section**. The following dimensions are not covered.

| # | Sev | Dimension | Needed |
| --- | --- | --- | --- |
| O1 | **High** | CI | Pick a platform (GitHub Actions, following GymMane) and the jobs: analyze, test (including `architecture_test` and the drift migration tests), building both flavors, the merged-manifest INTERNET check (AD-10), and a READ_SMS-absent check for the `play` flavor. |
| O2 | **High** | Signing and release | Where the keystore lives and who holds it; key.properties not committed; one key per flavor or shared; the F-Droid reproducible-build signature path; the versionCode scheme; split versus universal APKs; the release trigger and tag format. |
| O3 | Medium | Toolchain pin | One exact Flutter version, recorded in one place (CI env), which the F-Droid recipe reads. Lockfile enforced. |
| O4 | Low | Data at rest | The database and backup are unencrypted and contain raw SMS bodies. State that this is accepted (or that SQLCipher is deferred), so no feature adds encryption on its own. |
| O5 | Low | Performance envelope | AD-7 recursion and AD-8's full-history derivation run on every read. Set a target (for example 50k transactions, 10 years) and allow in-memory memoization keyed on the drift change stream. |
| O6 | Low | Theme and appearance setting | GymMane has theme or palette settings; Kharcha has light and dark. Decide that the setting is stored in `settings`. |
| O7 | Low | Migration from Kharcha data | Is importing a Kharcha `Snapshot` JSON (`schema: 1`) in scope? If not, say so. |

---

## Part 2: Reconciliation, Kharcha features and memlog requirements

| Kharcha capability or requirement | Landed? | Gap or divergence risk |
| --- | --- | --- |
| Manual entry (debit or credit, merchant, category, date) | Yes (flow diagram) | Validation (amount > 0, merchant required) has no owner. Default currency for entry is missing (R5 settings: `defaultCurrency`). |
| Transaction edit (merchant, category, status), detail screen with raw SMS | Partial | Editable fields are unspecified. The spine mentions delete and recategorise; Kharcha has no delete. Decide whether amount, date and delete are editable in v1 (each affects XP and awards). |
| Review queue (To review / In ledger / Ignored; "Looks right" sets auto, "Not a spend" sets ignored, "Fix") | Statuses yes | The Inbox shows only rows with `rawBody`. Transitions are not specified. Fine at feature level, but the auto threshold (R6) must be fixed. |
| Paste SMS | Diagram only | Hash, status, `occurredAt` and flavor availability are undefined (R6, R10a). |
| Device SMS reading with sender allowlist | Yes (AD-9) | Scan lifecycle (R5), sender normalisation (R7). |
| Sender rules (add, edit, enable, remove; defaults HDFCBK, VM-SBIUPI, AX-ICICIT seeded once) | Entity only | Seeding rule (once, and not for a returning user) and normalised UNIQUE address (R7). |
| Categories (8 fixed, parser keyword mapping, colours) | Partial | The category model is ambiguous (R4). Category colours and icons have no owner; put them in a `domain` seed or `ui/theme`, decided once. |
| Budgets per category, monthly | Yes, extended | Lifecycle (R8). Kharcha's "Across your budgets" total sums mixed currencies. Under AD-4 a total across budgets needs a rule: per currency, or ratio only. |
| Insights (Week / Month / Year, by category, share %) | **No** | R1. This is the largest functional gap. |
| Home summary (month spent and received, review count, latest list) | **No** | R1. |
| Preferences (onboardingDone, readSms, autoAdd, lastScanAt) | Partial | R5. |
| Onboarding (SMS consent or manual start) | **No** | Flavor-dependent: no SMS step in `play`. Gate it on the `onboardingDone` setting. |
| Encrypted Render backup | Excluded (memlog) | Correctly replaced by AD-11. |
| Memlog: budgets as health bars, drained, refill on period or manual reset | Yes (AD-5, AD-6) | None. |
| Memlog: debt HP and optional penalty carry | Yes (AD-5, AD-7) | Edge case at maxHp ≤ 0 (R2). |
| Memlog: XP, levels, streaks, awards, character | Yes (AD-8, Deferred) | Seen state (R9), streak units (D3). |
| Memlog: multi-currency, no FX | Yes (AD-4) | Currency of the converted amount (R3). The parser is INR-only (`Rs / INR / ₹`), so `ParsedSms` must carry `currency: 'INR'` explicitly. |
| Memlog: Android only; F-Droid and GitHub first, Play later; SMS isolated | Yes (AD-9) | Mechanics (R10), CI and signing (O1, O2, C1). |
| Memlog: GPLv3, CC BY-SA art, MIT attribution | Yes | None. |
| Memlog: i18n via gen-l10n, English only | Yes | None. |
| Memlog: version claims unverified ("local flutter not on PATH, verify") | Not closed | The Stack still says "confirm". Close it by pinning (O3). |

## Recommended order of fixes

1. O1, O2 and C1: CI, signing and the pinned toolchain, modelled on GymMane's workflow.
2. R1: an AD for aggregates and insight ranges.
3. R2 and R3: the HP ratio and the converted amount as `Money`.
4. R4 and R8: categories with slugs and nullability; the budget lifecycle.
5. R5, R6, R7 and R10: the SMS scan lifecycle, the paste path, sender normalisation and flavor mechanics.
6. R9 and D1: award seen state and the widget snapshot exception.
7. Add an Open Questions section for O4 to O7.
