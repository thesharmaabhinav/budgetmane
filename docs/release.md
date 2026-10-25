# Releasing BudgetMane

Releases are built and published by `.github/workflows/release.yml` when a
`v<semver>` tag is pushed (AD-13). Every release is signed with one release
key, forever: an APK signed with another key cannot install over an earlier
one, so losing the key means users must uninstall (and lose their data) to
upgrade. Back the keystore and its passwords up somewhere safe and offline.

## 1. Create the release keystore (once)

```sh
keytool -genkeypair -v \
  -keystore budgetmane-release.jks \
  -alias budgetmane \
  -keyalg RSA -keysize 4096 -validity 10000 \
  -dname "CN=BudgetMane"
```

keytool's default keystore type is PKCS12, which does not support a key
password different from the store password. Use one password for both, and
set `RELEASE_KEY_PASSWORD` equal to `RELEASE_KEYSTORE_PASSWORD`, or the first
release fails to sign.

Keep `budgetmane-release.jks` outside the repository. Never commit a keystore,
`android/key.properties` or a password; both file types are gitignored in
`android/.gitignore`.

Read the certificate's SHA-256 fingerprint:

```sh
keytool -list -v -keystore budgetmane-release.jks -alias budgetmane | grep 'SHA256:'
```

## 2. Configure the repository (once)

In GitHub, **Settings → Secrets and variables → Actions**:

| Kind | Name | Value |
|------|------|-------|
| Secret | `RELEASE_KEYSTORE_BASE64` | `base64 -w0 budgetmane-release.jks` (on macOS: `base64 -i budgetmane-release.jks`) |
| Secret | `RELEASE_KEYSTORE_PASSWORD` | the keystore password |
| Secret | `RELEASE_KEY_ALIAS` | the key alias (`budgetmane` above) |
| Secret | `RELEASE_KEY_PASSWORD` | the key password; for a PKCS12 keystore (keytool's default) it must equal `RELEASE_KEYSTORE_PASSWORD` |
| Variable | `RELEASE_CERT_SHA256` | the certificate SHA-256 from step 1 (colons and case are ignored) |

The build job fails before building if any of the four secrets or the
variable is empty, and after building if any APK's signer is not
`RELEASE_CERT_SHA256`. Never change the variable to a new key.

## 3. Bump `pubspec.yaml`

Set `version:` to `<name>+<build>`, for example `0.2.0+2`:

- `<name>` is the release version and must equal the tag without `v`
  (the build never passes `--build-name`, so the APK's versionName comes from
  here).
- `<build>` must be higher than the previous release's build number. Each APK's
  versionCode is `build × 10 + abi` (`armeabi-v7a` 1, `arm64-v8a` 2,
  `x86_64` 3); the publish job fails if the new `arm64-v8a` versionCode is not
  greater than the previous release's.

In the same change, update the F-Droid listing and recipe for the new build
(`test/tool/fdroid_metadata_test.dart` fails until both match `pubspec.yaml`):

- Replace `fastlane/metadata/android/en-US/changelogs/` with exactly three
  files, `<build×10+1>.txt`, `<build×10+2>.txt` and `<build×10+3>.txt` (for
  build `2`: `21.txt`, `22.txt`, `23.txt`), each at most 500 characters.
- In `metadata/com.budgetmane.app.yml`, set each `Builds` entry's
  `versionName`, `versionCode` (`build × 10 + abi`) and `commit`
  (`v<name>`), and set `CurrentVersion` to `<name>` and
  `CurrentVersionCode` to `build × 10 + 3`. F-Droid's own copy updates
  itself from the tag (`AutoUpdateMode`); the repo copy is the reference.

Merge the bump to `main`.

## 4. Tag and push

```sh
git checkout main
git pull
git tag v0.2.0
git push origin v0.2.0
```

Tag rules (checked by `tool/release_tag.dart`):

- `v<major>.<minor>.<patch>` with an optional `-<pre-release>` suffix, for
  example `v0.2.0` or `v1.2.3-rc.1`; no leading zeros and no `+build` part.
- The tag without `v` must equal the pubspec version name.
- `v0.x` tags and tags with a suffix are published as GitHub pre-releases with
  the notes "Pre-release: may require reinstall; data may not carry over".
  `v1.0.0` and later stable tags are full releases with empty notes, to fill in
  by hand.

The workflow then runs analyze and tests, builds
`app-{armeabi-v7a,arm64-v8a,x86_64}-fdroid-release.apk` with the command from
`docs/spikes/fdroid-repro.md`, checks the native libraries, signatures,
versionCodes and permissions, and publishes the release. It also uploads the
`--split-debug-info` symbols as the `release-symbols` artifact (kept 90 days).

`build.yml` also runs its reproducibility jobs (`repro-build`, `repro-compare`)
on the tag push. They run in parallel with `release.yml` and do not gate it:
the release can be published while they are still running, or even if they
fail. Before announcing a release, check that `repro-compare` passed for the
tag; if it failed, investigate (see its `diffoscope` artifact) before
announcing.

To retry a failed release, fix the cause on `main`. If `gh release create`
already ran (fully or with a partial upload), delete the release and its tag;
otherwise delete only the tag. Then tag again:

```sh
gh release delete v0.2.0 --cleanup-tag --yes   # only if the release exists
git push --delete origin v0.2.0                # if the tag is still on GitHub
git tag -d v0.2.0
```

## 5. Check install-over on a device (manual)

CI cannot install on a device, so after each release:

1. Have the previous release installed on a phone, with some transactions.
2. Download the new `app-arm64-v8a-fdroid-release.apk` from the release and
   install it over the old one (`adb install -r <apk>` or the phone's
   installer). It must install without uninstalling.
3. Open the app and check the transactions are still there.

## 6. F-Droid

F-Droid builds BudgetMane from source with the recipe
`metadata/com.budgetmane.app.yml` and publishes its build only if it matches
the GitHub Release APKs (reproducible build, AD-13): each build entry names
its release APK in `binary:`, and `AllowedAPKSigningKeys` pins the release
certificate. The first submission is Story 6.6. `fdroid build` needs Linux
(F-Droid's build runs in a Linux VM or container) and a pushed `v<name>` tag
with its GitHub Release.

1. **Pin the certificate (once).** Replace the `RELEASE_CERT_SHA256` marker
   in `AllowedAPKSigningKeys` with the release certificate's SHA-256 from
   section 1, lowercase and without colons (the value of the
   `RELEASE_CERT_SHA256` repository variable, normalised):

   ```sh
   keytool -list -v -keystore budgetmane-release.jks -alias budgetmane \
     | sed -n 's/^.*SHA256: //p' | tr -d ':' | tr 'A-F' 'a-f'
   ```

   Until then `fdroid lint` and `fdroid readmeta` reject the marker, by
   design. Story 6.6 replaces it.
2. **Set up fdroidserver.** On Linux, check out
   [`fdroiddata`](https://gitlab.com/fdroid/fdroiddata), install
   fdroidserver (for example `pip install fdroidserver` in a venv), and copy
   the recipe to `fdroiddata/metadata/com.budgetmane.app.yml`.
3. **Lint.** In `fdroiddata`:

   ```sh
   fdroid readmeta
   fdroid lint com.budgetmane.app
   fdroid rewritemeta com.budgetmane.app   # must leave the file unchanged
   ```

4. **Build.** In `fdroiddata`, with the release tag pushed, build in
   fdroidserver's buildserver VM, where the `sudo:` step runs:

   ```sh
   fdroid build --server -v -l com.budgetmane.app
   ```

   The `sudo:` step (the bind mount onto
   `/home/runner/work/budgetmane/budgetmane`) runs only on F-Droid's build
   server. A plain local `fdroid build` skips it with a warning, builds at
   other paths and cannot reproduce the release APKs.
5. **Compare.** Check F-Droid's unsigned APK against the release APK of the
   same ABI:

   ```sh
   apksigcopier compare --unsigned app-arm64-v8a-fdroid-release.apk \
     unsigned/com.budgetmane.app_<versionCode>.apk
   ```

   It must report no difference for each ABI. On a mismatch, run
   `diffoscope` on the pair and fix the cause before submitting.
6. **Submit.** Open a merge request on `fdroiddata` adding the recipe
   (Story 6.6). Later releases need no merge request: F-Droid's checkupdates
   picks up each `v<name>` tag.

## Schema changes

From `v1.0.0` on, users' data must survive every upgrade (AD-12):

- Every table change bumps drift's `schemaVersion` and goes through
  `dart run drift_dev make-migrations`, which writes a step migration, a
  committed schema snapshot and a generated migration test. Never drop or
  recreate a table in place.
- A backup records its `schemaVersion`. Any newer app must open a backup
  from an older schema (restore migrates it), so a release may never remove
  the migration path from an earlier released schema.

## Store screenshots and icon

The Fastlane listing lives in `fastlane/metadata/android/en-US/`.

- **Screenshots** (`images/phoneScreenshots/1.png` to `4.png`: Home, Budget
  detail, Inbox, Awards) come from the real app over seeded demo data. Start
  the `Pixel_5` AVD, then:

  ```sh
  flutter drive --profile -d <emulator id> \
    --driver=test_driver/screenshot_driver.dart \
    --target=integration_test/store_screenshots_test.dart
  ```

  It uses a throwaway `store_screenshots` database, never the real ledger.
  Open each PNG and check it shows the right screen, with no debug banner
  or overflow. Re-run after a visible UI change.
  Run it only on a dedicated AVD, never on a device holding a real BudgetMane
  install: it installs over `com.budgetmane.app`.
- **Icon** (`images/icon.png` and the launcher mipmaps): see
  `tool/app_icon/README.md`.

## Local builds

Without `android/key.properties`, release builds are signed with the debug key
and still get the per-ABI versionCodes. To try release signing locally, write
`android/key.properties` (never commit it):

```properties
storeFile=/absolute/path/to/budgetmane-release.jks
storePassword=...
keyAlias=budgetmane
keyPassword=...
```

On Windows, write each backslash in `storeFile` as `\\` (or use forward
slashes). A missing property or keystore file fails the build with a message
naming it.
