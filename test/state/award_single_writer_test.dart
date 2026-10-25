// Enforces Story 4.4's single caller and single writer: in lib/, only the
// evaluator itself, `bootstrap` and the restore command (which pauses and
// resumes it, AD-11) reference `awardEvaluatorProvider`, and
// only `AwardRepository` references the `awardUnlocks` table outside
// lib/data/db/.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

final _comments = RegExp(r'/\*[\s\S]*?\*/|//[^\n]*');
final _strings = RegExp(
  r"'''[\s\S]*?'''|"
  r'"""[\s\S]*?"""|'
  r"'(?:\\.|[^'\\\n])*'|"
  r'"(?:\\.|[^"\\\n])*"',
);

/// Files under [lib] (paths relative to it, forward slashes) whose code,
/// without comments and string literals, names [identifier], skipping
/// [allowed] files and any path starting with one of [allowedPrefixes].
List<String> referencing(
  Directory lib,
  String identifier, {
  Set<String> allowed = const {},
  Set<String> allowedPrefixes = const {},
}) {
  final pattern = RegExp('\\b$identifier\\b');
  final found = <String>[];
  for (final file in lib.listSync(recursive: true).whereType<File>()) {
    if (!file.path.endsWith('.dart')) continue;
    final path = file.path
        .substring(lib.path.length + 1)
        .replaceAll(Platform.pathSeparator, '/');
    if (allowed.contains(path)) continue;
    if (allowedPrefixes.any(path.startsWith)) continue;
    final code = file
        .readAsStringSync()
        .replaceAll(_comments, '')
        .replaceAll(_strings, "''");
    if (pattern.hasMatch(code)) found.add(path);
  }
  return found;
}

void main() {
  test('a reference outside the allowed files is found', () {
    final root = Directory.systemTemp.createTempSync('award_single_writer');
    addTearDown(() => root.deleteSync(recursive: true));
    File('${root.path}/state/award_evaluator.dart')
      ..createSync(recursive: true)
      ..writeAsStringSync('final awardEvaluatorProvider = 1;');
    File('${root.path}/state/other.dart')
      ..createSync(recursive: true)
      ..writeAsStringSync('void f() => awardEvaluatorProvider;');
    File('${root.path}/ui/quiet.dart')
      ..createSync(recursive: true)
      ..writeAsStringSync(
        "// awardEvaluatorProvider\nconst s = 'awardEvaluatorProvider';",
      );
    expect(
      referencing(
        root,
        'awardEvaluatorProvider',
        allowed: {'state/award_evaluator.dart'},
      ),
      ['state/other.dart'],
    );
  });

  test('only the evaluator, bootstrap and the restore command reference '
      'the evaluator', () {
    final lib = Directory('lib');
    const allowed = {
      'state/award_evaluator.dart',
      'main.dart',
      // AD-11 steps 1 and 8: pause and resume around the database swap.
      'state/commands/restore_command.dart',
    };
    expect(
      referencing(lib, 'awardEvaluatorProvider', allowed: allowed),
      isEmpty,
    );
    expect(
      referencing(lib, 'awardEvaluatorProvider'),
      unorderedEquals(allowed),
    );
  });

  test('only AwardRepository touches the award_unlocks table', () {
    final lib = Directory('lib');
    expect(
      referencing(
        lib,
        'awardUnlocks',
        allowed: {'data/repositories/award_repository.dart'},
        allowedPrefixes: {'data/db/'},
      ),
      isEmpty,
    );
    expect(referencing(lib, 'awardUnlocks', allowedPrefixes: {'data/db/'}), [
      'data/repositories/award_repository.dart',
    ]);
    expect(
      referencing(
        lib,
        'AwardUnlocksCompanion',
        allowed: {'data/repositories/award_repository.dart'},
        allowedPrefixes: {'data/db/'},
      ),
      isEmpty,
    );
  });
}
