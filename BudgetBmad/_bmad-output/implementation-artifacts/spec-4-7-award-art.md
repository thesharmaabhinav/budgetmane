---
title: 'Story 4.7: Award art'
type: 'feature'
created: '2026-10-23'
status: 'done'
baseline_revision: 'd9944bdeed9d48e75817c5f0ebd2c11199e92bc4'
review_loop_iteration: 0
followup_review_recommended: false
context:
  - '{project-root}/_bmad-output/implementation-artifacts/epic-4-context.md'
warnings: ['oversized']
deferred:
  - summary: >-
      Wall-clock performance tests fail intermittently when they run inside the full parallel `flutter test` suite.
    evidence: |-
      During this story's verification, "3 years, 10 budgets and 10,000 rows take under 5 s" (test/domain/game/awards_test.dart) failed once and "budget views from 10k transactions derive in under 50 ms" (test/state/budget_views_benchmark_test.dart) failed once, each on a different full-suite run. Both pass every time when run alone (2/2 and 3/3, the first in about 1 s). This story doesn't touch that code; the cause is CPU contention under parallel test isolates.
    location: >-
      test/state/budget_views_benchmark_test.dart, test/domain/game/awards_test.dart
    severity: low
---

<intent-contract>

## Intent

**Problem:** Every medal today is drawn live. Where the shader can't run, which includes every Skia-backend device (`medal.frag` does not compile to SkSL), it is a plain fallback disc. UX-DR14 needs real per-award art, bundled offline, with GymMane art credited under CC BY-SA 4.0 (NFR10).

**Approach:**
- Bundle an on/off `.webp` pair per catalog id under `assets/badges/`:
  - copy GymMane's `firstStep` and `streak7/30/100` pairs where the meaning fits;
  - render the other 14 pairs offline from BudgetMane's `medal.frag` port in brass, using a committed render tool run under `flutter test --enable-impeller`, and encode them to WebP at build time.
- Make `AwardMedal` show the art, keeping the live shader and fallback only as a placeholder path for a missing asset.
- Credit every file in `CREDITS.md`.

## Boundaries & Constraints

**Always:**

- **Files:** 36 files exist, `assets/badges/<id>.webp` (unlocked) and `assets/badges/<id>_off.webp` (locked), for every id in `GameCatalog.awardIds`.
  - Each is a valid WebP with alpha, 320×320 px, matching GymMane's badge size.
  - `pubspec.yaml` declares `assets: - assets/badges/`.
- **Reused GymMane art**, copied byte-for-byte from `D:\GymMane\assets\badges\` (on and off):

  | BudgetMane id | GymMane source |
  | --- | --- |
  | `first-log` | `firstStep` |
  | `log-streak-7` | `streak7` |
  | `log-streak-30` | `streak30` |
  | `log-streak-100` | `streak100` |

  No other GymMane badge fits a BudgetMane meaning.
- **New art (the other 14 ids)** is rendered with `assets/shaders/medal.frag`:
  - **Pose:** round (`uShape` 1), no gem, yaw 0, tilt 0.13, time 0.
  - **Colours:** the brass palette from `award_medal.dart` (base `0x8A6B41`, lip `0xC9A66B`, plate top `0xE3C590`, plate low `0x9C7A45`, ink `0x3A2A14`).
  - **Glyph:** the award's `AwardIcons` glyph, rasterised as `_iconImage` does.
  - **Back sampler:** transparent.
  - **Variants:** on uses `uLocked` 0, off uses `uLocked` 1.
- **Render tool** (`tool/badge_art/render_badges_test.dart`, committed):
  - It is a `flutter_test` file that is not under `test/`, so the plain `flutter test` never runs it.
  - It loads the Phosphor font through a `FontLoader` so the glyphs rasterise.
  - It writes a PNG per new file into a directory given by the `BADGE_OUT` environment variable, and does nothing if `BADGE_OUT` is unset.
  - It reuses the production painter: extract the shader path into a public `AwardMedalShaderPainter` (or a top-level function) in `lib/ui/widgets/award_medal.dart`, so the art and the live placeholder can't drift.
  - Run it with `BADGE_OUT=<dir> flutter test --enable-impeller tool/badge_art/render_badges_test.dart`.
- **Encoding:** a committed `tool/badge_art/README.md` documents the two steps, and the PNGs are not committed.
  1. Render (above).
  2. Encode: `npx --yes sharp-cli@<pinned> -i <dir>/*.png -o assets/badges/ -f webp --lossless`, or an equivalent pinned `sharp` script.

  This runs at development time only and adds no dependency to `pubspec.yaml`.
- **Widget** (`lib/ui/widgets/award_medal.dart`):
  - `AwardMedal` renders `Image.asset('assets/badges/<id>.webp')`, or `<id>_off.webp` when `locked`, at `size`, with `cacheWidth` set from the device pixel ratio and medium filter quality, as GymMane's `Medal` does.
  - If the image fails to load, its `errorBuilder` falls back to the existing shader/fallback-disc path.
  - The API (`awardId`, `size`, `locked`) and the semantics ("<title>" / "<title>, locked") are unchanged. Story 4.6's greyscale `ColorFiltered` on locked tiles stays.
  - No network image API is used anywhere, so nothing is fetched at runtime (AD-10).
- **Credits** (`CREDITS.md`):
  - Under "GymMane art", list each of the 8 reused files as source → destination, with "by InlitX, CC BY-SA 4.0, unchanged".
  - List the 28 rendered files as "rendered with BudgetMane's port of GymMane's `medal.frag` (GPLv3), CC BY-SA 4.0", with the render tool named.
  - Correct the GymMane link to `https://github.com/InlitX/GymMane`, as in GymMane's own README.
- **Tests** (`test/ui/widgets/award_medal_art_test.dart`):
  - **Assets:** for every catalog id, both files exist on disk, start with `RIFF....WEBP`, and are listed under a `pubspec.yaml` asset directory.
  - **Widget:** `AwardMedal` builds an `Image` with the on asset, or the off asset when locked. A missing asset (an injected bad id, or an asset bundle override) shows the fallback.
  - **No network:** a source scan shows `lib/` contains no `Image.network`, `NetworkImage`, `HttpClient` or `package:http`.
  - **Existing tests still pass:** the 4.5 and 4.6 medal and celebration tests, updated only where they asserted the fallback disc as the default look.

**Never:**

- Don't fetch, download or generate art at runtime.
- Don't add `INTERNET` or any runtime dependency.
- Don't commit the intermediate PNGs or `node_modules`.
- Don't edit GymMane.
- Don't change award ids, copy or layout. Story 4.6's screens only pick up the new art through `AwardMedal`.

## I/O & Edge-Case Matrix

| Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----------|--------------|---------------------------|----------------|
| Unlocked medal | `AwardMedal('survivor', 72)` | `Image` of `assets/badges/survivor.webp` | none |
| Locked medal | `locked: true` | `Image` of `survivor_off.webp` | none |
| Reused art | `log-streak-7` | the bytes equal GymMane's `streak7.webp` | none |
| Coverage | all 18 ids | 36 files, all WebP, all declared | test fails, naming the missing id |
| Missing asset | the asset fails to load | the shader/fallback disc, no exception | caught by `errorBuilder` |
| Offline | the app runs | no network API in `lib/` | none |
| Semantics | TalkBack | unchanged: "Survivor" / "Survivor, locked" | none |

</intent-contract>

## Code Map

- `lib/ui/widgets/award_medal.dart:70-260`:
  - `AwardMedal`, `_AwardMedalState._load`, `_FallbackDisc` and `_MedalPainter` (`setFloat` order and gamma).
  - `_iconImage` (cached glyph raster) and `_backImage` (1×1 transparent).
  - The brass constants (lines 21-28) and the `debugLoadProgram` test seam.
  - Extract the painter so the render tool can reuse it.
- `lib/ui/theme/award_icons.dart` -- `AwardIcons.of(id)`. `lib/domain/game/model/catalog.dart` -- `GameCatalog.awardIds`.
- `assets/shaders/medal.frag` -- it compiles only for Impeller (Vulkan / GLES-Impeller); `impellerc` fails for the SkSL target. Probe result: under `flutter test --enable-impeller`, `FragmentProgram.fromAsset` loads, and painting a 320×320 rect then `toImage` and `toByteData(png)` produces the brass disc.
- `pubspec.yaml:52-60` -- `flutter:` has `shaders:` but no `assets:` yet. `phosphoricons_flutter` provides the icon font (`IconData.fontFamily` and `fontPackage`), which `FontLoader` must load from `packages/phosphoricons_flutter/...`.
- `D:\GymMane\assets\badges\` (read-only) -- the 320×320 RGBA WebPs `firstStep{,_off}.webp` and `streak{7,30,100}{,_off}.webp`. GymMane's README licenses its art CC BY-SA 4.0, and its author is InlitX.
- `D:\GymMane\lib\widgets\medal.dart:16-33` -- GymMane's `Medal` uses `Image.asset` (`cacheWidth`, `FilterQuality.medium`, `BoxFit.contain`), the pattern for the art path.
- `CREDITS.md` -- the "GymMane art" section (currently with no entries) and the "GymMane code (GPLv3)" list, which already names `medal.frag`.
- **Tests:**
  - `test/ui/widgets/award_medal_test.dart` -- the 4.5 fallback and seam tests, to adapt.
  - `test/ui/overlays/celebration_host_test.dart` and `test/ui/screens/awards_screen_test.dart` -- these count `AwardMedal` widgets.
  - `test/architecture_test.dart` -- the source-scan helper style.
- **Tooling on this machine:** Node and npm are available, and the npm registry is reachable. There is no `cwebp`, ImageMagick or Python. Flutter Windows desktop is not enabled, so use the tester.

## Tasks & Acceptance

**Execution:**

- `lib/ui/widgets/award_medal.dart` -- `Image.asset` art with an `errorBuilder` fallback, and extract the public shader painter.
- `tool/badge_art/render_badges_test.dart` and `tool/badge_art/README.md` -- the offline render and encode tool.
- `assets/badges/*.webp` (36 files) -- 8 copied from GymMane and 28 rendered then encoded.
- `pubspec.yaml` -- `assets: - assets/badges/`.
- `CREDITS.md` -- per-file attribution and the corrected link.
- **Tests:** `test/ui/widgets/award_medal_art_test.dart` (the asset coverage, widget, fallback and no-network tests), and adapt `test/ui/widgets/award_medal_test.dart` so its fallback tests force the fallback path.

**Acceptance Criteria:**

- Given the committed assets, when `flutter test` runs, then the coverage test proves each of the 18 ids has both WebP files.
- Given the render tool, when it is run as the README documents, then it reproduces the 28 new PNGs.
- Given the existing tests, when the story is done, then they pass, including the 4.5 celebration and 4.6 awards tests.
- Given `flutter analyze`, when run, then there are no issues. The tool file is analysed too.

## Spec Change Log

## Review Triage Log

### 2026-10-23 — Review pass
- verdicts: 34 findings — high 0, medium 0, low 34, false 0, maybe-false 0
- findings:
  - `[low]` `[patch]` (verification-gap) No test decodes the bundled WebPs. Fixed: each of the 36 files is decoded with `instantiateImageCodec` and checked to be 320×320.
  - `[low]` `[patch]` (verification-gap) The GymMane byte check hardcoded `D:\GymMane`. Fixed: it resolves `../GymMane` relative to the repo and skips with a reason when absent.
  - `[low]` `[patch]` (verification-gap) The render tool counted stale PNGs. Fixed: it asserts exactly the 28 names written in the run.
  - `[low]` `[reject]` (intent) The shelf mixes GymMane hexagons with brass discs. The epic asks for GymMane reuse "where the meaning fits" and the rest rendered; the spec records the 4 reused pairs.
  - `[low]` `[reject]` (intent) More `first*` and `streak*` badges could be reused. `streak3` (a day streak) doesn't mean a 3-period streak, and `firstRoutine`, `firstRecord` and `firstWorkout` don't mean a budget or an SMS (spec decision).
  - `[low]` `[reject]` (intent) The rendered art is licensed CC BY-SA. It is art derived from GymMane's art pipeline, as the epic's "reused or derived GymMane art" asks, and credited as such; the licensor name is patched below.
  - `[low]` `[reject]` (intent) A locked medal is the off art under 4.6's greyscale filter, and whether it reads as a silhouette is unverified. Story 4.6 keeps the filter by spec; the visual check is manual.
  - `[low]` `[patch]` (intent) The tests stop at file level and never decode. The decode part is fixed above; distinct art per id and backend rendering stay a manual check.
  - `[low]` `[patch]` (intent) The no-network evidence is a narrow source scan. Grouped with the regex fix below.
  - `[low]` `[patch]` (blind) The painter doc claims "can't drift". Fixed: it now says "one source for both", and the README has a re-render step after any painter change.
  - `[low]` `[patch]` (blind) Stale or extra PNGs pass the tool and get encoded. Fixed: the exact written set is asserted, and the README requires an empty folder.
  - `[low]` `[patch]` (blind) An unset `BADGE_OUT` reports a pass. Fixed: the test is skipped with a reason.
  - `[low]` `[reject]` (blind) The reused-id list is duplicated between the tool and the test. The exact-filename and byte-equality tests catch any mismatch; a shared file between `tool/` and `test/` would add coupling.
  - `[low]` `[patch]` (blind) The GymMane provenance test runs on only one machine. Grouped with the relative-path fix.
  - `[low]` `[patch]` (blind) The medal is blank while the art decodes. Fixed: `frameBuilder` shows the fallback disc until the first frame, and `gaplessPlayback` is set.
  - `[low]` `[reject]` (blind) The 320 px art is soft at the celebration's medal size on 3× screens. The intent-contract fixes 320×320 to match GymMane, and the art is a smooth disc with one glyph. This is recorded as a residual risk: re-rendering at 640 px is two commands with the committed tool.
  - `[low]` `[reject]` (blind) The art test has no unknown-id case. Story 4.5 established that unknown ids throw (`award_copy_test`, `award_medal_test`), and `nextCelebration` filters them out.
  - `[low]` `[patch]` (blind) The no-network scan is narrow. Fixed: the regex is widened (`WebSocket`, `Socket`, `RawSocket`, `HttpRequest`, dio, `CachedNetworkImage`).
  - `[low]` `[reject]` (blind) Locked tiles are desaturated twice. Story 4.6's spec keeps the filter, and this story's contract keeps it unchanged.
  - `[low]` `[patch]` (blind) The rendered art names no licensor. Fixed: "the BudgetMane authors".
  - `[low]` `[patch]` (blind) The README doesn't mention that sharp downloads on first use, or a check to run afterwards. Fixed: both lines added.
  - `[low]` `[reject]` (edge) `cacheWidth` breaks for a zero or infinite size. Every caller passes a positive constant size.
  - `[low]` `[patch]` (edge) A blank square shows until decode. Grouped with the `frameBuilder` fix.
  - `[low]` `[patch]` (edge) Stale PNGs pass the tool. Grouped with the exact-set fix.
  - `[low]` `[patch]` (edge) An unset `BADGE_OUT` shows green. Grouped with the skip fix.
  - `[low]` `[reject]` (edge) Icons from different font families would render as tofu. Every award glyph is `PhosphorIconsFill` (one family), and `award_copy_test` covers every id.
  - `[low]` `[reject]` (edge) The font path may move after a package upgrade. This is a dev-time tool that fails loudly when the font load throws.
  - `[low]` `[reject]` (edge) The icon cache is keyed only by code point. There is one font family.
  - `[low]` `[reject]` (edge) A rejected `toImage` future stays cached. This was already rejected in Story 4.5's triage; the fallback disc is acceptable.
  - `[low]` `[reject]` (edge) The missing-art helper could flake on async hops. It passes reliably now; there is no evidence of a flake.
  - `[low]` `[patch]` (edge) The GymMane path is hardcoded. Grouped with the relative-path fix.
  - `[low]` `[reject]` (edge) A truncated WebP gives a `RangeError` instead of a named failure. The test still fails, and the new decode test names the file.
  - `[low]` `[patch]` (edge) The network regex is narrow. Grouped with the regex fix.
  - `[low]` `[patch]` (edge) The tool's "reproduces the 28 PNGs" claim was unproven. Grouped with the exact-set fix.

## Design Notes

- **Why the renders:** GymMane's badges are hexagons in bronze, silver, gold and diamond, and only 4 of its pairs fit BudgetMane meanings. The rest are rendered with the same shader, so the shelf stays one family, and in brass, as DESIGN.md reserves brass for medal art.
- **Why bundle at all:** the shader has no SkSL build, so Skia devices only ever saw the fallback disc. Baked art looks the same on every backend and costs no GPU raymarch per frame.
- **Encoding:** Flutter has no WebP encoder, and the machine has no `cwebp`. A pinned `sharp` through `npx` at dev time keeps the app's dependency tree untouched (AGENTS.md: no network at runtime).

## Verification

**Commands:**
- `BADGE_OUT=<scratch> flutter test --enable-impeller tool/badge_art/render_badges_test.dart`, then the README encode step -- expected: 28 PNGs, then 28 WebPs.
- `flutter analyze` -- expected: No issues found.
- `flutter test` -- expected: all pass except the 4 known `test/tool/release_tag_test.dart` CLI failures, which also fail on the baseline.

**Manual checks:**
- View a few rendered WebPs, both on and off: a brass disc with the glyph, and a dull locked version.

## Auto Run Result

Status: done

**Summary:** Every award now has bundled medal art. `assets/badges/` holds 36 lossless WebPs: an on and an off file for each of the 18 catalog ids, each 320×320 with alpha.

- **8 files reused from GymMane, byte for byte:** `firstStep` → `first-log`, and `streak7/30/100` → `log-streak-7/30/100`.
- **28 files rendered offline:** brass `medal.frag` discs with each award's Phosphor glyph, made by the committed tool `tool/badge_art/render_badges_test.dart` under `flutter test --enable-impeller` and encoded with a pinned `npx sharp-cli`.
- **The widget:** `AwardMedal` shows the art, and shows the fallback disc until the image decodes. If the art fails to load, it falls back to the shader or disc path.
- **Credits:** `CREDITS.md` credits every file, and the GymMane link now points to `InlitX/GymMane`.
- **Offline:** nothing is fetched at runtime.

**Files changed:**
- `assets/badges/*.webp` (36 files) and `pubspec.yaml` (`assets: - assets/badges/`).
- `lib/ui/widgets/award_medal.dart` -- the `Image.asset` art path, a `frameBuilder` showing the disc and gapless playback, the public `AwardMedalShaderPainter` the tool reuses, and `assetFor`.
- `tool/badge_art/render_badges_test.dart` and `tool/badge_art/README.md` -- the render, encode and check steps; the tool asserts the exact set of names written and skips when `BADGE_OUT` is unset.
- `CREDITS.md` -- the 8 reused files ("by InlitX") and the 28 rendered files ("by the BudgetMane authors"), all CC BY-SA 4.0.
- **Tests:**
  - New `test/ui/widgets/award_medal_art_test.dart`:
    - per-id existence, WebP header and declaration;
    - decoding all 36 files at 320×320;
    - an exact name set;
    - byte equality with GymMane through `../GymMane`;
    - the on and off widget, and the disc on the first frame;
    - the missing-art fallback;
    - the no-network scan.
  - New `test/support/missing_badge_art.dart`.
  - Adapted `test/ui/widgets/award_medal_test.dart`.

**Review findings (34, all low):**
- **Patched (21 in 9 entries):**
  - the decode test;
  - the relative GymMane path (3 findings);
  - the exact render set (4 findings);
  - skipping when `BADGE_OUT` is unset (2 findings);
  - the disc shown until decode (2 findings);
  - the wider network scan (3 findings);
  - the painter doc and README re-render step;
  - the licensor named;
  - README notes on the sharp download and the check step;
  - the decode part of the test-surface finding.
- **Deferred (1, pre-existing):** wall-clock performance tests flake under the full parallel suite.
- **Rejected (13):**
  - the mixed hexagon and disc styles (spec);
  - the plural reuse readings;
  - the CC BY-SA licensing of rendered art;
  - the locked silhouette and double greyscale (2 findings);
  - the duplicated reused-id list;
  - 320 px softness in the celebration;
  - no unknown-id case;
  - `cacheWidth` edge sizes;
  - the font family and font path (2 findings);
  - the icon cache key;
  - the cached rejected future;
  - a possible missing-art helper flake;
  - the truncated-file message.

**Follow-up review recommended:** false. All 9 patched entries were low.

**Verification:**
- `flutter analyze`: no issues.
- `flutter test`: everything passes except the 4 known `test/tool/release_tag_test.dart` CLI failures. Two timing benchmarks failed once each in full-suite runs (`awards_test` 5 s, `budget_views_benchmark` 50 ms) and pass every time alone; see the deferred entry.
- The render tool reproduced the 28 PNGs byte for byte into a fresh folder.
- I viewed `level-5`, `comeback_off` and `survivor` on and off.

**Residual risks:**
- **Softness:** the art is 320 px. The celebration medal can reach about 240–300 dp, so on 3× screens it is upscaled and looks somewhat soft. To fix, render the 14 new pairs at 640 px with the tool and relax the size test.
- **Identical families:** the four `level-*` medals look identical, as do the three `period-streak-*` ones, because they share a glyph. Only the title tells them apart.
- **Mixed styles:** `log-streak-365` is a brass disc, while 7, 30 and 100 are GymMane hexagons, so the shelf mixes two styles.
- **Skia devices:** `medal.frag` has no SkSL build, so the live placeholder is a plain disc on Skia devices. The bundled art avoids that everywhere.
