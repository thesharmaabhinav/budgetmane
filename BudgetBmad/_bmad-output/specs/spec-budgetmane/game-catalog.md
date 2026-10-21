# Game Catalog

Tuning content for CAP-8. The terms (window, eligible budget, survived period, day under budget, day logged, `periodStreak`, `logStreak`, `isImported`), `hpRatio`, the 3-day grace and the rule that every value is derived all come from the spine's AD-7 and AD-8. This file is the authority for sources, numbers and award ids. Award ids are stable and never reused.

## Eligible budget

A **window** runs from one calendar boundary to the next. A budget is **eligible** for a window when all three hold:
- it was active at the window's start;
- that period started on the boundary;
- it has at least one counted debit in the window.

It stays in the share's denominator for the whole window. A reset or end inside the window counts as "not under budget" for the remaining days and "not survived" at close. A new budget's partial first period, a reset, ending a failing budget, or adding an unused budget therefore never raises the share.

A closed period is judged only on transactions created within 3 days of its end. A back-dated credit added later cannot turn it into a survived period.

## XP sources

| Source | XP | Notes |
| --- | --- | --- |
| Day logged | 10 per local date | `createdAt`-based, so back-dating earns nothing. Deleting the last transaction created on a date removes that date's XP. |
| Day under budget | ⌊10 × share⌋ per local date | share = eligible budgets under budget on d ÷ eligible budgets on d. 0 when none are eligible. |
| Period close | ⌊100 × share⌋ per calendar boundary | share = eligible budgets that survived the closing window ÷ eligible budgets in it. Dated to the first day of the new window. |
| Clean sweep | 50 per calendar boundary | Only when ≥ 2 eligible budgets closed and all of them survived. Dated like period close. |

XP scales with the *share* of eligible budgets, never their count. The daily maximum is 20, plus up to 150 per boundary, or about 750 per month.

## Levels

Total XP needed to reach level n is `50 × n × (n − 1)`. Level 1 starts at 0 XP. There is no cap.

| Level | 2 | 3 | 5 | 10 | 20 | 30 |
| --- | --- | --- | --- | --- | --- | --- |
| Total XP | 100 | 300 | 1,000 | 4,500 | 19,000 | 43,500 |

At the maximum earning rate, a player reaches level 10 in about 6 months and level 20 in about 2 years.

## Awards

| id | Unlocks when |
| --- | --- |
| `first-log` | ≥ 1 counted transaction exists |
| `first-budget` | ≥ 1 budget exists (active or ended) |
| `first-sms` | ≥ 1 counted transaction with `isImported` (captured from a bank SMS notification or pasted) |
| `log-streak-7` | `logStreak` ≥ 7 |
| `log-streak-30` | `logStreak` ≥ 30 |
| `log-streak-100` | `logStreak` ≥ 100 |
| `log-streak-365` | `logStreak` ≥ 365 |
| `survivor` | ≥ 1 survived period |
| `period-streak-3` | any budget's `periodStreak` ≥ 3 |
| `period-streak-6` | any budget's `periodStreak` ≥ 6 |
| `period-streak-12` | any budget's `periodStreak` ≥ 12 |
| `untouched` | a survived period closed with `hpRatio` ≥ 0.5 |
| `comeback` | a budget survived the period right after one that closed with HP < 0 |
| `full-house` | ≥ 3 eligible budgets all survived the same calendar boundary |
| `level-5` | level ≥ 5 |
| `level-10` | level ≥ 10 |
| `level-20` | level ≥ 20 |
| `level-30` | level ≥ 30 |

Awards are sticky (AD-8). XP and level may drop after a ledger correction, but an unlocked `level-*` award stays unlocked.
