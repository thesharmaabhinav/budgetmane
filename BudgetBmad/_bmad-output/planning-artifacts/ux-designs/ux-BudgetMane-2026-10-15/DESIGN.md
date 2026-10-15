---
name: BudgetMane
description: Offline Android budget tracker where every budget is a health bar. GymMane's game shell wearing Kharcha's money semantics.
status: final
created: 2026-10-15
updated: 2026-10-15
sources:
  - ../../../specs/spec-budgetmane/SPEC.md
  - ../../../specs/spec-budgetmane/game-catalog.md
  - ../../architecture/architecture-BudgetMane-2026-10-15/ARCHITECTURE-SPINE.md
  - 'GymMane lib/theme/{app_colors,app_theme}.dart (palette, type, theme modes)'
  - 'Kharcha mobile/src/ui/theme.ts (debit / credit / review semantics, category colors)'
colors:
  # Surfaces and ink: GymMane light (base) / dark / amoled
  page-bg: '#FFFEFD'
  surface-base: '#F7F4F0'
  surface-raised: '#FFFFFF'
  surface-raised-2: '#ECE8E3'
  border: '#E0DBD5'
  nav-bg: '#F2FFFEFD'
  ink-primary: '#1A1713'
  ink-secondary: '#5F574F'
  ink-tertiary: '#8A8179'
  muted-fill: '#E9E4DE'
  page-bg-dark: '#0A0908'
  surface-base-dark: '#0A0A0A'
  surface-raised-dark: '#1C1C1C'
  surface-raised-2-dark: '#2B2B2B'
  border-dark: '#3E3E3E'
  nav-bg-dark: '#D90A0A0A'
  ink-primary-dark: '#FFFFFF'
  ink-secondary-dark: '#9A9A9A'
  ink-tertiary-dark: '#666666'
  muted-fill-dark: '#2A2A2A'
  page-bg-amoled: '#000000'
  surface-base-amoled: '#000000'
  surface-raised-amoled: '#111111'
  surface-raised-2-amoled: '#1E1E1E'
  border-amoled: '#2E2E2E'
  muted-fill-amoled: '#1A1A1A'
  # Brand: GymMane
  ember: '#1A1713'
  on-ember: '#FFFFFF'
  ember-dark: '#FFFFFF'
  on-ember-dark: '#0A0A0A'
  accent: '#9E4E27'
  accent-dark: '#D9A184'
  brass: '#8A6B41'
  brass-dark: '#B98F72'
  # Health (GymMane sage / warn / danger) drive the health bar
  # Bands: hpRatio >= 0.4 healthy, 0 <= ratio < 0.4 low, ratio < 0 debt
  hp-healthy: '#3D7A52'
  hp-healthy-dark: '#8FA377'
  hp-low: '#9A6A12'
  hp-low-dark: '#E0B15A'
  hp-debt: '#C0392B'
  hp-debt-dark: '#E5674C'
  hp-trail: '#E8C9A0'
  hp-trail-dark: '#F5E6C8'
  info: '#3268A0'
  info-dark: '#7FA8C9'
  # Money semantics: Kharcha
  debit: '#B5401B'
  debit-soft: '#FBE9E0'
  debit-dark: '#F38A63'
  debit-soft-dark: '#3D1D12'
  credit: '#1D5F8A'
  credit-soft: '#DCEBF3'
  credit-dark: '#7CC0E8'
  credit-soft-dark: '#14303F'
  review: '#8A5A00'
  review-soft: '#F6E2B8'
  review-dark: '#F0B453'
  review-soft-dark: '#3A2F1A'
  on-review: '#FFFFFF'
  on-review-dark: '#1A1713'
  # Categories: Kharcha seed hues. Dark values are Kharcha's originals; light values are the same hue darkened to >= 3:1 on every light surface.
  cat-food: '#E05C13'
  cat-groceries: '#57943F'
  cat-travel: '#2E8BCA'
  cat-bills: '#9674C7'
  cat-shopping: '#E34D88'
  cat-health: '#2C9486'
  cat-entertainment: '#A2811C'
  cat-transfers: '#8B8471'
  cat-food-dark: '#F08A52'
  cat-groceries-dark: '#84C06C'
  cat-travel-dark: '#6FB1DE'
  cat-bills-dark: '#B39AD6'
  cat-shopping-dark: '#EC86AE'
  cat-health-dark: '#5FCFC0'
  cat-entertainment-dark: '#E2C056'
  cat-transfers-dark: '#A9A495'
typography:
  display:
    fontFamily: Nunito
    fontSize: 34px
    fontWeight: 800
    lineHeight: 1.0
  title:
    fontFamily: Nunito
    fontSize: 22px
    fontWeight: 800
    lineHeight: 1.1
  headline:
    fontFamily: Nunito
    fontSize: 17px
    fontWeight: 700
    lineHeight: 1.15
  body:
    fontFamily: Nunito
    fontSize: 16px
    fontWeight: 400
    lineHeight: 1.45
  meta:
    fontFamily: Nunito
    fontSize: 13px
    fontWeight: 500
    lineHeight: 1.35
  label-caps:
    fontFamily: Nunito
    fontSize: 12px
    fontWeight: 700
    letterSpacing: 1.2px
  money-hero:
    fontFamily: Nunito
    fontSize: 28px
    fontWeight: 800
    note: 'Tabular figures (FontFeature.tabularFigures). Formatted by intl NumberFormat.currency.'
  money-row:
    fontFamily: Nunito
    fontSize: 16px
    fontWeight: 700
    note: 'Tabular figures.'
  nav-label:
    fontFamily: Nunito
    fontSize: 12px
    fontWeight: 700
rounded:
  xs: 3px
  sm: 12px
  md: 16px
  lg: 20px
  xl: 28px
  full: 9999px
spacing:
  '1': 4px
  '2': 8px
  '3': 12px
  '4': 16px
  '5': 20px
  '6': 24px
  '7': 32px
  margin-mobile: 20px
  nav-clearance: 96px
  fab-clearance: 168px
  touch-min: 48px
components:
  health-bar:
    track: '{colors.muted-fill}'
    fill-healthy: '{colors.hp-healthy}'
    fill-low: '{colors.hp-low}'
    fill-debt: '{colors.hp-debt}'
    damage-trail: '{colors.hp-trail}'
    damage-flash: '{colors.hp-debt} at 35% opacity'
    damage-number: '{colors.debit}, {typography.headline}, tabular figures'
    height: 14px
    rounded: '{rounded.full}'
    label: '{typography.money-row}'
  xp-bar:
    track: '{colors.muted-fill}'
    fill: '{colors.accent}'
    height: 6px
    rounded: '{rounded.full}'
  level-badge:
    background: '{colors.ember}'
    text: '{colors.on-ember}'
    typography: '{typography.headline}'
    rounded: '{rounded.full}'
  budget-card:
    background: '{colors.surface-raised}'
    rounded: '{rounded.xl}'
    padding: '{spacing.5}'
  transaction-row:
    amount-debit: '{colors.debit}'
    amount-credit: '{colors.credit}'
    category-dot: 'cat-*'
    typography: '{typography.money-row}'
  review-chip:
    background: '{colors.review-soft}'
    text: '{colors.review}'
    rounded: '{rounded.full}'
  status-chip:
    background: '{colors.surface-raised-2}'
    text: '{colors.ink-primary}'
    icon: 'hp-healthy (Survived) or hp-debt (Debt), Phosphor glyph'
    rounded: '{rounded.full}'
  nav-badge:
    background: '{colors.review}'
    text: '{colors.on-review}'
  button-primary:
    background: '{colors.ember}'
    text: '{colors.on-ember}'
    rounded: '{rounded.full}'
    height: 52px
  button-secondary:
    background: '{colors.surface-raised-2}'
    text: '{colors.ink-primary}'
    rounded: '{rounded.full}'
    height: '{spacing.touch-min}'
  fab-add:
    background: '{colors.ember}'
    icon: '{colors.on-ember}'
    rounded: '{rounded.full}'
  nav-pill:
    background: '{colors.nav-bg}'
    active-icon: '{colors.ember}'
    inactive-icon: '{colors.ink-secondary}'
    label: '{typography.nav-label}'
    rounded: '{rounded.full}'
  award-medal:
    rim: '{colors.brass}'
    new-badge: '{colors.accent}'
  sheet:
    background: '{colors.surface-raised}'
    rounded: '{rounded.xl}'
    scrim: 'blur, GymMane glass route'
---

## Brand & Style

BudgetMane is a sibling app to GymMane: the same warm, tactile, game-forward shell, applied to money instead of muscle. A budget is not a spreadsheet row. It is a health bar that takes damage when you spend and that you protect month after month. The game layer is loud on purpose. Level, XP and streaks are always on screen, and award unlocks get GymMane's full-screen medal moment with confetti.

Under the game shell sits Kharcha's honesty about money. Debits and credits always look different, unreviewed SMS guesses always look provisional, and currencies are never blended into one number. The tone is "friendly coach who never fudges the numbers".

Everything is offline. Fonts and art are bundled assets, and nothing is fetched at runtime.

> Visual references: [mockups/key-home.html](mockups/key-home.html), [mockups/key-budget-detail.html](mockups/key-budget-detail.html), [mockups/key-inbox.html](mockups/key-inbox.html), [mockups/hp-damage-animation.html](mockups/hp-damage-animation.html). If a mock and this document disagree, this document wins.

## Colors

Surfaces, ink and the brand trio come from GymMane in three modes: **light**, **dark** and **amoled** (dark tokens with pure-black surfaces). The theme follows the system by default.

- **Ember** (near-black in light / white in dark) is the primary action color: the FAB, primary buttons, the level badge and the active nav icon. It is deliberately achromatic, so chromatic color is free to carry meaning.
- **Accent** (copper, `#9E4E27` / `#D9A184`) is XP and progress toward the next level, plus the "new" badge on awards. It is never used for money.
- **Brass** is used only for medal rims and award art.
- **Health colors** fill the health bar by `hpRatio` band: **hp-healthy** (sage), **hp-low** (amber) and **hp-debt** (red). The same three bands color the overall-health figure. Bands are: ratio ≥ 0.4 is healthy, 0 ≤ ratio < 0.4 is low, and ratio < 0 is debt.
- **Debit / credit** (Kharcha) color amounts in rows and totals: debit is rust, credit is blue. A debit is not an error, so `debit` and `hp-debt` are never used interchangeably. Debit colors an amount; hp-debt colors a bar.
- **Review** (Kharcha marigold) marks anything provisional: review-queue rows, the Inbox tab badge and the "needs rate" chip.
- **Category colors** are Kharcha's eight seed colors. They appear only as small dots, icon tints and Insights chart segments, never as large fills or text color. A category color never appears without the category's name or icon next to it. User-added categories pick from this set plus eight extra swatches defined in the seed. Each swatch needs a light and a dark value, and the light value must reach 3:1 on every light surface.

**Measured contrast (2026-10-15).** Every text pair in use meets 4.5:1, with these exceptions:

- `ink-tertiary` measures 3.8:1 in light mode and 3.5:1 in dark, so it is used only for disabled or decorative text, never for labels.
- Kharcha's original category colors measured only 1.8–2.5:1 on light surfaces. Light mode therefore uses the same hues darkened to at least 3.0:1 on every light surface (3.7:1 on white), and dark mode keeps Kharcha's originals.
- Dark-mode `border` is 1.6:1 against `surface-raised`, which is acceptable only because borders are decorative. A control boundary must never rely on a border alone.

## Typography

Nunito throughout, bundled (AD-10), with GymMane's three helpers: `d` for display, `f` for rounded headings and `s` for body. All money uses tabular figures so columns of amounts align and HP numbers don't jitter while they animate.

- `display` is used for the level number and the overall-health figure.
- `money-hero` is used for HP on the budget detail screen and for totals on Insights.
- `label-caps` is used for section labels ("THIS PERIOD", "AWARDS").
- Sizes scale with Android font scale. See EXPERIENCE.md's Accessibility Floor.

## Layout & Spacing

The scale is 4 / 8 / 12 / 16 / 20 / 24 / 32. Screen margins are `{spacing.margin-mobile}` (20px). Scrolling content reserves `{spacing.nav-clearance}` plus the system gesture inset at the bottom so the floating nav pill never covers the last row. Screens with the FAB reserve `{spacing.fab-clearance}` instead, so the FAB never sits on top of a row's amount when the list is scrolled to the end. Every tappable element is at least `{spacing.touch-min}` (48dp), and adjacent targets are at least 8dp apart. Layout is a single column on a phone, and cards stack vertically.

## Elevation & Depth

Depth comes from GymMane's tonal layering (`surface-base` → `surface-raised` → `surface-raised-2`) and glass. Sheets and dialogs open over a blurred scrim, and the nav pill and top edge use GymMane's edge blur. Drop shadows aren't used for hierarchy. The only shadows are the soft `emberShadow` under the FAB and under the celebrating medal.

## Shapes

Shapes are generously rounded, as in GymMane. Cards and sheets use `{rounded.xl}` (28px). Inner tiles and inputs use `{rounded.md}` (16px). Small chips use `{rounded.sm}`. Buttons, the nav pill, the FAB, chips and all bars use `{rounded.full}`. `{rounded.xs}` is reserved for chart bars.

## Components

- **Health bar.** This is the signature component. It shows the category icon and name, a pill bar, and then `HP / max HP` in `money-row`, for example "₹3,200 / ₹8,000". The fill width is `max(hpRatio, 0)`, colored by band. **Debt rendering:** when HP < 0 the bar track turns `hp-debt` at low opacity, a red segment grows from the left edge in proportion to `|hpRatio|` (capped at a full bar), and the label reads "−₹1,200 debt". When carry has shrunk max HP, a hatched ghost segment at the right end shows the HP lost to carry. HP increases animate from the old value to the new one over 600ms. **Damage look:** every decrease is a "full hit". A pale `hp-trail` segment marks the HP just lost and drains after a beat. A "−₹" damage number in `debit` floats up from the bar's right end. The bar flashes `hp-debt` at 35%, and the card shakes. The trail, flash and number are transient; at rest the bar never shows them. Timing and triggers live in EXPERIENCE.md, and the demo is at [mockups/hp-damage-animation.html](mockups/hp-damage-animation.html).
- **XP bar and level badge.** This is the Home header: an ember circle holding the level number, a thin copper XP bar, and "1,240 / 1,500 XP" in `meta`. A level-up pulses the badge.
- **Budget card.** A `surface-raised` card at `{rounded.xl}` holding a health bar, a period label ("12 days left"), a period-streak flame (Phosphor `Fire`, never an emoji) with its count when the streak is at least 1, and a carry icon when carry is on.
- **Status chip.** "Survived" and "Debt" in past-period lists use `ink-primary` text on `surface-raised-2` with a colored leading glyph (Phosphor `CheckCircle` in hp-healthy, `WarningCircle` in hp-debt). Colored text on a tint of the same color fails contrast (measured 4.0–4.1:1).
- **Transaction row.** A category dot, the merchant in `headline`, and date plus source in `meta` (an SMS or paste glyph for imported rows). The amount is right-aligned in `money-row`: debit as "−₹450" in `debit`, credit as "+₹2,000" in `credit`. A row in review gets a `review-chip`; a row that needs a rate shows "Needs rate" in `review`.
- **Review card** (Inbox). It shows the parsed merchant, amount and category with a confidence hint, and the raw SMS expanded in a monospace `surface-raised-2` block (reading the raw text is how an uncertain match gets judged). Below that, Approve (`button-primary`) sits next to Edit and Ignore (`button-secondary`), all at least 48dp tall. In the Inbox app bar, "Paste SMS" and "Read new SMS" are both `button-secondary`, so Approve is the only primary action on the screen.
- **Award medal.** GymMane medal art with a brass rim. Locked medals are a desaturated silhouette, and unseen unlocks carry a copper "NEW" dot.
- **Award celebration.** GymMane's full-screen overlay: a scaling medal, confetti, the title and the unlock condition.
- **Nav pill.** GymMane's floating glass pill with five Phosphor icons (bundled), each with a `nav-label` text label. The active tab uses the filled icon in `ember`, and inactive tabs use the regular icon in `ink-secondary`. Inbox carries a `nav-badge` count (`on-review` text on `review`) when items are waiting.
- **Icons.** Phosphor only, with one stroke weight (Regular) per hierarchy level; Fill marks only the active or selected state. Sizes are 20, 24 and 32dp. Emoji are never used as icons.
- **Primary button / FAB.** Ember fill with on-ember text or icon, full-pill shape.

## Do's and Don'ts

| Do | Don't |
| --- | --- |
| Color a bar by `hpRatio` band using the shared ratio | Color a bar by absolute amount, or compute your own ratio |
| Show each currency's total on its own line | Sum or blend currencies into one figure |
| Use `debit` / `credit` for amounts, and `hp-*` only for health | Use red for debits, as if spending were an error |
| Mark provisional data (review, needs rate) with `review` | Let a review item look like a counted transaction |
| Use tabular figures for every amount | Use proportional digits that make numbers jump during animation |
| Keep category colors small (dots, tints, chart segments) | Fill cards or backgrounds with category colors |
| Use bundled Nunito and Phosphor icons | Use runtime-fetched fonts, icons or images, or emoji as icons |
| Put a status chip's meaning in an icon plus `ink-primary` text | Put colored text on a tint of the same color |
| Keep every target at least 48dp | Use 40dp pill buttons in dense rows |
