#!/usr/bin/env bash
# Release signing preflight for .github/workflows/release.yml (Story 1.15, AD-13).
# Fails before any build work when a signing secret or the pinned certificate
# variable is empty. Reads them from the environment:
#   RELEASE_KEYSTORE_BASE64, RELEASE_KEYSTORE_PASSWORD, RELEASE_KEY_ALIAS,
#   RELEASE_KEY_PASSWORD (secrets) and RELEASE_CERT_SHA256 (repository variable).
set -uo pipefail

missing=0
for name in RELEASE_KEYSTORE_BASE64 RELEASE_KEYSTORE_PASSWORD RELEASE_KEY_ALIAS RELEASE_KEY_PASSWORD; do
  if [ -z "${!name:-}" ]; then
    echo "::error::Secret $name is not set"
    missing=1
  fi
done
if [ -z "${RELEASE_CERT_SHA256:-}" ]; then
  echo "::error::Repository variable RELEASE_CERT_SHA256 is not set"
  missing=1
fi
exit $missing
