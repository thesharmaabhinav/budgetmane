---
status: blocked
---

# BMad Build Auto Result

Status: blocked
Blocking condition: branch mismatch. The working tree is clean, but the run is on `main`, and every earlier story was built on its own `Story-X.Y-...` branch (e.g. `Story-6.5-Restore-from-onboarding`).

To unblock: create a branch such as `Story-6.6-v1.0.0-release-and-F-Droid-submission` from an up-to-date `main`, then re-run `/bmad-build-auto story 6.6`.

Note for the re-run: most of Story 6.6's acceptance criteria cannot be met by an unattended run, and need a human:
- the manual SPEC success-signal scenario on an Android 13+ phone plus a second device (or the `adb emu sms send` emulator fallback), with the result recorded in `docs/release.md`;
- pushing the `v1.0.0` tag so `release.yml` publishes a non-pre-release GitHub Release;
- opening the merge request to `fdroiddata` and getting it through F-Droid's CI.

An automated run can only prepare the repo-side parts: the `v1.0.0` changelog under `fastlane/metadata/android/**`, pointing `metadata/<applicationId>.yml` at the `v1.0.0` tag, a check that `release.yml` does not mark `v1.0.0` as a pre-release, a CI guard that fails a table change without a drift step migration, schema snapshot and generated migration test, an `adb emu sms send` fixture script, and a results template in `docs/release.md`. Consider limiting the story to those parts, or running it with `/bmad-build` interactively.
