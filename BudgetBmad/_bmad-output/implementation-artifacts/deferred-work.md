# Deferred Work

- source_spec: `spec-1-1-bootstrap-the-flutter-android-project.md`
  summary: Turn off Android Auto Backup (`android:allowBackup="false"` or data-extraction rules that exclude the database) when the drift ledger lands.
  evidence: The main manifest leaves Auto Backup at its default (on), which would copy the ledger to Google Drive and break the offline promise; there is no app data yet in Story 1.1.
- source_spec: `spec-1-1-bootstrap-the-flutter-android-project.md`
  summary: Have CI build the `fdroid` release and fail if the merged manifest contains `android.permission.INTERNET`.
  evidence: Debug and profile manifests add INTERNET and plugins merge their own manifests; no test or workflow checks the release manifest. Belongs to Story 1.2 (CI guardrails).
