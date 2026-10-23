# Badge art

`assets/badges/` holds an on/off pair of 320×320 WebPs per award id in
`GameCatalog.awardIds`: `<id>.webp` (unlocked) and `<id>_off.webp` (locked).

- `first-log`, `log-streak-7`, `log-streak-30` and `log-streak-100` are
  GymMane's `firstStep`, `streak7`, `streak30` and `streak100`, copied
  unchanged (see `CREDITS.md`).
- The other 14 pairs are rendered here from `assets/shaders/medal.frag`
  through the production `AwardMedalShaderPainter`, in brass, round, with no
  gem, at tilt 0.13.

This runs at development time only. Nothing here is a dependency of the app,
and neither the PNGs nor `node_modules` are committed.

## 1. Render

The shader compiles for Impeller only, so run the tool under Impeller. It
writes 28 PNGs to the directory named by `BADGE_OUT`, which must be an
empty folder (step 2 encodes every PNG in it). Without `BADGE_OUT` the test
is skipped. It sits outside `test/`, so a plain `flutter test` skips it.

```sh
BADGE_OUT=<dir> flutter test --enable-impeller tool/badge_art/render_badges_test.dart
```

## 2. Encode

Flutter has no WebP encoder, so encode losslessly with a pinned `sharp-cli`.
It needs Node, and the first run downloads `sharp` and its libvips binary
from the npm registry; that is development-time network only, and nothing
reaches the app:

```sh
npx --yes sharp-cli@6.1.0 -i "<dir>/*.png" -o assets/badges/ -f webp --lossless
```

On Windows, give `<dir>` as a `C:/...` path, not an MSYS `/c/...` one, or
sharp finds no input files.

## 3. Check

```sh
flutter test test/ui/widgets/award_medal_art_test.dart
```

It checks that every id has both files, each a 320×320 WebP with alpha that
decodes.

## When to re-run

The committed WebPs are a snapshot. `AwardMedalShaderPainter` is the one
source for both the art and the live placeholder, but changing it, the brass
palette, `medal.frag` or an award's glyph in `AwardIcons` does not update
the art: re-run steps 1 to 3 after any such change.
