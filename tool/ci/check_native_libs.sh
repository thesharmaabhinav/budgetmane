#!/usr/bin/env bash
# AD-13 native-library checks for the split release APKs (docs/spikes/fdroid-repro.md).
# Shared by the repro-build job in .github/workflows/build.yml and by
# .github/workflows/release.yml. Run from the repository root after
#   flutter build apk --release --flavor fdroid --split-per-abi --split-debug-info=build/symbols
#
# Usage: tool/ci/check_native_libs.sh <build log path>
#
# libsqlite3.so must be compiled from third_party/sqlite/ by the sqlite3 hook, never
# downloaded: no download-* dir, no GitHub URL in the build log, and no APK library
# whose hash is one of the hook's prebuilt assets. libsqlite3.so and libdartjni.so
# must have no GNU build-id. Needs PUB_CACHE set to the workspace pub cache.
set -euo pipefail

if [ $# -ne 1 ]; then
  echo "Usage: $0 <build log path>" >&2
  exit 2
fi
build_log=$1
: "${PUB_CACHE:?PUB_CACHE must be set to the workspace pub cache}"
test -f "$build_log"
work=$(mktemp -d "${RUNNER_TEMP:-${TMPDIR:-/tmp}}/native-libs.XXXXXX")

shopt -s nullglob
downloads=(.dart_tool/hooks_runner/shared/sqlite3/build/download-*)
if [ ${#downloads[@]} -ne 0 ]; then
  echo "::error::sqlite3 hook downloaded prebuilt binaries: ${downloads[*]}"
  exit 1
fi
if grep -q 'github.com/simolus3' "$build_log"; then
  echo "::error::build log mentions github.com/simolus3"
  exit 1
fi
hashes=$(echo "$PUB_CACHE"/hosted/pub.dev/sqlite3-*/lib/src/hook/asset_hashes.dart)
test -f "$hashes"
for abi in armeabi-v7a arm64-v8a x86_64; do
  apk=build/app/outputs/flutter-apk/app-$abi-fdroid-release.apk
  for lib in libsqlite3.so libdartjni.so; do
    unzip -p "$apk" "lib/$abi/$lib" > "$work/$lib"
    test -s "$work/$lib"
    if readelf -n "$work/$lib" | grep -q 'Build ID'; then
      echo "::error::$abi $lib has a GNU build-id"
      exit 1
    fi
  done
  sum=$(sha256sum "$work/libsqlite3.so" | cut -d' ' -f1)
  echo "$abi libsqlite3.so sha256 $sum"
  if grep -q "$sum" "$hashes"; then
    echo "::error::$abi libsqlite3.so is a prebuilt asset from asset_hashes.dart"
    exit 1
  fi
done
sha256sum build/app/outputs/flutter-apk/*.apk
