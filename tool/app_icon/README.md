# App icon

BudgetMane's icon is the brass, unlocked award medal with the Phosphor
`heart` glyph (health, as in a budget's health bar), rendered from
`assets/shaders/medal.frag` through the production `AwardMedalShaderPainter`,
on a transparent background. The same render is the F-Droid store icon and
the launcher icon, so the two always match.

This runs at development time only. Nothing here is a dependency of the app,
and the intermediate PNGs are not committed.

## 1. Render

The shader compiles for Impeller only, so run the tool under Impeller. It
writes `icon-512.png`, `icon-192.png`, `icon-144.png`, `icon-96.png`,
`icon-72.png` and `icon-48.png` to the directory named by `APP_ICON_OUT`.
Without `APP_ICON_OUT` the test is skipped. It sits outside `test/`, so a
plain `flutter test` skips it.

```sh
APP_ICON_OUT=<dir> flutter test --enable-impeller tool/app_icon/render_app_icon_test.dart
```

## 2. Copy

| Rendered | Copy to |
|----------|---------|
| `icon-512.png` | `fastlane/metadata/android/en-US/images/icon.png` |
| `icon-192.png` | `android/app/src/main/res/mipmap-xxxhdpi/ic_launcher.png` |
| `icon-144.png` | `android/app/src/main/res/mipmap-xxhdpi/ic_launcher.png` |
| `icon-96.png` | `android/app/src/main/res/mipmap-xhdpi/ic_launcher.png` |
| `icon-72.png` | `android/app/src/main/res/mipmap-hdpi/ic_launcher.png` |
| `icon-48.png` | `android/app/src/main/res/mipmap-mdpi/ic_launcher.png` |

## 3. Check

```sh
flutter test test/tool/fdroid_metadata_test.dart
```

It checks that `icon.png` is a 512×512 PNG.

## When to re-run

The committed PNGs are a snapshot. Re-run steps 1 to 3 after changing
`AwardMedalShaderPainter`, the brass palette, `medal.frag` or the glyph.
