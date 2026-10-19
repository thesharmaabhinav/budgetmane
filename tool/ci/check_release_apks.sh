#!/usr/bin/env bash
# Checks the signed split APKs for .github/workflows/release.yml (Story 1.15).
#
# Usage: tool/ci/check_release_apks.sh <version> <build number> <expected cert SHA-256> [apk dir]
#
# One release key forever (AD-13): every APK must verify and be signed only by the
# expected certificate (colons and case ignored). versionCode must be
# build * 10 + abi (armeabi-v7a 1, arm64-v8a 2, x86_64 3), versionName the tag
# version, and no APK may declare INTERNET (AD-10). apksigner and aapt2 must be on PATH.
set -uo pipefail

if [ $# -lt 3 ] || [ $# -gt 4 ]; then
  echo "Usage: $0 <version> <build number> <expected cert SHA-256> [apk dir]" >&2
  exit 2
fi
version=$1
build_number=$2
apk_dir=${4:-build/app/outputs/flutter-apk}
expected=$(printf '%s' "$3" | tr -d ': ' | tr 'A-F' 'a-f')
if [ -z "$expected" ]; then
  echo "::error::RELEASE_CERT_SHA256 is empty"
  exit 1
fi
work=$(mktemp -d "${RUNNER_TEMP:-${TMPDIR:-/tmp}}/release-apks.XXXXXX")

failed=0
for entry in armeabi-v7a:1 arm64-v8a:2 x86_64:3; do
  abi=${entry%%:*}
  apk=$apk_dir/app-$abi-fdroid-release.apk
  if ! apksigner verify --print-certs "$apk" > "$work/certs.txt"; then
    echo "::error::$abi: apksigner verify failed"
    failed=1
    continue
  fi
  # apksigner may print one line per signature scheme ("V2 Signer: ...",
  # "Signer #1 ..."), so compare the distinct digests.
  digests=$(grep -v 'Source Stamp' "$work/certs.txt" \
    | sed -n 's/.*certificate SHA-256 digest: //p' | tr -d '\r' | tr 'A-F' 'a-f' | sort -u)
  signers=$(printf '%s' "$digests" | grep -c . || true)
  actual=$(printf '%s' "$digests" | tr '\n' ' ' | sed 's/ $//')
  if [ "$signers" != 1 ] || [ "$actual" != "$expected" ]; then
    echo "::error::$abi: signer SHA-256 $actual ($signers signers) does not match RELEASE_CERT_SHA256 $expected"
    failed=1
  fi
  if ! badging=$(aapt2 dump badging "$apk"); then
    echo "::error::$abi: aapt2 dump badging failed"
    failed=1
    continue
  fi
  code=$(printf '%s\n' "$badging" | sed -n "1s/.*versionCode='\([0-9]*\)'.*/\1/p")
  name=$(printf '%s\n' "$badging" | sed -n "1s/.*versionName='\([^']*\)'.*/\1/p")
  want=$((build_number * 10 + ${entry##*:}))
  if [ "$code" != "$want" ]; then
    echo "::error::$abi: versionCode $code, expected $want"
    failed=1
  fi
  if [ "$name" != "$version" ]; then
    echo "::error::$abi: versionName $name, expected $version"
    failed=1
  fi
  if printf '%s\n' "$badging" | grep -Eq "uses-permission(-sdk-23)?: name='android.permission.INTERNET'"; then
    echo "::error::$abi: declares android.permission.INTERNET"
    failed=1
  fi
  echo "$abi: versionCode $code, versionName $name, signer $actual"
done
exit $failed
