<!-- bmad:context -->
<!-- Verified 2026-10-16 against 68ee507. Managed by bmad-project-context; edits inside this block are replaced on refresh. Keep anything you want preserved outside the markers. -->

## BudgetMane

Offline, gamified budget tracker for Android: Flutter 3.47.7, drift, Riverpod, gen-l10n, single `fdroid` flavor. Built story by story with BMAD; planning lives in `BudgetBmad/_bmad-output/`. The architecture spine `BudgetBmad/_bmad-output/planning-artifacts/architecture/architecture-BudgetMane-2026-10-15/ARCHITECTURE-SPINE.md` is binding (AD-1 to AD-13); read the AD a change touches before writing it.

## Policy

- Never modify `BudgetBmad/`, `.claude/`, `graphify-out/` or `budgetmane.code-workspace` as part of app work; only BMAD workflows write `BudgetBmad/_bmad-output/`.
- Treat `../GymMane` and `../kharcha` as read-only references; port code into this repo, keep GymMane's GPLv3 headers, and credit reused work in `CREDITS.md`.
- Never add `INTERNET` to a release manifest or any dependency that needs network at runtime; bundle fonts and art as assets. Only the debug and profile manifests keep `INTERNET`.
- Never add `sqlite3_flutter_libs` as a direct dependency; the transitive `0.6.0+eol` stub from `drift_flutter` in `pubspec.lock` is accepted.
- Never commit `key.properties` or keystores; release signing comes from GitHub Secrets.
- Every schema change bumps drift `schemaVersion` and goes through `dart run drift_dev make-migrations`; never drop or recreate a table in place.
- Commit generated files (`lib/l10n/app_localizations*.dart`, `*.g.dart`); regenerate them, never hand-edit or hand-merge them.

## Where things are

- Story specs, `sprint-status.yaml` and `deferred-work.md`: `BudgetBmad/_bmad-output/implementation-artifacts/`
- Epics: `BudgetBmad/_bmad-output/planning-artifacts/epics/`
- Award ids, XP and level numbers: `BudgetBmad/_bmad-output/specs/spec-budgetmane/game-catalog.md` is the authority.

## Running and verifying

- Use Flutter 3.47.7; check `flutter --version` before diagnosing a build failure.
- After editing `lib/l10n/app_en.arb`, run `flutter gen-l10n` and commit the output; it goes to `lib/l10n/`, not the default synthetic package.
- Run `flutter analyze` (zero issues) and `flutter test` before marking a story done; no CI runs them yet.

## Conventions that differ from defaults

- `domain/` imports no Flutter, drift, Riverpod or `dart:io`; `ui/` imports only `domain/**/model/`, `state/`, Flutter and `l10n/` (AD-1).
- HP, totals, XP, level, streak, carry and award maths live only in `domain/**/rules/` and are never persisted; recompute from the ledger (AD-2).
- Each table has one owning repository in `lib/data/`; a multi-table write is one command in `lib/state/commands/` inside a single `db.transaction`; repositories never call each other (AD-3).
- Money is `Money(int amountMinor, String currency)`, never `double` or a bare `int`; never sum across currencies (AD-4).
- No string literals in `ui/`; all user text goes through `AppLocalizations`.
- Inject a `Clock` instead of calling `DateTime.now()` in `domain/`; tests use a fixed clock.

## Known pitfalls

- The agent permission policy blocks file deletions; list the paths and ask the human to `git rm` them, never work around the block.

<!-- /bmad:context -->
