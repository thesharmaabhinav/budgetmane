# Rubric review: spine update (spec reconciliation)

- **Spine:** `ARCHITECTURE-SPINE.md` (updated 2026-10-15, status final)
- **Against:** `specs/spec-budgetmane/SPEC.md` + `game-catalog.md`
- **Focus:** AD-8 eligible-budget + catalog link, AD-9 TRAI suffix / bank registry / fixtures / fdroid-only, AD-10 CI, AD-13 jobs/signing/distribution, conventions (INR, data at rest), Deferred table.

## Verdict

**Pass with fixes.** The structural reconciliation is sound: fdroid-only distribution, INR default, device-encryption at rest, TRAI suffix normalisation, bank registry and fixture coverage test, CI jobs and the Deferred table all line up with the spec, and every CAP-1..CAP-11 has a home. The weak spot is the game layer. Several catalog rules let a user farm XP or sticky awards through the very vectors CAP-8 says "earn nothing" (reset, back-dating, new budgets). `first-sms` also needs a transaction attribute that AD-8's "hpRatio, counts and dates only" input rule does not grant. One stale "character" reference remains.

## Findings

### F1 (high): reset and end-budget shrink the share denominator, so resets *raise* XP

**Where:** AD-8 *eligible budget*; catalog "Eligible budget", "Day under budget", "Period close", "Clean sweep", `full-house`.

A budget is eligible only while "its current period started on a calendar boundary". A reset starts a new period that did not start on a boundary, so the reset budget leaves the denominator for the rest of the calendar month. Ending a budget (`endedAt`) does the same.

**Scenario:** two budgets, A on track and B blown on day 10. Before: daily share 1/2 → 5 XP/day, period close 1/2 → 50 XP. Reset B (or end it): daily share 1/1 → 10 XP/day, period close 1/1 → 100 XP. If B was ended a day before the boundary, `full-house` and clean-sweep also become easier, because only the survivors are counted. The catalog says eligibility "removes reset farming", but it actually creates a reward for resetting. That contradicts CAP-8 ("Resets ... earn nothing").

**Fix:** in `terms.dart`, define eligibility per *calendar period*, not per current period. A budget whose period started on calendar boundary B₀ stays in the denominator for every day until the next boundary B₁. If it is reset or ended before B₁, it counts as *not under budget* for the remaining days and *not survived* at B₁. Then rewrite the catalog's Eligible-budget paragraph to match. Add a unit test: resetting a blown budget never increases XP.

### F2 (high): back-dated credits (and edits to closed periods) unlock sticky awards

**Where:** AD-8 terms (survived period, day under budget use `occurredAt`); catalog awards; CAP-8 "back-dating ... earn nothing".

Only *day logged* is protected by `createdAt`. A user can add a credit (a refund heals HP, per AD-5) back-dated into a closed period that ended with HP < 0. That flips the period to survived, which re-derives `periodStreak` and period-close XP and can satisfy `survivor`, `period-streak-*`, `comeback`, `untouched` or `full-house`. The evaluator unlocks the award permanently. When the user deletes the fake credit, XP falls back but the award stays (sticky by design). Changing `periodStartDay` (CAP-11 re-derives history) can be cycled the same way to fish for boundary alignments that unlock awards.

**Fix:** pick one of these and state it in AD-8.
- (a) For game outcomes of a *closed* period, ignore credits whose `createdAt` > `period.end + grace` (for example 3 days). Debits still always count, so corrections that hurt are honoured.
- (b) AwardEvaluator unlocks period-based awards only from periods whose close is newer than both the transaction's `createdAt` and the last `periodStartDay` change (persist `periodStartDayChangedAt` in `AppSettings`).

Either way, add "back-dated credit cannot unlock an award" to the AD-8 tests. If the product accepts the hole, change CAP-8's wording instead of leaving the contradiction.

### F3 (medium): `first-sms` is not computable under AD-8's input rule; transaction origin is unspecified

**Where:** AD-8 *Inputs* ("Rules read only `hpRatio`, counts and dates"); catalog `first-sms`; AD-9 importing.

`first-sms` needs to know whether a counted transaction came from the inbox or a paste. Nothing in the spine names that attribute. A rule author has to infer it from `sourceHash != null`, but the spine never says manual entries have a null `sourceHash`, and the paste and inbox hashes can't be told apart. The AD-8 input clause also does not let rules read transaction attributes beyond counts and dates. Two implementers could reasonably diverge: one adds an `origin` column, another uses `sourceHash`, a third uses `rawBody != null`.

**Fix:** add `origin: manual | sms | paste` to `Transaction`. It is a persisted fact, set at insert and immutable. Add it to the Consistency Conventions entity line, and state in AD-9 that manual entries have `sourceHash = null`. In AD-8 *Inputs*, widen the clause to "hpRatio, counts, dates and non-money transaction attributes (`origin`, `status`, `direction`, `categoryId`)". Define `isImported(t)` in `terms.dart`.

### F4 (medium): new or trivial budgets raise the share; the catalog's "cannot raise XP" claim is false

**Where:** catalog "XP scales with the share ... adding budgets cannot raise XP"; `full-house`; CAP-8 "creating new budgets ... earn nothing".

Eligibility only delays a new budget by one partial period. After that, a budget on an unused category (or one with a huge limit) always survives and is always under budget, so it lifts the share. Three such budgets give `full-house`. One gives a 50 XP clean sweep alongside one real budget. Each reaches `untouched` (hpRatio 1.0) for free.

**Fix:** in `terms.dart`, add a *contested* condition to eligibility, for example "≥ 1 counted debit in the budget's category during the period". Optionally require `untouched` and `full-house` to use only contested budgets. Then correct the catalog sentence to "adding budgets cannot raise XP *without spending against them*". A budget with a giant limit can't be fully stopped by ratio-only rules. Record that as an accepted product limit in the catalog.

### F5 (medium): AD-9 normalisation is still implemented twice, and the `-P` drop has no owner

**Where:** AD-9 *Normalisation*.

"Kotlin receives the already-normalised list and applies the same normalisation" means the TRAI prefix/suffix logic lives in two languages, which is the divergence AD-9's Prevents line names. "A scan drops headers ending in `-P`" does not say whether Kotlin or `SmsImportNotifier` drops them. If Kotlin normalises `VM-HDFCBK-P` to `HDFCBK`, it matches and is returned, and Dart then sees only the raw address.

**Fix:** have Kotlin filter only by a cheap, loose rule: return any address whose uppercase form *contains* a requested header. Do all exact normalisation and the `-P` drop in Dart (`normalizeSender` returns `null` for `-P`, and the scan discards nulls). If Kotlin must keep exact matching, put `-P` cases into the shared test vector and state that Kotlin drops them too.

### F6 (medium): Deferred "Bank format rows" leaves v1 bank scope and the row schema open

**Where:** Deferred row 1; AD-9 *Bank registry*; spec Constraints and Assumptions ("every Indian bank" = all RBI scheduled commercial banks plus RRB/co-op via generic patterns).

1. The coverage test defines what *covered* means. It does not define which banks v1 must register, and the spec makes that a v1 commitment. RRB and co-op banks covered "through generic patterns ... whatever samples exist" cannot satisfy the "debit + credit fixture per registered bank" rule. Implementers will either leave them out of the registry (so no seeded SenderRules) or add them and break CI.
2. The schema of the "optional format rows" and of the fixture YAML is undefined. With banks to be "added in any order", the first person to add a bank defines the schema, and parallel bank work diverges.

**Fix:**
- Move the row and fixture schema out of Deferred and into AD-9: format-row fields (sender pattern, regex/anchors, amount group, direction keyword, priority) and fixture fields (`sender`, `body`, `amountMinor`, `currency`, `direction`, optional `categorySlug`).
- Add `coverage: verified | generic` to registry entries. Fixtures are mandatory for `verified`. `generic` banks still seed SenderRules and fall back to generic patterns.
- Name the source list used for the v1 registry (RBI scheduled-bank list as of a date).
- Keep only "adding more verified fixtures" in Deferred.

### F7 (low): stale references

- Structural Seed flowchart, line 247: `hud[ui: XP / level / character]`. The spec non-goal says no character or avatar. Change it to `ui: XP / level / awards`.
- AD-2 widget exception, the Data shell row (`widget bridge`) and `data/widget/` in the tree: the spec makes the widget a v1 non-goal. Keeping the AD-2 exception is harmless and useful for later. Mark the Data-shell `WidgetBridge` and `data/widget/` as "post-v1, not created in v1" so nobody scaffolds them.
- AD-13 Prevents line ("switching between F-Droid and Play") is acceptable as forward-looking. No `play` flavor references remain in v1 rules.

### F8 (low): AD-8 says "the catalog tunes only thresholds", but the catalog defines formulas

The catalog defines `share`, the floor rounding, clean-sweep's "≥ 2" rule and the meaning of `comeback` ("the period right after") and `untouched`. Those are semantics, not thresholds. **Fix:** move `share(d)` and `share(boundary)` into `terms.dart`, and reword AD-8 to say the catalog may compose terms.dart terms with thresholds but may not introduce new terms.

### F9 (low): small gaps a story writer will hit

- **`day logged` and review items:** the snapshot holds only counted transactions, so a day logged is a day on which a *counted* transaction was created. Say so explicitly. Note that approving a review item later back-fills its import date, and that auto-imports on resume make `logStreak` passive. Either accept this in the catalog or base day logged on `origin = manual | paste` plus approvals.
- **`createdAt` must be immutable** and set only by `TransactionRepository`. Edits never touch it. State this in AD-8 or the conventions.
- **"day under budget"** is phrased over `netSpend` and `maxHp` (Money). Phrase it as a spent-ratio so it stays inside the ratio-only rule.
- **Approve status:** say whether approving a review item sets `status = manual` or `auto`. Both are counted, but this matters for the `origin` and `first-sms` semantics.
- **`first-budget`** needs the snapshot to include ended budgets. Say "all budgets, including ended" in AD-8 *Inputs*.

## Checklist summary

| Check | Result |
| --- | --- |
| Real divergence points fixed, none missed | Mostly. Missed: origin attribute (F3), row/fixture schema (F6), Kotlin/Dart `-P` ownership (F5) |
| Every AD Rule enforceable and prevents its divergence | AD-9 normalisation only partly (F5). AD-8 anti-farming is not achieved (F1, F2, F4). AD-1/3/10/12/13 are enforceable via tests or CI |
| Nothing under Deferred lets units diverge | Bank format rows: format-row and fixture schema plus v1 bank scope (F6). Other rows are fine |
| CAP-1..CAP-11 covered without contradiction | All covered. CAP-8 anti-farming claims contradicted by catalog mechanics (F1, F2, F4) |
| Constraints and non-goals | Covered (no network + CI, fdroid/GitHub only, INR, device encryption, ledger SoT, Money, ratio-only, GPLv3, l10n). Widget scaffolding is a leftover (F7) |
| Catalog consistent with AD-7/AD-8 | Arithmetic checks out (level table, 750 XP/month, ~6 months to L10, ~2 years to L20). `first-sms` is not computable as specified (F3). Catalog defines terms beyond thresholds (F8) |
| Stale references | "character" in flowchart; widget scaffolding (F7) |
