---
status: blocked
---

# BMad Build Auto Result

Status: blocked
Blocking condition: dirty working tree — `pubspec.lock` has an uncommitted change (`sqlite3` flipped from `dependency: "direct main"` to `dependency: transitive`, although `pubspec.yaml` still lists `sqlite3: ^3.7.1` directly). The run is also on `main`, while earlier stories were each built on their own `Story-X.Y-...` branch.

To unblock: discard the stray lock change (`git checkout -- pubspec.lock`, or run `flutter pub get` on `main` and confirm it leaves the lock unchanged), create a branch such as `Story-6.5-Restore-from-onboarding`, then re-run `/bmad-build-auto 6-5-restore-from-onboarding`.
