import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// The real asset bundle, except that every badge fails to load, as a
/// missing asset would.
class MissingBadgeArtBundle extends CachingAssetBundle {
  @override
  Future<ByteData> load(String key) => key.startsWith('assets/badges/')
      ? Future.error(FlutterError('missing asset $key'))
      : rootBundle.load(key);
}

/// [child] with no badge art, so `AwardMedal` shows its placeholder.
Widget withoutBadgeArt(Widget child) =>
    DefaultAssetBundle(bundle: MissingBadgeArtBundle(), child: child);

/// Lets the failed art loads land, so the placeholder is built.
Future<void> settleBadgeArt(WidgetTester tester) async {
  for (var i = 0; i < 3; i++) {
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pump();
  }
}
