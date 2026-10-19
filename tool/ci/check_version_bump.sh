#!/usr/bin/env bash
# Pre-publish check for .github/workflows/release.yml (Story 1.15, AD-13).
#
# Usage: tool/ci/check_version_bump.sh <tag> <build number>
#
# Android installs an update only if its versionCode is higher, so the new
# arm64-v8a versionCode (build * 10 + 2) must be greater than that of the most
# recent earlier GitHub Release. Passes when there is no earlier release. Needs
# GITHUB_REPOSITORY and GH_TOKEN; gh, jq and aapt2 must be on PATH.
set -uo pipefail

if [ $# -ne 2 ]; then
  echo "Usage: $0 <tag> <build number>" >&2
  exit 2
fi
tag=$1
new=$(($2 * 10 + 2))
: "${GITHUB_REPOSITORY:?GITHUB_REPOSITORY must be set}"

if ! releases=$(gh release list --repo "$GITHUB_REPOSITORY" --exclude-drafts --limit 1000 \
    --json tagName,createdAt); then
  echo "::error::Cannot list releases of $GITHUB_REPOSITORY"
  exit 1
fi
previous=$(printf '%s' "$releases" \
  | jq -r --arg tag "$tag" '[.[] | select(.tagName != $tag)] | sort_by(.createdAt) | last | .tagName // empty' \
  | tr -d '\r')
if [ -z "$previous" ]; then
  echo "No earlier release; arm64-v8a versionCode $new"
  exit 0
fi

apk=app-arm64-v8a-fdroid-release.apk
dir=$(mktemp -d "${RUNNER_TEMP:-${TMPDIR:-/tmp}}/previous-release.XXXXXX")
if ! gh release download "$previous" --repo "$GITHUB_REPOSITORY" --pattern "$apk" --dir "$dir"; then
  echo "::error::Release $previous has no $apk to compare versionCode against"
  exit 1
fi
old=$(aapt2 dump badging "$dir/$apk" | sed -n "1s/.*versionCode='\([0-9]*\)'.*/\1/p")
if [ -z "$old" ] || [ "$new" -le "$old" ]; then
  echo "::error::arm64-v8a versionCode $new is not greater than $previous's ${old:-unknown}; bump the pubspec.yaml build number"
  exit 1
fi
echo "arm64-v8a versionCode $new > $previous's $old"
