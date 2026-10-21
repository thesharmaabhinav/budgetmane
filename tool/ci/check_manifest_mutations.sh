#!/usr/bin/env bash
# AD-10 mutation test for the Gradle release-manifest check (verify<Variant>Permissions in
# android/app/build.gradle.kts). Each mutation below must fail the release build with the
# check's message; a mutation that builds means a check stopped biting. It also proves
# that `src/noNotify/` compiles, by adding a throwaway `play` flavor outside notifyFlavors.
#
# Run from android/ after `flutter build apk --config-only`. Every mutated file is
# restored from a copy afterwards (also on failure), so it is safe in a dirty tree.
#
# Usage: ../tool/ci/check_manifest_mutations.sh [gradle task, default :app:assembleRelease]
set -euo pipefail

task=${1:-:app:assembleRelease}
work=$(mktemp -d "${RUNNER_TEMP:-${TMPDIR:-/tmp}}/manifest-mutations.XXXXXX")

main_manifest=app/src/main/AndroidManifest.xml
notify_manifest=app/src/notify/AndroidManifest.xml
extraction_rules=app/src/main/res/xml/data_extraction_rules.xml
backup_rules=app/src/main/res/xml/backup_rules.xml
gradle_file=app/build.gradle.kts
files=("$main_manifest" "$notify_manifest" "$extraction_rules" "$backup_rules" "$gradle_file")

for f in "${files[@]}"; do
  test -f "$f"
  mkdir -p "$work/backup/$(dirname "$f")"
  cp "$f" "$work/backup/$f"
done

restore() {
  for f in "${files[@]}"; do
    cp "$work/backup/$f" "$f"
  done
}
trap restore EXIT

# Runs $task with the current mutation; it must fail and its log must contain the
# check's header and every further argument (fixed strings).
expect_fail() {
  local name=$1
  shift
  local log="$work/$name.log"
  echo "Mutation: $name"
  if ./gradlew "$task" > "$log" 2>&1; then
    echo "::error::$task passed with mutation '$name'"
    exit 1
  fi
  if ! grep -q "manifest breaks AD-10" "$log"; then
    echo "::error::mutation '$name' failed for another reason:"
    tail -n 40 "$log"
    exit 1
  fi
  for expected in "$@"; do
    if ! grep -qF -- "$expected" "$log"; then
      echo "::error::mutation '$name' log lacks: $expected"
      tail -n 40 "$log"
      exit 1
    fi
  done
  restore
}

manifest_tag='<manifest xmlns:android="http://schemas.android.com/apk/res/android">'

# INTERNET and every SMS permission, in any flavor.
for permission in INTERNET READ_SMS RECEIVE_SMS; do
  sed -i "s|$manifest_tag|&<uses-permission android:name=\"android.permission.$permission\"/>|" "$main_manifest"
  grep -q "android.permission.$permission" "$main_manifest"
  expect_fail "$permission" "android.permission.$permission" "fdroidRelease manifest"
done

# Platform backup: a missing attribute, a missing section, a missing exclude.
sed -i '/android:dataExtractionRules=/d' "$main_manifest"
expect_fail no-extraction-rules "without android:dataExtractionRules"

sed -i '/<device-transfer>/,/<\/device-transfer>/d' "$extraction_rules"
expect_fail no-device-transfer "no <device-transfer> section"

sed -i '/<cross-platform-transfer/,/<\/cross-platform-transfer>/{/domain="database"/d}' "$extraction_rules"
expect_fail missing-exclude '<cross-platform-transfer> has no <exclude domain="database"'

sed -i '/domain="root"/d' "$backup_rules"
expect_fail missing-full-backup-exclude '<full-backup-content> has no <exclude domain="root"'

sed -i 's/android:allowBackup="false"/android:allowBackup="true"/' "$main_manifest"
expect_fail allow-backup 'without android:allowBackup="false"'

# A notify flavor without the SENDTO smsto <queries> entry.
sed -i '/<queries>/,/<\/queries>/d' "$notify_manifest"
expect_fail no-sendto-query "android.intent.action.SENDTO"

# The SENDTO entry without its smsto data scheme.
sed -i '/android:scheme="smsto"/d' "$notify_manifest"
expect_fail no-smsto-scheme "android.intent.action.SENDTO with scheme smsto"

# A flavor outside notifyFlavors: it builds with src/noNotify/, and fails once it
# declares the listener.
add_play_flavor() {
  sed -i 's|^\( *\)create("fdroid") {|\1create("play") { dimension = "distribution" }\n&|' "$gradle_file"
  grep -q 'create("play")' "$gradle_file"
}
add_play_flavor
echo "noNotify build: :app:assemblePlayRelease"
if ! ./gradlew :app:assemblePlayRelease > "$work/play.log" 2>&1; then
  echo "::error::a flavor outside notifyFlavors (src/noNotify/) does not build"
  tail -n 60 "$work/play.log"
  exit 1
fi
restore

add_play_flavor
sed -i 's|<application|&\n        xmlns:tools="http://schemas.android.com/tools"|' "$main_manifest"
sed -i 's|</application>|<service android:name="com.budgetmane.app.notify.BankSmsListener" android:exported="false" android:permission="android.permission.BIND_NOTIFICATION_LISTENER_SERVICE" tools:ignore="MissingClass"/>\n&|' "$main_manifest"
grep -q BIND_NOTIFICATION_LISTENER_SERVICE "$main_manifest"
expect_fail listener-outside-notify "notification listener" "playRelease manifest"

echo "Every manifest mutation failed the release build."
