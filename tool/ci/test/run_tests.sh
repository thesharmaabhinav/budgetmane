#!/usr/bin/env bash
# Tests for the release checks in tool/ci/ (Story 1.15): the "Missing secret",
# "Wrong key" and "No version bump" rows of the spec's I/O matrix, plus the APK
# versionCode, versionName and INTERNET checks.
#
# Usage: bash tool/ci/test/run_tests.sh
#
# Stub apksigner, aapt2, gh (and jq when no real jq is installed) go first on
# PATH; each test sets their output through files in $STUB_DIR. Runs under
# Git Bash on Windows and bash on Ubuntu.
set -uo pipefail

ci_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
root=$(mktemp -d "${TMPDIR:-/tmp}/release-checks-test.XXXXXX")
trap 'rm -rf "$root"' EXIT
bin=$root/bin
mkdir -p "$bin"

# apksigner verify --print-certs <apk>: prints $STUB_DIR/certs.txt.
cat > "$bin/apksigner" <<'STUB'
#!/usr/bin/env bash
[ -f "$STUB_DIR/apksigner_fail" ] && exit 1
cat "$STUB_DIR/certs.txt"
STUB

# aapt2 dump badging <apk>: prints $STUB_DIR/badging-<apk file name>.
cat > "$bin/aapt2" <<'STUB'
#!/usr/bin/env bash
file="$STUB_DIR/badging-$(basename "$3")"
[ -f "$file" ] || exit 1
cat "$file"
STUB

# gh release list ...: prints $STUB_DIR/releases.json.
# gh release download <tag> --repo R --pattern P --dir D: copies
# $STUB_DIR/release-<tag>/P to D/P, or fails when it does not exist.
cat > "$bin/gh" <<'STUB'
#!/usr/bin/env bash
if [ "$1 $2" = "release list" ]; then
  cat "$STUB_DIR/releases.json"
  exit 0
fi
if [ "$1 $2" = "release download" ]; then
  tag=$3
  shift 3
  while [ $# -gt 0 ]; do
    case $1 in
      --pattern) pattern=$2; shift 2 ;;
      --dir) dir=$2; shift 2 ;;
      *) shift ;;
    esac
  done
  src="$STUB_DIR/release-$tag/$pattern"
  [ -f "$src" ] || exit 1
  mkdir -p "$dir"
  cp "$src" "$dir/$pattern"
  exit 0
fi
echo "gh stub: unexpected arguments: $*" >&2
exit 2
STUB

# Without a real jq, a stub prints the previous tag the test expects the filter
# to select ($STUB_DIR/jq_previous). With real jq the filter itself is tested.
if ! command -v jq > /dev/null 2>&1; then
  cat > "$bin/jq" <<'STUB'
#!/usr/bin/env bash
cat > /dev/null
cat "$STUB_DIR/jq_previous" 2>/dev/null || true
STUB
  jq_kind=stub
else
  jq_kind=real
fi
chmod +x "$bin"/*
export PATH="$bin:$PATH"
export GITHUB_REPOSITORY=example/budgetmane
export RUNNER_TEMP=$root

passed=0
failed=0
case_no=0
out=""
code=0

new_case() {
  case_no=$((case_no + 1))
  export STUB_DIR=$root/case-$case_no
  mkdir -p "$STUB_DIR/apks"
}

run() {
  out=$("$@" 2>&1)
  code=$?
}

check() {
  local name=$1 want_code=$2
  shift 2
  local ok=1 needle
  if [ "$want_code" = 0 ] && [ "$code" != 0 ]; then ok=0; fi
  if [ "$want_code" != 0 ] && [ "$code" = 0 ]; then ok=0; fi
  for needle in "$@"; do
    if ! grep -qF -- "$needle" <<< "$out"; then
      ok=0
      echo "    missing: $needle"
    fi
  done
  if [ "$want_code" = 0 ] && grep -q '::error::' <<< "$out"; then ok=0; fi
  if [ $ok = 1 ]; then
    passed=$((passed + 1))
    echo "ok   $name"
  else
    failed=$((failed + 1))
    echo "FAIL $name (exit $code)"
    sed 's/^/    | /' <<< "$out"
  fi
}

# --- check_release_secrets.sh -------------------------------------------------

secret_names=(RELEASE_KEYSTORE_BASE64 RELEASE_KEYSTORE_PASSWORD RELEASE_KEY_ALIAS RELEASE_KEY_PASSWORD)
all_secrets=(
  RELEASE_KEYSTORE_BASE64=a2V5c3RvcmU=
  RELEASE_KEYSTORE_PASSWORD=storepass
  RELEASE_KEY_ALIAS=budgetmane
  RELEASE_KEY_PASSWORD=keypass
  RELEASE_CERT_SHA256=ab:cd
)

run env "${all_secrets[@]}" bash "$ci_dir/check_release_secrets.sh"
check "secrets: all set passes" 0

for name in "${secret_names[@]}"; do
  run env "${all_secrets[@]}" "$name=" bash "$ci_dir/check_release_secrets.sh"
  check "secrets: empty $name fails naming it" 1 "::error::Secret $name is not set"
done

run env "${all_secrets[@]}" RELEASE_CERT_SHA256= bash "$ci_dir/check_release_secrets.sh"
check "secrets: RELEASE_CERT_SHA256 unset fails" 1 \
  "::error::Repository variable RELEASE_CERT_SHA256 is not set"

# --- check_release_apks.sh ----------------------------------------------------

cert=20e6b60fde81c6de393ea9fba5de7ceb42f219350982356f1f21b6293b5646f7
cert_colons=20:E6:B6:0F:DE:81:C6:DE:39:3E:A9:FB:A5:DE:7C:EB:42:F2:19:35:09:82:35:6F:1F:21:B6:29:3B:56:46:F7
other=39059fcf73ff60890dd7b16c2a591bfefa966e3b3af9cb7f9b374f5249d5c32c

# write_apks <version name> <build number> <signer digest...>: three APKs whose
# badging reports build * 10 + abi, and certs.txt listing each digest.
write_apks() {
  local name=$1 build=$2 entry abi
  shift 2
  for entry in armeabi-v7a:1 arm64-v8a:2 x86_64:3; do
    abi=${entry%%:*}
    : > "$STUB_DIR/apks/app-$abi-fdroid-release.apk"
    printf "package: name='com.budgetmane.app' versionCode='%s' versionName='%s' platformBuildVersionName='16'\nsdkVersion:'24'\nuses-permission: name='android.permission.POST_NOTIFICATIONS'\n" \
      "$((build * 10 + ${entry##*:}))" "$name" > "$STUB_DIR/badging-app-$abi-fdroid-release.apk"
  done
  : > "$STUB_DIR/certs.txt"
  local i=1 digest
  for digest in "$@"; do
    printf 'Signer #%s certificate DN: CN=Test\nSigner #%s certificate SHA-256 digest: %s\nV2 Signer: certificate SHA-256 digest: %s\n' \
      "$i" "$i" "$digest" "$digest" >> "$STUB_DIR/certs.txt"
    i=$((i + 1))
  done
}

apks() { run bash "$ci_dir/check_release_apks.sh" "$1" "$2" "$3" "$STUB_DIR/apks"; }

new_case; write_apks 0.1.0 1 "$cert"
apks 0.1.0 1 "$cert"
check "apks: matching cert passes" 0 \
  "armeabi-v7a: versionCode 11" "arm64-v8a: versionCode 12" "x86_64: versionCode 13"

new_case; write_apks 0.1.0 1 "$cert"
apks 0.1.0 1 "$cert_colons"
check "apks: matching cert with colons and upper case passes" 0

new_case; write_apks 0.1.0 1 "$(tr 'a-f' 'A-F' <<< "$cert")"
apks 0.1.0 1 "$cert"
check "apks: upper-case apksigner digest passes" 0

new_case; write_apks 0.1.0 1 "$other"
apks 0.1.0 1 "$cert"
check "apks: wrong cert fails with both fingerprints" 1 \
  "::error::arm64-v8a: signer SHA-256 $other (1 signers) does not match RELEASE_CERT_SHA256 $cert"

new_case; write_apks 0.1.0 1 "$cert" "$other"
apks 0.1.0 1 "$cert"
check "apks: two distinct signers fail" 1 "(2 signers) does not match"

new_case; write_apks 0.1.0 1 "$cert"
apks 0.1.0 1 ""
check "apks: empty expected cert fails" 1 "::error::RELEASE_CERT_SHA256 is empty"

new_case; write_apks 0.1.0 1 "$cert"; touch "$STUB_DIR/apksigner_fail"
apks 0.1.0 1 "$cert"
check "apks: unverifiable signature fails" 1 "::error::armeabi-v7a: apksigner verify failed"

new_case; write_apks 0.1.0 1 "$cert"
apks 0.1.0 2 "$cert"
check "apks: wrong versionCode fails" 1 \
  "::error::armeabi-v7a: versionCode 11, expected 21" \
  "::error::arm64-v8a: versionCode 12, expected 22" \
  "::error::x86_64: versionCode 13, expected 23"

new_case; write_apks 0.1.0 1 "$cert"
apks 0.2.0 1 "$cert"
check "apks: wrong versionName fails" 1 "::error::arm64-v8a: versionName 0.1.0, expected 0.2.0"

new_case; write_apks 0.1.0 1 "$cert"
echo "uses-permission: name='android.permission.INTERNET'" \
  >> "$STUB_DIR/badging-app-x86_64-fdroid-release.apk"
apks 0.1.0 1 "$cert"
check "apks: INTERNET fails" 1 "::error::x86_64: declares android.permission.INTERNET"

new_case; write_apks 0.1.0 1 "$cert"
echo "uses-permission-sdk-23: name='android.permission.INTERNET'" \
  >> "$STUB_DIR/badging-app-arm64-v8a-fdroid-release.apk"
apks 0.1.0 1 "$cert"
check "apks: INTERNET (uses-permission-sdk-23) fails" 1 \
  "::error::arm64-v8a: declares android.permission.INTERNET"

# --- check_version_bump.sh ----------------------------------------------------

# previous_release <tag> <arm64 versionCode>: an earlier release with that APK.
previous_release() {
  mkdir -p "$STUB_DIR/release-$1"
  : > "$STUB_DIR/release-$1/app-arm64-v8a-fdroid-release.apk"
  printf "package: name='com.budgetmane.app' versionCode='%s' versionName='x'\n" "$2" \
    > "$STUB_DIR/badging-app-arm64-v8a-fdroid-release.apk"
}

bump() { run bash "$ci_dir/check_version_bump.sh" "$1" "$2"; }

new_case; echo '[]' > "$STUB_DIR/releases.json"
bump v0.1.0 1
check "bump: no earlier release passes" 0 "No earlier release; arm64-v8a versionCode 12"

new_case
echo '[{"tagName":"v0.1.0","createdAt":"2026-10-18T10:00:00Z"}]' > "$STUB_DIR/releases.json"
bump v0.1.0 1
check "bump: only this tag's own release counts as none" 0 "No earlier release"

new_case
echo '[{"tagName":"v0.2.0","createdAt":"2026-10-19T10:00:00Z"},{"tagName":"v0.1.0","createdAt":"2026-10-18T10:00:00Z"}]' \
  > "$STUB_DIR/releases.json"
echo v0.2.0 > "$STUB_DIR/jq_previous"
previous_release v0.2.0 22
bump v0.3.0 2
check "bump: earlier code equal fails with both codes" 1 \
  "::error::arm64-v8a versionCode 22 is not greater than v0.2.0's 22"

new_case
echo '[{"tagName":"v0.2.0","createdAt":"2026-10-19T10:00:00Z"}]' > "$STUB_DIR/releases.json"
echo v0.2.0 > "$STUB_DIR/jq_previous"
previous_release v0.2.0 32
bump v0.3.0 2
check "bump: earlier code higher fails with both codes" 1 \
  "::error::arm64-v8a versionCode 22 is not greater than v0.2.0's 32"

new_case
echo '[{"tagName":"v0.1.0","createdAt":"2026-10-18T10:00:00Z"},{"tagName":"v0.2.0","createdAt":"2026-10-19T10:00:00Z"}]' \
  > "$STUB_DIR/releases.json"
echo v0.2.0 > "$STUB_DIR/jq_previous"
previous_release v0.2.0 22
bump v0.3.0 3
check "bump: earlier code lower passes (newest release compared)" 0 \
  "arm64-v8a versionCode 32 > v0.2.0's 22"

new_case
echo '[{"tagName":"v0.2.0","createdAt":"2026-10-19T10:00:00Z"}]' > "$STUB_DIR/releases.json"
echo v0.2.0 > "$STUB_DIR/jq_previous"
bump v0.3.0 3
check "bump: earlier release without an arm64 APK fails" 1 \
  "::error::Release v0.2.0 has no app-arm64-v8a-fdroid-release.apk"

echo
echo "$passed passed, $failed failed (jq: $jq_kind)"
[ "$failed" = 0 ]
