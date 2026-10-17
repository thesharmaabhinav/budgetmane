---
title: 'Story 1.3: Money and time domain core'
type: 'feature'
created: '2026-10-17'
status: 'done'
route: 'dispatch'
baseline_commit: '290a25eae060892173e687839bd9e802ee2b8abd'
review_loop_iteration: 0
context:
  - '{project-root}/_bmad-output/implementation-artifacts/epic-1-context.md'
---

<frozen-after-approval reason="human-owned intent — do not modify unless human renegotiates">

## Intent

**Problem:** Every later story needs one shared way to hold amounts and to cut time into week, period and year ranges. Without it, features will mix currencies, round with `double`s, or put month boundaries in different places.

**Approach:** Add pure Dart to `lib/domain/` (no new dependencies). It contains `Money` with a bundled ISO-4217 exponent table, a `convert` rule that uses exact decimals, an injectable `Clock` that also supplies the device's local UTC offset, local-time helpers, calendar-boundary rules, and `ranges.dart`. All of it throws typed `DomainError`s and is unit-tested with a fixed clock and simulated DST zones.

## Boundaries & Constraints

**Always:** Files go only under `lib/domain/{money,time,errors}/` and `test/`, with one public type per file. Imports stay within `dart:core`, `dart:math` and other `domain/` files. Errors live in `lib/domain/errors/model/`, so `ui/` may import them later (AD-1). Instants are `int` UTC epoch milliseconds, and ranges are half-open `[start, end)`. Arithmetic on `Money` is exact `int`/`BigInt` maths; overflow beyond 64 bits throws and never wraps.

**Never:** Use `double` anywhere in money code, or call `DateTime.now()`, `DateTime.toLocal()` or the `DateTime(...)` local constructors in `lib/domain/`. Local time comes only from `Clock.localOffsetAt`. Never add a `pubspec.yaml` dependency (`intl` is not allowed in `domain/`). Never touch `data/`, `state/`, `ui/`, l10n, `BudgetBmad/`, `.claude/`, `graphify-out/` or the workspace file.

## I/O & Edge-Case Matrix

| Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----------|--------------|---------------------------|----------------|
| Valid currency | `Money(45000, 'INR')` | constructed; `Iso4217.minorUnits('INR') == 2`, `JPY` 0, `KWD` 3 | N/A |
| Bad code | `'inr'`, `'XYZ'`, `''`, `'XAU'` (no minor unit) | rejected | `InvalidCurrencyError` |
| Same-currency maths | `+`, `-`, unary `-`, `compareTo`, `<` `<=` `>` `>=` | exact int result; value `==`/`hashCode` | N/A |
| Mixed currencies | INR + USD, or comparing them | rejected | `CurrencyMismatchError` |
| Overflow | `Money(maxInt64,'INR') + Money(1,'INR')`, `-Money(minInt64,…)` | rejected | `MoneyOverflowError` |
| Convert JPY→INR | ¥1000, `'0.5523'` | `Money(55230,'INR')` | N/A |
| Convert KWD→INR | 1.250 KWD (1250), `'272.15'` | `Money(34019,'INR')` (34018.75 rounds) | N/A |
| Half-even | $1.00 (100 USD) at `'83.125'`, then `'83.135'` | 8312, then 8314 paise | N/A |
| Bad rate | `'0'`, `'-1'`, `'abc'`, `'1,5'`, `' 2'`, `''` | rejected | `InvalidRateError` |
| Bad start day | `periodStartDay` 0 or 32 | rejected | `InvalidPeriodStartDayError` |
| Short month | d=31 in February 2027, then 2028 | boundary Feb 28, then Feb 29, at 00:00 local | N/A |
| DST gap at midnight | zone jumps 00:00→01:00 on a boundary date | boundary = that day's 01:00 local, the first valid instant | N/A |
| DST overlap at midnight | 00:00 local occurs twice | boundary = the earlier instant | N/A |

</frozen-after-approval>

## Code Map

- `test/architecture_test.dart` -- already enforces AD-1. `domain/` may import only the SDK (not `dart:io`, `dart:ui` or `dart:ffi`), `meta`, `collection`, `crypto` and other `domain/` files, and `model/` must not import `rules/` (checked at `domain/<area>/<kind>/`). Do not edit it; the new files must pass it.
- `lib/domain/.gitkeep` -- leave it in place (deletions are blocked).
- `analysis_options.yaml` -- uses `flutter_lints`; the new code must give zero issues.
- `../kharcha` -- TypeScript with integer paise only, so there is nothing to port and no `CREDITS.md` change.
- Downstream callers (do not build them now): 1.4/1.10 persist `Money` fields, 1.10 calls `convert`, 1.13 calls `ranges.dart`, and Epic 2 calls the boundary rules for periods.

## Tasks & Acceptance

**Execution:**
- [x] `lib/domain/errors/model/domain_error.dart` -- `abstract class DomainError implements Exception`. Next to it, one file per subclass: `invalid_currency_error.dart` (code), `currency_mismatch_error.dart` (both codes), `money_overflow_error.dart`, `invalid_rate_error.dart` (rate), `invalid_period_start_day_error.dart` (day). Each subclass has a debugging `toString`. Abstract rather than sealed, so later epics can add subclasses in their own files.
- [x] `lib/domain/money/model/iso4217.dart` -- `abstract final class Iso4217` with `static int? minorUnits(String code)` and `static bool isValid(String code)`. It is backed by a private const map of the active ISO-4217 List One codes that have a numeric minor unit; codes listed as N.A. (metals, funds, XXX, XTS, XDR) are left out. The exponents are 3 for BHD, IQD, JOD, KWD, LYD, OMR and TND; 4 for CLF and UYW; 0 for BIF, CLP, DJF, GNF, ISK, JPY, KMF, KRW, PYG, RWF, UGX, UYI, VND, VUV, XAF, XOF and XPF; and 2 for the rest.
- [x] `lib/domain/money/model/money.dart` -- `final class Money` with the fields `amountMinor` and `currency`. The constructor throws `InvalidCurrencyError`. It has the operators, equality and `toString` listed in the matrix, plus the getter `int get exponent`. Overflow is detected by sign checks.
- [x] `lib/domain/money/rules/convert.dart` -- `Money convert(Money from, String rate, String targetCurrency)`. The rate must match `^\d+(\.\d+)?$` and be > 0. The result is `from.amountMinor × R × 10^eT / (10^k × 10^eF)` computed with `BigInt`, where R/10^k is the rate, rounded half-even (correct for negative amounts too). A result outside int64 throws `MoneyOverflowError`. The rate means "1 major unit of `from` = rate major units of the target".
- [x] `lib/domain/time/model/clock.dart` -- `abstract interface class Clock { int nowUtcMs(); Duration localOffsetAt(int utcMs); }`.
- [x] `lib/domain/time/model/time_range.dart` -- `final class TimeRange(startUtcMs, endUtcMs)` with `contains`, value equality and `toString`.
- [x] `lib/domain/time/model/range_kind.dart` -- `enum RangeKind { week, period, year }`.
- [x] `lib/domain/time/rules/local_time.dart` -- converts an instant to local wall-clock fields: a `DateTime.utc` built from `utcMs + offset` and used only as a field carrier. `int localMidnightUtcMs(int y, int m, int d, Clock clock)` returns the UTC instant of local 00:00, or the first valid instant after it when 00:00 is skipped, and the earlier instant when it occurs twice (see Design Notes).
- [x] `lib/domain/time/rules/calendar_boundaries.dart` -- `int boundaryInMonth(int year, int month, int periodStartDay, Clock clock)` gives local midnight on `min(d, lastDay)`. `TimeRange periodContaining(int utcMs, int periodStartDay, Clock clock)` runs from the last boundary at or before the instant to the next one. Both throw `InvalidPeriodStartDayError` outside 1–31.
- [x] `lib/domain/time/rules/ranges.dart` -- `TimeRange rangeFor(RangeKind kind, int utcMs, {required int periodStartDay, required Clock clock})`. `week` runs from Monday 00:00 local to the next Monday, `period` delegates to the boundaries, and `year` runs from 1 January 00:00 local to the next 1 January.
- [x] `test/support/fixed_clock.dart` -- `FixedClock(nowUtcMs, {Duration Function(int)? offsetAt})` with a constant-offset default. It comes with zone helpers: a fixed +05:30 zone, a zone that springs forward 00:00→01:00 at a set instant (a gap at midnight), and one that falls back 01:00→00:00 (midnight occurs twice).
- [x] `test/domain/money/money_test.dart`, `test/domain/money/convert_test.dart`, `test/domain/time/calendar_boundaries_test.dart`, `test/domain/time/ranges_test.dart` -- cover every matrix row, plus `periodStartDay` 1, 15, 29, 30 and 31 (with February 2028 as the leap year), an instant just before and exactly at a boundary, a year range, and a week range that contains a DST change and one whose Monday has no local midnight.

**Acceptance Criteria:**
- Given the new files, when `flutter test` runs, then the architecture test still passes with domain files present and every new test passes.
- Given `lib/domain/`, when it is searched for `double`, `DateTime.now`, `toLocal` and `num`, then the money and time code contains none of them.
- Given `flutter analyze`, when it runs, then it reports no issues.

## Implementation Notes

- **Implemented inline.** No implementation subagent was dispatched, because the human had not confirmed subagent use. The three review layers ran as subagents.
- **ISO table:** 164 codes from the current List One, including fund codes that have a minor unit. ANG, CUC, HRK, SLL and ZWL are left out as withdrawn.
- **Rate strings:** `\d` in a Dart `RegExp` matches ASCII digits only, so Arabic-Indic digits are rejected (tested).
- **Verification check:** the `grep` in Verification replaces `git grep`, which skips untracked files. One doc comment was reworded so that "double" appears nowhere in `lib/domain/`.
- **`rangeFor`** checks `periodStartDay` for every kind (review #7).

## Spec Change Log

## Review Triage Log

| # | Layer | Finding | Verdict | Route | Evidence |
|---|---|---|---|---|---|
| 1 | verification-gap, blind | No `period` test where the local month differs from the UTC month | medium | patch | The one such input (`istMs(2027,3,1)`, d=31) gives the same range either way. Added 1 Nov 01:00 IST (31 Oct UTC) → November period. |
| 2 | verification-gap, blind | No week test that crosses a month or year end | medium | patch | Every week sat inside October, so the day rollover was never exercised. Added Thu 1 Oct 2026 → [28 Sep, 5 Oct) and Wed 30 Dec 2026 → [28 Dec, 4 Jan 2027). |
| 3 | verification-gap, blind | `convert` overflow below the int64 minimum is untested | low | patch | Only the `> max` side was hit. Added `minInt64` JPY→INR, plus cases that land exactly on ±int64. |
| 4 | verification-gap, blind | Exponent table only spot-checked | medium | patch | A typo in OMR or VND would pass. Added a table-driven test over every 0/3/4 code from the spec and a sample of 2s. |
| 5 | blind | `Money` lacks zero/abs/max/sum helpers | low | reject | Not in the intent; 1.13 and Epic 2 add the helpers they need inside `Money`. Adding them now is extra public surface. |
| 6 | blind | `RangeKind.period` is the calendar window, not the AD-6 budget period | low | patch | The epic AC defines `period` as boundary to boundary; budget clamping is Story 2.2. Direct correction: the doc comment now says so. |
| 7 | blind, edge | `rangeFor` checks `periodStartDay` only for `period` | low | patch | Week and year accepted 0 silently. Direct fix: check up front for every kind; tested over `RangeKind.values`. |
| 8 | blind, edge | `TimeRange` accepts start > end | low | reject | Only the range rules construct it, always start < end; a guard adds complexity for a case no caller reaches. |
| 9 | blind | ISO table lacks an as-of note and its fund codes contradict the spec | low | patch | The spec excludes only N.A. codes, so funds with a minor unit belong. Doc comment now names the kept funds, the withdrawn codes and the list date. |
| 10 | blind, edge | Rate string has no length cap | low | reject | Only a deliberately pasted rate with thousands of digits triggers it, and the cost is local to that call. A cap is a new guard; Story 1.10's input field can limit length. |
| 11 | blind | Same-currency `convert` accepts any rate | low | reject | Story 1.10 never converts into the default currency (it clears `converted`), so the case isn't reachable; rejecting it would add a branch. |
| 12 | blind | int64 limit constants are declared in three places | low | reject | They are private literals that can't drift in meaning; a shared file adds surface for no named harm. |
| 13 | blind | `localMidnightUtcMs` lacks direct tests (pre-midnight gap, two transitions) | low | patch | Added a test for a 23:30→00:30 gap (needs no code change). The two-transitions-within-a-day limit is documented and real zones don't hit it, so no guard was added. |
| 14 | edge | Timestamps beyond ±8.64e15 ms throw `RangeError` | low | reject | Stored timestamps are real epoch ms, far inside the range; a loud failure on corrupt data is acceptable. |
| 15 | edge | Years outside `DateTime` range throw `ArgumentError` | low | reject | Same as #14: unreachable from real instants. |
| 16 | edge | A whole skipped local day (Samoa 2011) gives two equal midnights | false | reject | For the skipped date the rule returns the first valid instant after it, which the spec requires. No range spans a single day, so no zero-length range comes out. |

## Design Notes

Device local time cannot be faked in a Dart test (Windows ignores `TZ`), so `Clock` also supplies the offset. In production that is `DateTime.fromMillisecondsSinceEpoch(ms).timeZoneOffset`, and tests inject simulated zones. `SystemClock` is not part of this story. The first provider that needs "now" (Story 1.10's date default, or 2.5's clock tick) adds it in `state/`, so `domain/` never calls `DateTime.now()`.

`localMidnightUtcMs`: let `wall` be the epoch ms of `DateTime.utc(y,m,d)`. Take `oA = offset(wall − 1 day)` and `oB = offset(wall + 1 day)`. The candidates are `wall − oA` and `wall − oB`; one is valid when `offset(t) == o`, and the earliest valid one wins. When neither is valid, the date has a gap: binary-search `[wall − oB, wall − oA]` for the first instant whose offset is `oB`. This assumes at most one transition within ±1 day.

## Verification

**Commands:**
- `flutter analyze` -- expected: "No issues found!"
- `flutter test` -- expected: all tests pass, including `architecture_test.dart`
- `grep -rnE "double|DateTime\.now|toLocal|\bnum\b" lib/domain` -- expected: no matches (`git grep` would skip untracked files)
