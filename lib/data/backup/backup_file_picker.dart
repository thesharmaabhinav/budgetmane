import 'package:file_picker/file_picker.dart';

/// Lets the user pick a backup zip to restore.
abstract interface class BackupFilePicker {
  /// Opens the system file picker and copies the picked file to
  /// [destinationPath]. Completes `true` when a file was copied and `false`
  /// when the user cancelled; throws when the platform fails.
  Future<bool> pickZip(String destinationPath);
}

/// [BackupFilePicker] over `file_picker`.
final class PluginBackupFilePicker implements BackupFilePicker {
  const PluginBackupFilePicker();

  @override
  Future<bool> pickZip(String destinationPath) async {
    // Any type: a zip shared from another app can lose its MIME type.
    final picked = await FilePicker.pickFile(type: FileType.any);
    if (picked == null) return false;
    // Copies a `content://` pick, which has no readable path.
    await picked.xFile.saveTo(destinationPath);
    return true;
  }
}
