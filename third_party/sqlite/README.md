# SQLite amalgamation

`sqlite3.c` and `sqlite3.h` are copied unchanged from the SQLite 3.54.0
amalgamation. The Android build compiles them through the `sqlite3` package's
build hook (`hooks.user_defines.sqlite3` in `pubspec.yaml`), so no prebuilt
SQLite binary is downloaded or shipped. See `docs/spikes/fdroid-repro.md`.

| Field | Value |
|-------|-------|
| Version | 3.54.0 (the version `package:sqlite3` 3.7.1 bundles) |
| Source ID | `2026-10-09 15:46:58 be8d059e9a49089ab2dce5ed26dd87aaf598fdc5fbe0b107c0dd758464bcd5e3` |
| URL | <https://sqlite.org/2026/sqlite-amalgamation-3540000.zip> |
| SHA3-256 of the zip | `7b670a62fdfbd672b75fef004cb703c8a3e87d3a5cc7d675b4a08337004a2d93` |
| SHA3-256 of `sqlite3.c` | `8efd453d08a7cfc4c79de5923153036cdc4dcaa254d4f1e617be6a2a98828f9e` |
| SHA3-256 of `sqlite3.h` | `d5af5943eaac5da8fbc5cbc6345830969cfcc23d53a909a164601839cb575637` |
| License | Public domain (<https://sqlite.org/copyright.html>) |

The `sqlite3.c` hash matches the one published in the release notes,
<https://sqlite.org/releaselog/3_54_0.html>. The zip and `sqlite3.h` hashes
were computed locally with `openssl dgst -sha3-256` on the downloaded file.

To verify:

```sh
openssl dgst -sha3-256 third_party/sqlite/sqlite3.c third_party/sqlite/sqlite3.h
```

`.gitattributes` marks both files `-text` so Git never rewrites their line
endings. When `package:sqlite3` is upgraded, replace both files with the
amalgamation of the SQLite version that release bundles and update this table.
