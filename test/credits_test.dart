// Every file under assets/ must be credited by path in CREDITS.md.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final credits = File('CREDITS.md').readAsStringSync();

  test('CREDITS.md names every file under assets/ as a `path`', () {
    final files =
        Directory('assets')
            .listSync(recursive: true)
            .whereType<File>()
            .map((f) => f.path.replaceAll(r'\', '/'))
            .toList()
          ..sort();
    expect(files, isNotEmpty);
    final missing = [
      for (final path in files)
        if (!credits.contains('`$path`')) path,
    ];
    expect(missing, isEmpty, reason: 'not named in CREDITS.md: $missing');
  });

  /// The text of the `## [heading]` section, up to the next `## ` heading.
  String section(String heading) {
    final start = credits.indexOf('## $heading');
    expect(start, isNot(-1), reason: 'no "## $heading" section');
    final next = credits.indexOf('\n## ', start + 1);
    return credits.substring(start, next == -1 ? credits.length : next);
  }

  test('CREDITS.md names Nunito (OFL) and Phosphor (MIT)', () {
    final fonts = section('Fonts');
    expect(fonts, contains('Nunito'));
    expect(fonts, contains('SIL Open Font License 1.1'));
    final icons = section('Icons');
    expect(icons, contains('Phosphor'));
    expect(icons, contains('MIT'));
  });
}
