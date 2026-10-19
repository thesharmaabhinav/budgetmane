# Spike: F-Droid reproducible build (Story 1.7)

This spike checks AD-13, NFR4 and assumption A6: F-Droid accepts BudgetMane
only if its release APKs contain no prebuilt binaries and two clean builds of
one commit give the same APK contents. Story 1.15's release workflow
(`.github/workflows/release.yml`, see `docs/release.md`) is built on the
settings below; the F-Droid recipe follows in Story 6.3.

## Toolchain

| Item | Version | Where it is set |
|------|---------|-----------------|
| Flutter | 3.47.7 (Dart 3.13.5) | `env.FLUTTER_VERSION` in `.github/workflows/build.yml` |
| Android Gradle Plugin | 9.1.0 | `android/settings.gradle.kts` |
| Gradle | 9.3.1 | `android/gradle/wrapper/gradle-wrapper.properties` (generated) |
| NDK | 28.2.13676358 | `flutter.ndkVersion` (Flutter 3.47.7 default) |
| Java | Temurin 17 | `actions/setup-java` |
| `package:sqlite3` | 3.7.1 | `pubspec.lock` (transitive, through `drift_flutter`) |
| SQLite | 3.54.0 | `third_party/sqlite/` (see its README for SHA3-256) |
| `package:jni` | 1.1.0 | `pubspec.lock` (transitive) |

## Build command

```sh
flutter build apk --release --flavor fdroid --split-per-abi --split-debug-info=build/symbols
```

- Version name and code come only from `pubspec.yaml` (`version:`). Never pass
  `--build-name` or `--build-number`.
- `--split-debug-info` keeps path-laden debug symbols out of `libapp.so`.
- Outputs: `build/app/outputs/flutter-apk/app-{armeabi-v7a,arm64-v8a,x86_64}-fdroid-release.apk`.
- versionCode (Story 1.15): `pubspec build number × 10 + abi`, with `armeabi-v7a`
  1, `arm64-v8a` 2 and `x86_64` 3, set in `android/app/build.gradle.kts`.
  `force-version-code-ignoring-abi=true` in `android/gradle.properties` turns
  off Flutter's own `abi × 1000 + code` override, for F-Droid builds too.

## SQLite: compiled from source on Android

By default the `sqlite3` 3.7.1 build hook downloads prebuilt
`libsqlite3.<abi>.android.so` files from
`github.com/simolus3/sqlite3.dart/releases`, which F-Droid rejects. The root
`pubspec.yaml` now sets the hook's user-defines:

```yaml
hooks:
  user_defines:
    sqlite3:
      source:
        android: source
        default: sqlite3
      path: third_party/sqlite/sqlite3.c
      additional_flags:
        - -Wl,--build-id=none
```

- `source: {android: source}` makes the hook (`CompileSqlite` in
  `sqlite3-3.7.1/hook/build.dart`) compile the vendored amalgamation with
  `native_toolchain_c`, using the NDK clang. `path` resolves against the
  directory of `pubspec.yaml`.
- The hook's default compile-time options stay on (no `default_options: false`).
- `-Wl,--build-id=none` removes the GNU build-id note from `libsqlite3.so`.
- `default: sqlite3` keeps the prebuilt library for every other target. Host
  `flutter test` on Windows or Linux still downloads the host library (for
  example `download-2d389501`, `sqlite3.x64.windows.dll`); it never ships.
  Building it from source would need MSVC on every Windows dev machine.
- `source: system` is not an option: Android's `libsqlite.so` is not a public
  NDK library.

## jni: `--build-id=none` patch

`jni` 1.1.0 builds `libdartjni.so` with CMake, and the link adds a GNU
build-id. CI patches the copy in the workspace pub cache only, never a dev
machine's global cache (ported from GymMane's `build-apk.yml`):

```sh
sed -i -e 's/-Wl,/-Wl,--build-id=none,/' "$PUB_CACHE"/hosted/pub.dev/jni-*/src/CMakeLists.txt
```

This turns `-Wl,-z,max-page-size=16384` (the Android branch of
`src/CMakeLists.txt`) into `-Wl,--build-id=none,-z,max-page-size=16384`.

## Workspace path and `PUB_CACHE`

- Workspace: `/home/runner/work/budgetmane/budgetmane`, the path GitHub's
  runners use and the one F-Droid's build server relocates the source to.
- `PUB_CACHE=/home/runner/work/budgetmane/budgetmane/.pub-cache`
  (`${{ github.workspace }}/.pub-cache` in `build.yml`). Paths into the pub
  cache can end up in native libraries, so both sides must use this value.
- The repro jobs run `flutter-action` with `cache: false`, so each runner
  starts from an empty pub cache, as F-Droid does.

## Comparison method

`repro-build` (matrix `[a, b]`) builds on two independent runners and uploads
`apks-a` and `apks-b`. `repro-compare` runs `apksigcopier compare` (pinned
1.1.1, with `apksigner` from the runner's newest build-tools) for each ABI.
`build.yml` never sees the release key, so each runner signs with its own
debug key and the APK bytes always differ in the signature block. `apksigcopier compare` copies the
signature of the first APK onto the second and checks that the result
verifies, which is how F-Droid checks a reproducible build against upstream.
On a mismatch the job runs `diffoscope` on that ABI's pair and uploads the
report as the `diffoscope` artifact.

Each `repro-build` run, and the release build in `release.yml`, also fails if
(both call `tool/ci/check_native_libs.sh`):

- any `.dart_tool/hooks_runner/shared/sqlite3/build/download-*` directory
  exists, or the build log mentions `github.com/simolus3`;
- any APK's `lib/<abi>/libsqlite3.so` sha256 appears in the hook's
  `asset_hashes.dart` (that is, it is a prebuilt asset);
- `libsqlite3.so` or `libdartjni.so` has a GNU build-id note.

The repro jobs run on pushes to `main`, on `v*` tag pushes (so each released
commit has a repro proof), on pull requests, on `workflow_dispatch`, and on a
branch push whose head commit message contains
`[repro]` (since `workflow_dispatch` only works once the workflow is on `main`).

## Results

### Local (Windows 11, 2026-10-17)

A `flutter clean` and then the build command above succeeded. After it,
`.dart_tool/hooks_runner/shared/sqlite3/build/` held no `download-*`
directory and the verbose build log had no mention of `github.com/simolus3`.
Each APK holds `libapp.so`, `libflutter.so`, `libdartjni.so` and
`libsqlite3.so`. The `libsqlite3.so` files have no build-id, and none of their
hashes is in `asset_hashes.dart`:

| ABI | `libsqlite3.so` sha256 (built from source) | prebuilt sha256 it replaces |
|-----|--------------------------------------------|-----------------------------|
| armeabi-v7a | `d3bf88fc332bf8567bcda584b5d7f528d020b7470de9f7e0143f428f42afed10` | `3a800a4da3def29f85cef1e40f27c463f2842206593a8a60cfeb6d0a52435e70` |
| arm64-v8a | `a7d8aafbeb792b2e9282836eb5a55db0dbc8c567fb4bdeb3f310baf09585137f` | `b372f69dd455ad4c1b26015eb848acce7017cc7a95f8fb37b4962ddda70528ec` |
| x86_64 | `90acc0da8a0c68aada6507b36a4c1c77826fa16676c4b9c11710abbee5520756` | `d9cd44fadd4f856ee5e0980811364e651f69b93c418cb02ccfc433eb6df1b65d` |

The local build does not apply the jni patch, so its `libdartjni.so` still
has a build-id. Local Windows builds prove only the source compile: the
paths differ from F-Droid's, and this machine has no Docker or WSL distro.

`integration_test/sqlite_source_test.dart` passed on the `api36` emulator
(x86_64) with:

```sh
flutter drive --profile --driver=test_driver/integration_test.dart --target=integration_test/sqlite_source_test.dart
```

It opens a throwaway `sqlite_source_test` database (never the real
`budgetmane` ledger) through the same native library and checks that `SELECT sqlite_version()`
returns `3.54.0`, so the hook-built library loads at runtime. The version
alone cannot tell the source build from the prebuilt one (both are 3.54.0);
the hash checks above do that.

### CI

Run [39058574529](https://github.com/thesharmaabhinav/budgetmane/actions/runs/39058574529)
(push of `5bc8bce4c0b18c0a75701693f6ac746cd9c0f83f` with `[repro]`, 2026-10-18)
passed every job. `repro-compare` reported `match` for armeabi-v7a, arm64-v8a
and x86_64. Both runners applied the jni patch, downloaded nothing, and built
the same `libsqlite3.so` (no build-id on it or on `libdartjni.so`):

| ABI | `libsqlite3.so` sha256 (runs a and b) |
|-----|---------------------------------------|
| armeabi-v7a | `46bf8e63ece21f2547b6f01e5b5ead985acc54bd7c05dff838d98b056e527d80` |
| arm64-v8a | `86a868717ed494ce7db7a5983c2829e23444d5500fddb488c24bb76bfcbd7f63` |
| x86_64 | `b5ff5ebf6a69c9bb66d65415849e22a1d982f688b06d660dd80d7e555a93f6e6` |

These differ from the local Windows hashes, as expected: the build paths
differ. The whole-APK sha256 values differ between the runs only because
each runner signs with its own debug key:

| APK | run a | run b |
|-----|-------|-------|
| armeabi-v7a | `6b1ab59ccdc52fad6903a5bb7355454723e8cb89b8ca8094ea4c2028685c0fe9` | `d16226ae950cc99cab04cbf113b6de28ac47f24c2d61c56eb3eb6dfebf927089` |
| arm64-v8a | `019b49e2ec3b2cac937013365d58a4c6138b6f95524c2d1fc71aa7b3513a87ce` | `5d5ddeea822ba802270219c722a35e7de9e9f3e3c7a14ae1ddba00869ddf8151` |
| x86_64 | `045629178ba5f40749b8aa5caa29f634ad316a544648c6ddd3a41194c113880e` | `caa6330e256c2a908381bdd31a6bb4ee4a0980ee58d5ef5b47aaab4111b0312f` |

The two GitHub runners stand in for F-Droid's build server, which builds at
the same path with the same `PUB_CACHE`. A real `fdroid build` has not been
run yet; Story 6.3 does that with the final recipe.

## Draft F-Droid recipe

For `metadata/com.budgetmane.app.yml` in `fdroiddata`. Story 6.3 finalizes
it, with the real version, commit and signer. `versionName`, `versionCode`
and `commit` below are placeholders: each split APK's versionCode is the
`pubspec.yaml` build number × 10 + abi (Story 1.15), so the arm64 APK of build
`1` has versionCode `12`, and Story 6.3 sets each entry's value from its APK.

```yaml
Builds:
  - versionName: <placeholder, Story 6.3>
    versionCode: <placeholder: build × 10 + 2 for arm64-v8a>
    commit: <placeholder, Story 6.3>
    output: build/app/outputs/flutter-apk/app-arm64-v8a-fdroid-release.apk
    srclibs:
      - flutter@3.47.7
    ndk: 28.2.13676358
    prebuild:
      # TODO(Story 6.3): relocate the source to /home/runner/work/budgetmane/budgetmane
      # before anything else runs, so every embedded path matches the CI builds.
      # Every later step, and the build, must run from that directory.
      - export PUB_CACHE=$(pwd)/.pub-cache
      - $$flutter$$/bin/flutter config --no-analytics
      - $$flutter$$/bin/flutter pub get --enforce-lockfile
      - sed -i -e 's/-Wl,/-Wl,--build-id=none,/' "$PUB_CACHE"/hosted/pub.dev/jni-*/src/CMakeLists.txt
    build:
      - export PUB_CACHE=$(pwd)/.pub-cache
      - $$flutter$$/bin/flutter build apk --release --flavor fdroid --split-per-abi --split-debug-info=build/symbols

AllowedAPKSigningKeys: <release key fingerprint (RELEASE_CERT_SHA256), Story 6.3>
```

One build entry per ABI, with `output` set to
`app-<abi>-fdroid-release.apk` and that APK's versionCode. The recipe has no
`scandelete` for `.pub-cache`: the build needs the pub cache that `prebuild`
fills. Story 6.3 settles any scanner exceptions the pub cache needs.

## Story 1.15 must

Story 1.15 did the items ticked below in `.github/workflows/release.yml`,
`tool/ci/check_native_libs.sh` and `android/`. The F-Droid recipe items move
to Story 6.3 (F-Droid metadata and recipe, with 6.6 submitting it), and the
emulator item stays in `deferred-work.md`.

- [x] Keep the build command, `PUB_CACHE` and workspace path exactly as above.
- [ ] Relocate the source to `/home/runner/work/budgetmane/budgetmane` in the
      recipe's `prebuild`, before `pub get`, and run every later step from there.
      (Story 6.3)
- [ ] Keep the NDK pinned to 28.2.13676358: the `ndk:` key in the recipe, and
      `flutter.ndkVersion` (or an explicit `ndkVersion`) in the app build.
      (The app build is unchanged; the recipe's `ndk:` key is Story 6.3.)
- [x] Apply the jni `sed` patch before building the release APKs, and only to the
      workspace pub cache.
- [x] Keep `hooks.user_defines.sqlite3` in `pubspec.yaml`, and keep the
      no-download and build-id checks from `repro-build`.
- [ ] When `package:sqlite3` is upgraded, replace `third_party/sqlite/` with the
      amalgamation of the SQLite version it bundles and update its README hashes.
      (Standing rule, on each upgrade.)
- [ ] When `package:jni` is upgraded, check that the `sed` still matches its
      `CMakeLists.txt` (the `grep` in `repro-build` fails otherwise).
      (Standing rule, on each upgrade.)
- [x] Sign with the release key from GitHub Secrets; `release.yml` pins its
      SHA-256 in the `RELEASE_CERT_SHA256` repository variable.
- [ ] Publish the `AllowedAPKSigningKeys` fingerprint in the recipe. (Story 6.3)
- [x] Keep `repro-compare` passing on every release commit: `build.yml`'s repro
      jobs also run on `v*` tag pushes. With one release key, a direct
      `apksigcopier compare` against F-Droid's unsigned build is the check
      (Story 6.3).
- [ ] Set the per-ABI versionName, versionCode, commit and `output` entries in the
      final recipe. (Story 6.3)
- [ ] Settle any F-Droid scanner exceptions for `.pub-cache` without deleting it
      before the build. (Story 6.3)
- [ ] Run `integration_test/sqlite_source_test.dart` on an emulator in CI (for
      example with `reactivecircus/android-emulator-runner`), on each ABI the
      runners can emulate. (Deferred; see `deferred-work.md`.)
