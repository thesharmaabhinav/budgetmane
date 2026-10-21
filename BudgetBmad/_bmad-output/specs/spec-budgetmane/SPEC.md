---
id: SPEC-budgetmane
companions:
  - ../../planning-artifacts/architecture/architecture-BudgetMane-2026-10-15/ARCHITECTURE-SPINE.md
  - game-catalog.md
sources: []
---

> **Canonical contract.** This SPEC and the files in `companions:` are the complete, preservation-validated contract for what to build, test, and validate. Source documents listed in frontmatter are for traceability — consult them only if you need narrative rationale or prose color this contract intentionally omits.

# BudgetMane

## Why

A vision to realize: one offline Android app that combines Kharcha's ledger, bank-SMS import, budgets and insights with GymMane's gamified UX. Budgets become health bars, and staying on budget earns XP, levels, streaks and awards. Spending data never leaves the device. The architecture spine (companion) holds every binding rule for how this is built. Where this kernel and the spine overlap, the spine's AD rules decide the exact semantics.

## Capabilities

- **CAP-1**
  - **intent:** The user can add, edit and delete debit or credit transactions with a category, merchant, amount in any currency, and an optional user-entered converted amount.
  - **success:** A valid entry updates the health bar of the matching-currency budget immediately. An entry with amount ≤ 0, no merchant or an invalid currency is rejected with a localized message.
- **CAP-2**
  - **intent:** On builds with SMS capture, the user can import transactions from the bank SMS of any Indian bank as they arrive, captured from the default SMS app's notifications for chosen senders. The app never reads the SMS inbox. High-confidence parses are added automatically, and the rest wait for review.
  - **success:** Default sender rules are seeded for every covered bank. For a fixture set of real debit and credit SMS per covered bank, each message parses to the correct amount and direction. Capture starts when the user turns on notification access, and matching notifications still on screen at that moment are imported. Messages captured while the app is closed are imported on the next resume; while the app is open they land within seconds. Parses at confidence ≥ 0.9 land as counted only when auto-add is on, and all others land in review. Capturing the same message again creates no duplicate, and a deleted import never reappears. Older messages are imported by paste (CAP-3).
- **CAP-3**
  - **intent:** On every build, the user can paste an SMS text to create a transaction.
  - **success:** A pasted SMS always lands in review, dated at paste time (editable). Pasting the same text from the same sender twice creates one row.
- **CAP-4**
  - **intent:** The user can approve, edit or ignore parsed SMS transactions in a review queue.
  - **success:** Transactions in review or ignored change no HP, total, insight, XP or streak. Approving one changes them on the next render.
- **CAP-5**
  - **intent:** The user can organise spending into categories.
  - **success:** Kharcha's eight categories are seeded with stable slugs. The user can add, rename and archive categories. A referenced category cannot be hard-deleted. A parsed SMS with an unknown or archived category lands in `transfers`.
- **CAP-6**
  - **intent:** The user can give a category a budget in one currency and see it as a health bar for the current period.
  - **success:** HP = limit − net counted spend in the period, and it can go negative. A changed limit applies from now on, and past periods keep their old limit. A manual reset starts a new period immediately (no back-dating). Ending a budget removes the bar but keeps its history and earned XP. A category has at most one active budget.
- **CAP-7**
  - **intent:** The user can opt a budget into penalty carry, so overspending shrinks next period's bar.
  - **success:** With carry on, next period's max HP = limit − last period's debt, floored at 0. A surplus never adds HP. A reset clears the carried penalty. Correcting a past transaction updates the carried amount.
- **CAP-8**
  - **intent:** The user earns XP, levels, period streaks, logging streaks and awards for staying on budget and logging consistently, with a celebration and a "new" badge for each unlock.
  - **success:** XP sources, the level curve and awards match `game-catalog.md`. Editing or deleting a transaction recomputes XP and level, which may drop. Resets, back-dating, creating new budgets and add-then-delete earn nothing. An unlocked award stays unlocked and is celebrated once.
- **CAP-9**
  - **intent:** The user can see spending totals and insights, plus one overall health figure.
  - **success:** Debits and credits are shown separately, per currency, for week (Monday start), budget period and calendar year. Currencies are never summed together. Overall health = mean health ratio of active budgets.
- **CAP-10**
  - **intent:** The user can export all data to one file and restore it on any device.
  - **success:** Export writes a single zip that can be shared or saved. Restoring it on a fresh install reproduces identical bars, XP, streaks and awards. A backup from a newer schema is refused. Restore replaces all data and never merges.
- **CAP-11**
  - **intent:** The user completes onboarding and can set period start day, default currency, auto-add, SMS capture and theme.
  - **success:** Changing the period start day (1–31, clamped to month length) re-derives every bar and game stat from history. New entries default to the default currency.

## Constraints

- No network, ever. Release builds declare no `INTERNET` permission, and there are no FX lookups, telemetry or runtime-fetched assets. CI enforces this.
- Android only, built with Flutter. v1 is distributed only through F-Droid (reproducible builds) and GitHub Releases APKs, both with SMS capture through notification access. No build declares READ_SMS or any other SMS permission. Paste SMS works in every build.
- India is the primary market. The parser targets Indian bank SMS formats, and the default currency is INR.
- The database relies on Android device encryption at rest. There is no app-level database encryption.
- The ledger is the single source of truth. HP, max HP, carry, totals, XP, level and streaks are always derived and never persisted.
- Money is integer minor units plus an ISO-4217 code, and amounts in different currencies are never combined. A foreign transaction counts toward a budget only through its user-entered converted amount.
- Game rules read only health ratios, counts and dates, never absolute money, so balance does not depend on currency.
- GPLv3. GymMane art (CC BY-SA 4.0) and Kharcha code (MIT) are attributed in `CREDITS.md`.
- All user-facing text goes through localization. English ships at launch.

## Non-goals

- Cloud sync, accounts, multiple devices, or any online service, including FX rate lookups.
- Recurring transactions, account transfers, or an accounts entity.
- Encrypted backup, or merging a backup into existing data.
- Home-screen widget and budget alert notifications in v1.
- Languages other than English at launch.
- iOS.
- Google Play distribution in v1.
- A character or avatar tied to HP.
- Usage or engagement metrics as a success measure (nothing is measured on-device or remotely).

## Success signal

- On a fresh `fdroid` release install with no network or SMS permission, a user turns on SMS capture, sees new bank SMS land automatically or in review, pastes an older one, and sets a budget. The health bar drops by exactly the counted spend. Deleting one transaction restores the HP and XP. A backup restored on a second device shows identical bars, XP, streaks and awards.

## Assumptions

- The Why is inferred as a vision of merging Kharcha and GymMane. The source states scope, not motivation.
- Single user and single device, with no login.
- The home widget and alert notifications are out of v1. The spine lists them as optional and deferred.
- iOS is out of scope. The spine targets Android only, and SMS capture is Android-specific.
- "Every Indian bank" means all RBI scheduled commercial banks (public sector, private sector, small finance, payments, and foreign banks with Indian retail), plus regional rural and cooperative banks through generic patterns, verified against whatever samples exist for them.
- Bank SMS are captured from the notification the default SMS app posts. A message that posts no notification (conversation open, notifications blocked, listener unbound by the OEM) is missed and can be pasted.
- The game catalog (`game-catalog.md`) was authored here at your request. Its numbers are a first tuning pass.

## Open Questions

- Who supplies the per-bank sample SMS fixture set (debit and credit for each bank) that CAP-2 is tested against?
- The backup is unencrypted financial data that can be shared. Should export show an in-app warning?
