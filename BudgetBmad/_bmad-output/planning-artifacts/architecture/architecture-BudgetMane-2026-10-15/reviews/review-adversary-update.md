# Adversarial Review (update): AD-8 eligible budget and AD-9 registry/normalisation

- **Spine:** `ARCHITECTURE-SPINE.md` (updated 2026-10-15)
- **Companion:** `specs/spec-budgetmane/game-catalog.md`
- **Method:** for each changed rule, build two units one level down that each obey every AD to the letter, then show they still clash. Each clash is a hole, and each comes with the AD text that closes it.
- **Verdict:** the update is directionally sound, but it opens **3 high-severity holes** and **3 medium ones**. The worst two are (a) no owner for reconciling `SenderRule`s against a registry that grows after onboarding, and (b) "eligible budget" being evaluated per day, which turns reset/end into a way to farm period-close and daily XP instead of blocking it.

---

## H1. Registry grows after onboarding: no owner for re-seeding, and stored rules can diverge from the registry (HIGH)

**What AD-9 says:** `banks.dart` "seeds the default `SenderRule`s at onboarding". `SenderRepository` alone writes `sender_rules` (AD-3). Every schema change is a drift migration (AD-12).

**Unit A, "Sender settings" story:** treats the registry as onboarding-only input. After onboarding, `sender_rules` is user-owned: the user can delete a default sender ("stop reading SBI"), and the delete is a hard delete. App v1.1 adds `AXISBK`. Nothing re-seeds it, because onboarding is done (`onboardingDone = true`). Existing users never get new banks.

**Unit B, "Bank coverage" story:** wants new banks to reach existing users, so it writes a drift migration that inserts the new registry headers (data seeding in a migration, which AD-12 doesn't forbid), *or* it adds `SenderRepository.ensureDefaults()`, called on startup, that inserts every registry header that is missing. Both obey AD-3, because `SenderRepository` (or the migration it owns) is the writer.

**Clash:**
- B's `ensureDefaults()` **resurrects** the senders that A's user deleted on every launch. That breaks A's feature.
- B's migration approach runs once per schema bump, but a registry change does not need a schema change. A registry-only update therefore ships no migration and seeds nothing, so B's own guarantee silently fails.
- A backup from v1.0 restored into v1.2 (AD-11 step 4, "open and migrate") gets the migration-seeded rows only if the migration re-runs. The file is already at the current `schemaVersion` if it was exported after the bump, so whether the restored rule set gets the new banks is decided by accident.
- `SenderRule` has no `bankId` or `origin`. So no unit can tell "default the user kept" from "default the user removed" from "custom sender the user added". The registry and the stored rules can disagree, and nobody can even detect it.

**Fix (tighten AD-9, Bank registry and Sender rules):**
> `SenderRule{address (normalised, UNIQUE), bankId?, origin: registry|user, disabledAt?}`. Users never hard-delete a `registry` rule. "Remove" sets `disabledAt` (a tombstone, mirroring transaction tombstones). The reconcile function `reconcileSenderRules(registry, stored) → inserts` lives in `domain/parsing/rules/`. It is pure, and it returns registry headers that have no stored row (by `address`). It never touches `disabledAt` rows or `user` rows. `SenderRepository.applyRegistry()` is the only caller that writes. It runs at app start after migrations, at onboarding, and as AD-11 import step 5b. Registry content changes never ship as drift migrations.

Also add `sender_rules` to the AD-2 persisted list with this shape, and make onboarding a named command (`state/commands/complete_onboarding.dart`), because it writes `settings` and `sender_rules` together (AD-3).

---

## H2. "Eligible on local date d" turns reset and end into XP farming, and units disagree on which date a period close counts on (HIGH)

**What the spine/catalog says:** eligible budget on d means "active on d, and its current period started on a calendar boundary". Period close: `⌊100 × share⌋`, where share = eligible budgets that survived ÷ "eligible budgets in it". Day under budget: share over eligible budgets on d.

**Unit A, `periodCloseXp`:** evaluates eligibility on the **last local date of the closing period** (d = boundary − 1 day). That's the natural reading of "eligible budgets in it".

**Unit B, `periodCloseXp`:** evaluates eligibility on the **boundary date itself** (d = first day of the new period). It dates the XP award there too, because the catalog says "per calendar boundary", and that's when the snapshot tick (AD-8) fires.

**Clash 1 (different numbers):** a budget whose `endedAt` falls on the last day of the period is active on d in A, so it counts in the denominator, and it did not survive (ended by `endedAt`), so share falls. In B it is inactive on the boundary, so it leaves the denominator and share rises. Same ledger, different XP. The XP-per-date history also differs (A dates the award on the last day, B on the boundary), so any "XP this period" or "XP this week" view splits the award across different ranges.

**Clash 2 (farming, in both A and B):** on day 28 the user sees that budget "Food" is doomed. They tap Reset. From that moment Food's current period started on a reset, so it is **ineligible for the rest of the period**:
- Day-under-budget share for days 28–30 drops Food from the denominator, so share goes up.
- Period-close share drops Food from the denominator, so share goes up, possibly to 1.0. With ≥ 2 other budgets surviving, the user also collects the **clean sweep** (+50) that Food's failure would have denied.
- Ending the budget (`endedAt`) and re-creating it does the same.

The catalog claims eligibility "removes new-budget and reset farming". For downside farming it does the opposite: reset/end becomes the way to delete a failure from the score. The only cost is `periodStreak`, and the user can choose to pay that.

**Fix (tighten AD-8, Terms):**
> **eligible budget** is defined per **calendar window** W = [boundaryₖ, boundaryₖ₊₁), not per date. A budget is eligible in W iff it was active at boundaryₖ, and its period covering boundaryₖ started on a calendar boundary (`startedAt ≤ boundaryₖ` and no reset at boundaryₖ's instant other than the boundary itself). Once eligible, a budget **stays in the denominator for all of W**. A reset or `endedAt` inside W makes it count as "not under budget" for every remaining day of W and "not survived" at close. Period-close and clean-sweep XP are attributed to the local date of boundaryₖ₊₁ (the first day of the new window). Day-under-budget XP for d is attributed to d and only becomes final once d has ended.

Update `game-catalog.md`'s "Eligible budget" section to match. Add a rules test: "resetting a failing budget never increases any XP total".

---

## H3. Kotlin cap and window vs Dart's `lastScanAt` and -P drop: messages are lost silently (HIGH)

**What AD-9 says:** Kotlin "applies the same normalisation" to inbox addresses to match the sender list, returns raw `{id, address, body, receivedAtMs}`, and caps output at 1500. "A scan drops headers ending in `-P` before normalising." `scan` owns "the `lastScanAt` update".

**Unit A, Kotlin `SmsChannel`:** normalises each inbox address. `VM-HDFCBK-P` normalises to `HDFCBK`, which is in the list, so the message is returned (correct: the suffix is stripped and the raw address is preserved). The inbox query is `ORDER BY date DESC LIMIT 1500`, newest first.

**Unit B, Dart `SmsImportNotifier.scan`:** drops `-P` addresses (the "scan" is Dart). It imports the rest and sets `lastScanAt = now`.

**Clash:**
- On a full 90-day scan of an active inbox, HDFC alone can send hundreds of `-P` promos. A returns 1500 messages, many of them promos B then throws away. Real debits older than the 1500th message are never returned, and because B advances `lastScanAt` to `now`, the incremental window never reaches them again. The data loss is permanent and silent.
- If a Kotlin implementer reads "a scan drops -P" as applying to the channel and filters in Kotlin, the problem gets smaller but parsing-adjacent logic is now split between Kotlin and Dart, which AD-9's own "Prevents" forbids. The spine leaves the location ambiguous.
- Whether Kotlin can see the suffix: it can, because it gets raw inbox addresses and only the *list* is normalised. But "applies the same normalisation" means a second implementation of `normalizeSender`, and the "shared test vector" has no stated location, format or owner. The Kotlin unit and the Dart unit can each pass their own vector.

**Fix (tighten AD-9, Kotlin channel and Scanning):**
> `SmsChannel` takes `{senders, sinceMs, untilMs?}` and returns messages ordered by `receivedAtMs` **ascending**, capped at 1500, plus `{truncated: bool}`. The `-P` drop happens **in Kotlin before the cap**, as part of sender matching (it is matching, not parsing), and it is driven by the same vector. `scan` sets `lastScanAt = max(receivedAtMs)` of the returned page, not `now`, and loops while `truncated`. The shared vector is `test/fixtures/sender_normalisation.yaml` (input → normalised | dropped). Both the Dart unit test and a Kotlin JVM unit test load it, and the test is a CI job under AD-13.

---

## M1. Format rows vs generic patterns: two parse paths with no defined shape or precedence (MEDIUM)

**What AD-9 says:** the registry holds "optional format rows". `parseSms` is "one pure function" with generic patterns ported from Kharcha. "Bank-specific formats are data rows."

**Unit A, the registry author:** defines `FormatRow{direction, RegExp pattern}` with named groups `amount`, `merchant`, `account`.

**Unit B, the parser author:** writes `parseSms(String sender, String body)`, tries the Kharcha generic patterns first, and gives confidence 0.95 on a generic match. It consults format rows only on a generic miss, and expects `FormatRow{regex: String, groups: Map<String,int>}`.

**Clash:**
- The shapes are incompatible: the registry won't compile against the parser.
- Even after reconciling the shapes, precedence decides `confidence`, and `confidence` decides persisted `status` (`auto` vs `review`). That status is stored, never re-derived. Fixing precedence later does not fix rows already imported.
- The sender to bank lookup is undefined. A takes it from the registry headers, B from a `SenderRule.bankId` that doesn't exist. A user-added custom sender has no bank.

**Fix (tighten AD-9, Parsing):**
> The `FormatRow` shape is defined once in `domain/parsing/model/format_row.dart`: `{direction, pattern (String, compiled once), named groups amount, currency?, merchant?, occurredAt?}`. `parseSms(normalizedSender, body, registry)` resolves `bankId` from the registry by sender. It tries that bank's format rows first (match confidence 1.0), then the generic patterns (confidence per Kharcha). The first match wins. Every fixture in `<bankId>.yaml` asserts the expected `confidence` band as well as the fields.

---

## M2. Normalisation changes vs stored data: rules, `Transaction.sender`, paste hashes (MEDIUM)

**What AD-9 says:** `SenderRepository` stores normalised addresses (UNIQUE). Paste hash = `sha256("paste\n" + normalizedSender + "\n" + body)`. Both import paths store `sender` as "a string copy", without saying raw or normalised.

**Unit A, inbox import:** stores `sender = address` (raw, `VM-HDFCBK-T`), because the inbox hash uses the raw address.

**Unit B, Insights "by sender" / the review screen:** groups on `sender` and assumes it is normalised (it joins to `sender_rules.address` to show the bank name).

**Clash:**
- A's rows never join, and the grouping splits one bank across `VM-HDFCBK-T`, `AD-HDFCBK-S`, and so on.
- The suffix-stripping change itself: v1 hasn't shipped, so no stored data needs migrating today. But the spine has no rule for the *next* change to `normalizeSender`. After one, stored `sender_rules` can hold both `HDFCBK-T` and `HDFCBK`, which pass UNIQUE but are duplicates. Paste hashes computed under the old normalisation no longer match a re-paste, which resurrects a tombstoned paste: the duplicate/resurrection that AD-9 says it prevents.

**Fix (tighten AD-9, Normalisation and Importing):**
> `Transaction.sender` stores the **raw** address, and `Transaction.senderKey` stores `normalizeSender(raw)`. Both are written at import. Every grouping or join uses `senderKey`. The paste hash uses the **raw pasted sender trimmed/uppercased only** (not `normalizeSender`), so hashes never depend on normalisation rules. Any change to `normalizeSender` must ship with a drift migration that re-normalises `sender_rules.address` (merging collisions, keeping the earliest row) and recomputes `senderKey`.

---

## M3. `catalog.dart` "must match" `game-catalog.md`, with no mechanism or tiebreak (MEDIUM, small)

**Unit A, the domain author:** adds `budget-hoarder` to `catalog.dart` (a new id that is never reused, so AD-8 is satisfied) and doesn't touch the spec.

**Unit B, the UI author:** builds the awards screen and its l10n keys from `game-catalog.md`'s table.

**Clash:** the award is missing from the screen or has no localisation. Nothing fails. There's also no tiebreak saying which file wins when they disagree, or what "versioned" means for `catalog.dart` (a constant? a field persisted with `AwardUnlock`?).

**Fix (tighten AD-8, Catalog):**
> `game-catalog.md` is authoritative. `test/domain/game/catalog_spec_test.dart` parses its tables (award ids, XP numbers, level formula samples) and asserts equality with `catalog.dart`. Every `awardId` needs `award_<id>_title` / `_desc` keys in `app_en.arb`, which the same test checks. `catalogVersion` is an int constant that is bumped on any change. It is not persisted, because unlocks are sticky by id.

---

## Lower-severity notes

- **`first-sms`** needs "came from the SMS inbox or a paste". `GameSnapshot` holds "counted transactions", but AD-8 doesn't say the snapshot carries `sourceHash`, `sender` or an origin field. State `origin ∈ {manual, sms, paste}` as a stored column (paste vs inbox can't be recovered from a hash). Otherwise one unit infers "has sourceHash" and another adds a column.
- **Paste vs inbox duplicates:** the same SMS pasted and later scanned gets two different hashes and is counted twice. That predates this update, but the new `-P` and suffix rules make it more likely that users paste messages the scanner skipped. Consider a cross-path soft-duplicate check in review.
- **Invalid normalised senders** (fail `^[A-Z0-9-]{3,25}$`): the spine doesn't say whether Kotlin skips them, Dart rejects them, or paste errors out. Make it: `normalizeSender` returns `null`. Scan skips; paste shows a validation error.
- **Registry headers vs normalisation:** the coverage test should also assert `normalizeSender(h) == h` for every registry header, so the registry can't hold a suffixed or prefixed header that never matches.
