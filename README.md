# BudgetMane

An offline, gamified budget tracker for Android. Log spending in any currency,
watch budgets as health bars and level up for staying on track. BudgetMane
never touches the network: no accounts, no telemetry, no `INTERNET` permission.

## Build

Requires Flutter 3.47.7 and the Android SDK (API 36).

```sh
flutter pub get --enforce-lockfile
flutter test
flutter build apk --debug --flavor fdroid
```

## License

GPLv3 (see `LICENSE`). Third-party work is credited in `CREDITS.md`.
