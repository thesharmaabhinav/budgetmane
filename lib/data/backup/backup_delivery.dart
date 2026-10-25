import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:share_plus/share_plus.dart';

/// Hands a finished backup zip to the user.
///
/// Each method completes `true` when the delivery completed, or when its
/// outcome is unknown after the sheet opened, and `false` when the user
/// cancelled it; it throws when the platform fails.
abstract interface class BackupDelivery {
  /// Opens the share sheet with the zip at [path], named [name].
  Future<bool> share(String path, String name);

  /// Opens the system save dialog for the zip at [path], suggesting [name].
  Future<bool> save(String path, String name);
}

/// [BackupDelivery] over `share_plus` and `file_picker`.
final class PluginBackupDelivery implements BackupDelivery {
  const PluginBackupDelivery();

  static const String _mimeType = 'application/zip';

  @override
  Future<bool> share(String path, String name) async {
    final result = await SharePlus.instance.share(
      ShareParams(
        files: [XFile(path, name: name, mimeType: _mimeType)],
      ),
    );
    // share_plus returns `unavailable` only when the sheet opened without a
    // result callback, so the outcome is unknown; it counts as done.
    return result.status != ShareResultStatus.dismissed;
  }

  @override
  Future<bool> save(String path, String name) async {
    // The picker writes bytes; backups here are a few MB at most.
    final bytes = await File(path).readAsBytes();
    final uri = await FilePicker.saveFile(
      fileName: name,
      bytes: bytes,
      mimeType: _mimeType,
    );
    return uri != null;
  }
}
