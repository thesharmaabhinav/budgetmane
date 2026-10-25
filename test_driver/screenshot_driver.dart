// Writes each screenshot `integration_test/store_screenshots_test.dart` takes
// to the F-Droid store listing. Run command: see that test's header.
import 'dart:io';

import 'package:integration_test/integration_test_driver_extended.dart';

const _dir = 'fastlane/metadata/android/en-US/images/phoneScreenshots';

Future<void> main() => integrationDriver(
  onScreenshot: (name, bytes, [args]) async {
    final file = File('$_dir/$name.png');
    file.parent.createSync(recursive: true);
    await file.writeAsBytes(bytes);
    return true;
  },
);
