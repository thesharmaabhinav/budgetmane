import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Material's icon set, as `Icons.x` or `Icons .x`, but not `PhosphorIcons.x`.
final _materialIcons = RegExp(r'(?<![A-Za-z0-9_])Icons\s*\.');

/// Cupertino's icon set.
final _cupertinoIcons = RegExp(r'CupertinoIcons\s*\.');

/// Emoji and pictograph blocks, plus the emoji variation selector.
bool _isEmoji(int rune) =>
    (rune >= 0x1F000 && rune <= 0x1FAFF) ||
    (rune >= 0x2300 && rune <= 0x23FF) ||
    (rune >= 0x2600 && rune <= 0x27BF) ||
    (rune >= 0x2B00 && rune <= 0x2BFF) ||
    rune == 0xFE0F ||
    rune == 0x200D;

List<String> scan(String path, String source) => [
  if (_materialIcons.hasMatch(source)) '$path uses Material Icons.',
  if (_cupertinoIcons.hasMatch(source)) '$path uses CupertinoIcons.',
  if (source.contains('MaterialIcons')) '$path uses MaterialIcons glyphs',
  for (final rune in source.runes)
    if (_isEmoji(rune))
      '$path contains emoji U+${rune.toRadixString(16).toUpperCase()}',
];

void main() {
  test('the scanner catches Icons. and emoji but not Phosphor', () {
    expect(scan('a', 'Icon(Icons.add)'), hasLength(1));
    expect(scan('a', 'Text("\u{1F600}")'), hasLength(1));
    expect(scan('a', 'Text("\u{23F0}")'), hasLength(1));
    expect(scan('a', 'Icon(CupertinoIcons.add)'), hasLength(1));
    expect(
      scan('a', "IconData(0xe145, fontFamily: 'MaterialIcons')"),
      hasLength(1),
    );
    expect(scan('a', 'PhosphorIconsRegular.plus; PhosphorIcons.plus'), isEmpty);
  });

  test('lib/ui has no Material Icons and no emoji', () {
    final files = Directory('lib/ui')
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart'))
        .toList();
    expect(files, isNotEmpty);
    final problems = [
      for (final f in files) ...scan(f.path, f.readAsStringSync()),
    ];
    expect(problems, isEmpty, reason: problems.join('\n'));
  });
}
