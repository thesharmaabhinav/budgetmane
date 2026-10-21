---
name: BudgetMane
status: final
created: 2026-10-15
updated: 2026-10-15
sources:
  - ../../../specs/spec-budgetmane/SPEC.md
  - ../../../specs/spec-budgetmane/game-catalog.md
  - ../../architecture/architecture-BudgetMane-2026-10-15/ARCHITECTURE-SPINE.md
  - ../../epics.md
---

# BudgetMane: Experience Spine

## Foundation

BudgetMane is a single-surface Android phone app (minSdk 24, targetSdk 36), built in Flutter on the SDK Material library with a GymMane-derived theme. `DESIGN.md` is the visual identity reference, and this document defines the experience. The app is consumer-facing, single-user and offline: there are no accounts, no network and no notifications in v1. The theme follows the system by default, and dark, AMOLED and light are available in settings.

Where this document and the SPEC or architecture spine overlap on a rule (counted, HP, XP, periods), the spine decides. This document only says how those rules are shown and touched.

## Information Architecture

The bottom navigation is GymMane's floating glass pill with five tabs: **Home · Budgets · Inbox · Insights · You**. Sheets stack at most one level deep over a tab.

| Surface | Reached from | Purpose | Capabilities |
| --- | --- | --- | --- |
| Onboarding | First launch | Set period start day, default currency, SMS capture (notification access, restricted-settings help, or paste fallback), auto-add and theme. Bank SMS still on screen are imported straight away; there is no history import. The first screen also offers "Restore a backup", which skips setup. | CAP-11, CAP-2, CAP-10 |
| Home | Home tab; app open | Top to bottom: a header with the level badge, XP bar and day streak; the health card (overall health % in its header, colored by band, then the active health bars); a review prompt card ("3 messages need a look. Review ›") when the queue isn't empty; this period's debit and credit totals per currency; recent transactions with "See all". A FAB adds a transaction. | CAP-6, 8, 9 |
| Transaction sheet | Home FAB; tapping any transaction row | Add, edit or delete a transaction, including the converted amount; shows the raw SMS for imported rows | CAP-1 |
| All transactions | Home "See all"; Insights category drill-down | Full ledger with a status filter (counted / review / ignored) and search by merchant | CAP-1 |
| Budgets | Budgets tab | Every active budget as a card, and "New budget" | CAP-6 |
| Budget detail | Budget card tap | HP in `money-hero`, period dates, streak, the carried amount when carry applies, the carry toggle, and past periods (limit, spend, survived or not). "Edit limit" is in the app bar, and Reset and End budget are buttons at the bottom. | CAP-6, 7, 8 |
| Budget sheet | "New budget"; Edit limit | Category (categories without an active budget only), currency (locked after creation), limit and carry | CAP-6, 7 |
| Inbox | Inbox tab (badge = review count) | The review queue. "Paste SMS" is the secondary button in the app bar, and pull-to-refresh imports captured SMS. | CAP-2, 3, 4 |
| Paste SMS sheet | Inbox "Paste SMS"; onboarding fallback | Sender and message fields, prefilled from the clipboard when it holds text | CAP-3 |
| Insights | Insights tab | A Week / Month / Year switch showing debits and credits per currency, a category breakdown and overall health | CAP-9 |
| You | You tab | Level, total XP, log streak, the awards shelf, and links to Categories, Senders, Settings, Backup and About | CAP-8, 5, 10, 11 |
| Awards | You → shelf | Every award (locked and unlocked) with its condition and unlock date | CAP-8 |
| Categories | You | Add, rename and archive categories | CAP-5 |
| Senders | You | Seeded and user-added SMS senders, with add and remove; a new sender is captured from then on | CAP-2 |
| Settings | You | Period start day, default currency, auto-add, SMS capture, theme | CAP-11 |
| Backup | You | Export (share or save a zip) and restore (pick a zip, then confirm replace-all) | CAP-10 |
| About | You | Version, GPLv3 license, and credits for GymMane art and Kharcha code | — |
| Award celebration | Overlay on any tab | A full-screen medal moment for each unseen unlock, queued | CAP-8 |

"Month" in Insights means the budget period (AD-5), and its subtitle shows the real dates, for example "15 Oct – 14 Nov".

→ Mocked surfaces: [Home](mockups/key-home.html), [Budget detail](mockups/key-budget-detail.html), [Inbox](mockups/key-inbox.html), and the [damage animation](mockups/hp-damage-animation.html). Every other surface is built from this document's tables alone. If a mock and this document disagree, this document wins. Mockups predating 2026-10-21 show "Read new SMS"; that action no longer exists.

## Voice and Tone

These rules cover microcopy. Brand posture lives in `DESIGN.md`. The voice is a friendly coach: game words for game things, plain words for money. All copy goes through gen-l10n, in English at launch.

| Do | Don't |
| --- | --- |
| "Food took ₹450 damage." | "Transaction successfully added!" |
| "₹1,200 in debt. Next month starts ₹1,200 smaller." (carry on) | "You failed your budget." |
| "3 messages need a look." | "Pending items: 3" |
| "Needs a rate to count toward your INR budget." | "Currency mismatch error." |
| "Ignored. It won't come back." | "Deleted." (for an imported row) |
| "Restoring replaces everything on this phone." | "Are you sure?" |
| Game words: HP, XP, level, streak, award, survived | Moralizing words: bad, wasteful, guilty |

## Component Patterns

These are behavioral rules. Visual specs live in `DESIGN.md` Components.

| Component | Behavioral rules |
| --- | --- |
| Health bar | Shows only what the shared `hp`, `maxHp` and `hpRatio` return. It animates from the previous value on every ledger change, including changes that arrive from captured SMS. Tapping it opens Budget detail. Review and ignored rows never move it. **Every decrease plays the damage animation** (see below). An increase, such as a credit or a deleted debit, plays a plain 600ms ease-out fill with no number or shake. |
| Damage animation | Plays on every HP decrease. See [Damage animation](#damage-animation) below. |
| XP bar / level badge | It is always visible in the Home header and on You. XP gained animates the bar. Crossing a level plays a level-up pulse, and when a `level-*` award unlocks, the award celebration follows. XP can drop after a correction, in which case the bar animates down with no fanfare and no message. |
| Transaction sheet | The fields are direction (Debit / Credit toggle, Debit by default), amount, currency (the default currency is preselected), merchant, category and date. When the currency differs from the default, a "Converted amount" row appears with an "Enter rate / Enter charged amount" switch. Validation runs on Save, showing inline localized messages for amount ≤ 0, no merchant or an invalid currency. Delete on a manual row removes it, with Undo in a snackbar. Delete on an imported row sets it to ignored, and the snackbar copy says it won't return. |
| Review card | Approve sets the row to counted, and its bar and XP update on the next render. Edit opens the Transaction sheet, and Save there also approves. Ignore removes the card and shows a snackbar with Undo. Ignored rows stay findable under All transactions → Ignored. |
| Budget actions | **Edit limit** confirms with "Applies from now on. Past months keep their old limit." **Reset** confirms with "Starts a fresh bar now. Earns no XP and breaks this budget's streak." **End** confirms with "Removes the bar. History and XP stay." Resets cannot be back-dated, and the UI never offers a date for them. |
| Carry toggle | It shows its consequence inline: "Overspending shrinks next month's bar." When carry is shrinking the current bar, Budget detail explains it: "₹1,200 carried from September." |
| Insights chart | The category breakdown is a horizontal bar chart, not a pie, because there are eight or more categories. Each bar is labeled directly with the category name and amount, so there is no detached legend. Debits and credits are shown as separate charts, and each currency gets its own chart. The same data is available as a list for TalkBack, and the chart carries a one-line summary ("Food is your biggest spend this month, ₹4,850"). With no data, the chart is replaced by the empty state instead of drawing empty axes. |
| Award shelf | Locked awards show their condition. Unlocked ones show their date. Opening the shelf marks every visible "NEW" badge as seen. |
| Backup | Export opens a choice of Share or Save to device, then a snackbar with the file name. Restore picks a file, then shows a blocking confirmation with replace-all copy, then a full-screen "Restoring…" state, then Home. A backup from a newer version is refused with "This backup is from a newer BudgetMane. Update the app first." Before Export, a one-line notice is always shown on the Backup screen: "Backups aren't encrypted. Anyone with the file can read your spending." It isn't a dialog, so it never blocks the export. |

### Damage animation

The "full hit": demo at [mockups/hp-damage-animation.html](mockups/hp-damage-animation.html).

- **Triggers:** any drop in a visible bar's HP. That includes a counted debit landing (manual entry, auto-added SMS, or Approve), a debit edited upward, a credit deleted or reduced, and a transaction recategorized into this budget.
- **Each hit:**
  - The fill snaps to the new HP (120ms) while the HP label rolls to the new number.
  - A pale `hp-trail` segment holds the old width for 300ms, then drains over 600ms ease-out.
  - A floating damage number ("−₹1,800", in `debit`, tabular figures) rises and fades over about 1.2s.
  - The bar flashes `hp-debt` at 35% for 200ms, and the card shakes horizontally for 220ms (5px, decaying).
  - A medium haptic fires, or a heavy one when HP crosses below 0.
  - The bar changes band only after the trail finishes.
- **Combo:** several hits on the same bar in one render (for example, a resume imports four captured Food debits) play as separate hits 250ms apart, each with its own number and haptic. The trail drains once after the last hit. After 5 hits, the remainder is combined into the 5th hit's number.
- **Several bars:** bars take their hits one after another, top to bottom, 400ms apart. A hit on one bar, with all its parts, counts as one animating element.
- **Visibility:** a hit on a bar that is off-screen plays when the bar scrolls into view, within the same app session. On a cold start, bars render at their current value without animating, because the previous HP is held in memory only (AD-2).
- **Limit or carry changes** that shrink the bar without spending play only the trail drain, with no number, flash, shake or haptic.
- **Interruptible:** a new hit mid-animation retargets from the current position, and input is never blocked.

## State Patterns

| State | Surface | Treatment |
| --- | --- | --- |
| No budgets | Home, Budgets | Home's hero area shows "Give a category a health bar." with a "New budget" button. Totals and recent transactions still show. |
| No transactions | Home, Insights | "Nothing logged yet. Add one, or let your bank SMS land here." with Add, plus "Turn on SMS capture" when capture is off. |
| Review queue empty | Inbox | "All clear." with Paste SMS still available. |
| Import in progress | Inbox, Home | A linear progress bar under the app bar, shown only past 300ms. Bars animate as rows land. |
| SMS capture off or unavailable | Inbox, Settings | A card that offers Paste SMS. When off, it adds "Turn on SMS capture", which opens notification access. |
| SMS capture restricted (Android 13+, after one visit to Settings left it off) | Onboarding, Inbox, Settings | Step-by-step "Allow restricted settings" guidance with an "Open app settings" button. Paste is offered as the fallback, and the user is never blocked. |
| Debt HP | Budget card, detail | The bar is rendered as debt (see DESIGN.md), the label reads "−₹X debt", and the streak flame goes out at period close. |
| Needs rate | Transaction row, Budget detail | A review-colored "Needs rate" chip. Budget detail lists rows that need a rate as "Not counted yet". |
| Max HP is 0 from carry | Budget card | An empty bar with "Carried debt covers this whole month." |
| Period boundary passes while the app is open | Home | Bars re-render to the new period. Period-close XP and any unlocks then play through the celebration queue. |
| Validation error | Transaction, Budget sheets | Inline under the field. The sheet stays open. |
| Restore in progress | Full screen | Non-dismissible, with no navigation, until it completes. |

## Interaction Primitives

- **Tap** acts, and a **sheet** edits. Swipe on a transaction row reveals Delete or Ignore, and swipe on a review card reveals Approve or Ignore. A swipe never completes an action on release; it only reveals labeled buttons. Every swipe action also has a visible control: the sheet's Delete button, or the card's Approve / Edit / Ignore buttons. The first swipeable list a user sees shows a one-time hint.
- **Pull to refresh** on Home and Inbox imports any captured SMS, showing "Nothing new" when there are none.
- **Haptics:** a light tick on Approve, a medium tick on every damage hit (one per combo hit), and a heavy tick on a hit that takes HP below 0 and on an award unlock (GymMane pattern). The damage hit's tick replaces a separate band-change tick.
- **Celebration queue:** unseen unlocks play one at a time as full-screen overlays, inherited from GymMane: the first starts 4s after it is triggered, then they play about 6s apart, and each is dismissible by tap. They never interrupt an open sheet; they wait for it to close.
- **Motion tokens:**

  | Motion | Duration and curve |
  | --- | --- |
  | Press feedback | 100ms |
  | Sheet enter / exit | 300ms decelerate / 200ms accelerate (exits are faster than entries) |
  | HP fill (increase) | 600ms ease-out |
  | HP damage (decrease) | See [Damage animation](#damage-animation) |
  | XP fill | 400ms |
  | Level-up pulse | 900ms (GymMane) |

  At most two elements animate at once on any screen (a damage hit, with all its parts, counts as one). Every animation is interruptible: a new ledger change retargets the bar from its current position, and input is never blocked while something animates.
- **Feedback:** every tap shows a Material ripple within 100ms. Save is disabled while its work runs.
- **Snackbars:** they stay up for 4s. One carrying Undo stays 8s, and does not auto-dismiss while TalkBack is on.
- **Banned:** notifications (out of v1), network calls, anything that sums across currencies, and back-dated resets.

## Accessibility Floor

These are behavioral requirements. Visual contrast lives in `DESIGN.md`.

- **TalkBack labels.** A health bar reads "Food budget, ₹3,200 of ₹8,000 left, 40 percent, low", and in debt "₹1,200 in debt". Transaction rows read direction in words ("spent ₹450 at Swiggy"), never only by color. Review rows announce "needs review".
- **Live announcements:**
  - A health bar announces its new value only after a change the user made (approve, edit or add); changes from captured SMS stay silent.
  - A non-empty import result is announced once, as a full sentence ("4 added, 2 to review").
  - The Inbox badge reads "Inbox, 3 messages need review", never a bare number.
  - An award celebration announces "Award unlocked: Survivor" and moves focus to its dismiss button. When dismissed, focus returns to where it was.
- **Semantics:** custom widgets (health bar, XP bar, medal, nav pill) are wrapped in `Semantics` with a label, value and role, and no `GestureDetector` exists without semantics.
- **Color is never the only signal.** Debit and credit carry a −/+ sign, health bands carry a text label in detail views, and review rows carry a chip with text.
- **Font scale:** text scales through `MediaQuery.textScalerOf` (non-linear scaling). Layouts hold up at 200% Android font scale, and health-bar labels wrap below the bar instead of truncating.
- **Reduce motion:** when the system "Remove animations" setting is on, bars jump to their new value. A damage hit shows its "−₹" number statically for 1.5s, with no trail, flash, shake or combo spacing (combined hits show one total), but the haptic still fires. Confetti is skipped and the medal appears static. The celebration still shows, but as a plain dialog.
- **Touch targets** are at least 48dp, including nav pill icons and review-card actions.
- **Focus order** follows reading order. A sheet traps focus while it is open.
- **Contrast:** every color pair was measured, and light-mode category colors were darkened to at least 3:1 (see DESIGN.md Colors). Category text never relies on them.

## Responsive & Platform

Portrait phone only in v1, with no tablet layout. The system back gesture closes sheets first, then pops to the tab root, then leaves the app from Home. Edge-to-edge drawing applies, with the nav pill above the gesture area. Export uses the Android share sheet or the file picker; restore uses the file picker.

## Inspiration & Anti-patterns

- **Lifted from GymMane:** the shell, glass nav, medals, the celebration queue, and the always-visible level.
- **Lifted from Kharcha:** the tab set, the review-queue-first import, debit and credit semantics, and the eight categories.
- **Rejected: a character or avatar tied to HP** (a SPEC non-goal). The bar is the character.
- **Rejected: combined net worth or cross-currency totals** (AD-4).
- **Rejected: shame language and red "over budget" alarms.** Debt is a game state ("in debt"), not a moral failure.

## Key Flows

### Flow 1: First run (Riya, 27, Pune, salary lands in HDFC, Swiggy habit)

1. Riya installs the F-Droid build and opens it. Onboarding greets her.
2. She keeps period start day 1 and INR, and turns auto-add on.
3. She turns on SMS capture in notification access. On a sideloaded APK running Android 13+, she follows the restricted-settings steps first.
4. Two bank SMS still on screen land: "2 added". The rest of her spending arrives as new SMS come in.
5. Home loads with totals and a "Give a category a health bar" prompt.
6. She creates a Food budget of ₹8,000. The `first-budget` celebration plays.
7. **Climax:** the Food bar fills to ₹8,000 / ₹8,000 and is ready to take hits. The first real hit is Flow 2.

Failure path: she leaves notification access off, so onboarding offers Paste SMS and she finishes without import.

### Flow 2: Daily damage (Riya, 9 pm, after a Swiggy order)

1. The debit SMS was captured when it arrived, and it lands as she opens the app (or straight away if the app is already open).
2. Its confidence is ≥ 0.9 and auto-add is on, so the row is counted.
3. **Climax:** the Food bar on Home takes the hit in front of her. The card shakes, "−₹450" floats off the bar, the pale damage trail drains away, and the bar turns amber as it crosses into the low band. Day-logged XP then fills the XP bar.

### Flow 3: Review the uncertain ones (Riya, Sunday)

1. The Inbox badge shows 3. She opens Inbox.
2. She approves two cards. For the third, a UPI transfer to a friend, she edits the category to Transfers and saves.
3. **Climax:** "All clear." appears, and the bars and XP update.

### Flow 4: Month close (Riya, 1 Nov)

1. She opens the app on the first of the month.
2. Food closed with HP ≥ 0. Period-close XP is applied, and `survivor` unlocks.
3. **Climax:** the medal fills the screen with confetti. Back on Home, Food shows a fresh full bar and a streak flame showing 1.

Alternate path: Shopping closed in debt with carry on. The new Shopping bar starts smaller, and its detail reads "₹1,200 carried from October." The next month she survives it, and `comeback` unlocks.

### Flow 5: New phone (Riya, six months later)

1. On the old phone she goes to You → Backup → Export → Save to device.
2. She moves the zip to the new phone and installs the app.
3. On onboarding's first screen she chooses "Restore a backup", then confirms the replace-all.
4. **Climax:** Home shows level 8, the same bars, the same streaks and every medal. Nothing was lost, and nothing touched the internet.

## Open Questions

None block UX. The defaults Shiva accepted on 2026-10-15 are recorded in `.memlog.md`. Revisit two items after real use:
- whether the 0.4 health-band threshold feels right;
- whether a six-bar damage sequence (about 2.5s) feels too long after a big resume import.
