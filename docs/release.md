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
