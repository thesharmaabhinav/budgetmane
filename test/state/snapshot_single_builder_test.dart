// Enforces AD-8: `gameSnapshotProvider` is the only builder of a
// `GameSnapshot`. Scans every Dart file under lib/.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// The one file allowed to call the constructor.
const _builder = 'state/game_snapshot_provider.dart';

/// The file that declares the constructor (its declaration is not a call).
const _model = 'domain/game/model/game_snapshot.dart';

final _comments = RegExp(r'/\*[\s\S]*?\*/|//[^\n]*');
final _strings = RegExp(
  r"'''[\s\S]*?'''|"
  r'"""[\s\S]*?"""|'
  r"'(?:\\.|[^'\\\n])*'|"
  r'"(?:\\.|[^"\\\n])*"',
);
final _construction = RegExp(r'\bGameSnapshot\s*(?:\.\s*new\b|\()');

/// How many times [source] calls or tears off the `GameSnapshot`
/// constructor, ignoring comments and string literals.
int constructions(String source) => _construction
    .allMatches(source.replaceAll(_comments, '').replaceAll(_strings, "''"))
    .length;

/// Files under [lib] (paths relative to it) that build a `GameSnapshot`
/// although only [_builder] may.
List<String> offenders(Directory lib) {
  final found = <String>[];
  for (final file in lib.listSync(recursive: true).whereType<File>()) {
    if (!file.path.endsWith('.dart')) continue;
    final path = file.path
        .substring(lib.path.length + 1)
        .replaceAll(Platform.pathSeparator, '/');
    if (path == _builder) continue;
    final count = constructions(file.readAsStringSync());
    // The model's own constructor declaration looks like a call.
    final allowed = path == _model ? 1 : 0;
    if (count > allowed) found.add(path);
  }
  return found;
}

void main() {
  test('counts calls and tear-offs, not comments or strings', () {
    expect(constructions('final s = GameSnapshot(transactions: t);'), 1);
    expect(constructions('final f = GameSnapshot.new;'), 1);
    expect(constructions('// GameSnapshot(\n/* GameSnapshot( */'), 0);
    expect(constructions("print('GameSnapshot(\${1})');"), 0);
    expect(constructions('GameSnapshot? s; List<GameSnapshot> all;'), 0);
  });

  test('a construction outside the provider is found', () {
    final root = Directory.systemTemp.createTempSync('single_builder');
    addTearDown(() => root.deleteSync(recursive: true));
    File('${root.path}/state/game_snapshot_provider.dart')
      ..createSync(recursive: true)
      ..writeAsStringSync('final s = GameSnapshot(a: 1);');
    File('${root.path}/state/other.dart')
      ..createSync(recursive: true)
      ..writeAsStringSync('final s = GameSnapshot(a: 1);');
    File('${root.path}/domain/game/model/game_snapshot.dart')
      ..createSync(recursive: true)
      ..writeAsStringSync(
        'class GameSnapshot { GameSnapshot({this.a}); '
        'GameSnapshot copy() => GameSnapshot(a: a); }',
      );

    expect(
      offenders(root),
      unorderedEquals([
        'state/other.dart',
        'domain/game/model/game_snapshot.dart',
      ]),
    );
  });

  test('only gameSnapshotProvider builds a GameSnapshot (AD-8)', () {
    final lib = Directory('lib');
    expect(
      constructions(File('lib/$_builder').readAsStringSync()),
      greaterThan(0),
      reason: 'the provider should be the builder',
    );
    expect(offenders(lib), isEmpty);
  });
}
