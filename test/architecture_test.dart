// Enforces AD-1 (layer boundaries) by scanning every import and export
// under lib/. See the import table in the architecture spine.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

const _package = 'budgetmane';

/// The only packages `domain/` may import (the spine's import table).
const _domainPackages = {'meta', 'collection', 'crypto'};

/// Data-shell packages that `ui/` must reach through `state/`, never directly.
const _dataShellPackages = {
  'path_provider',
  'archive',
  'file_picker',
  'share_plus',
};

/// `lib/` folders that `ui/` may import.
const _uiImportableLayers = {'domain', 'state', 'l10n', 'ui'};

final _comments = RegExp(r'/\*[\s\S]*?\*/|//[^\n]*');
final _directive = RegExp(r'^\s*(?:import|export)\b([^;]*);', multiLine: true);
final _stringLiteral = RegExp(r'''['"]([^'"]+)['"]''');

/// Every URI named by an `import` or `export` directive, conditional
/// alternatives included.
List<String> directiveUris(String source) {
  final code = source.replaceAll(_comments, '');
  return [
    for (final directive in _directive.allMatches(code))
      for (final literal in _stringLiteral.allMatches(directive.group(1)!))
        literal.group(1)!,
  ];
}

bool _isPersistence(String name) =>
    name == 'drift' ||
    name.startsWith('drift_') ||
    name == 'sqlite3' ||
    name.startsWith('sqlite3_');

/// Whether [path] (relative to `lib/`) sits in `domain/<area>/<kind>/`.
bool _isDomainKind(List<String> path, String kind) =>
    path.length > 3 && path[0] == 'domain' && path[2] == kind;

/// AD-1 violations in the file at [libPath] (relative to `lib/`, forward
/// slashes) with contents [source].
List<String> importViolations(String libPath, String source) {
  final from = libPath.split('/');
  final fromLayer = from.first;
  final base = Uri.parse('package:$_package/$libPath');
  final violations = <String>[];

  for (final uri in directiveUris(source)) {
    final target = base.resolve(uri);
    String? reason;

    if (target.isScheme('dart')) {
      final library = target.path;
      if (fromLayer == 'domain' &&
          const {'io', 'ui', 'ffi'}.contains(library)) {
        reason = 'domain/ must not import dart:$library';
      } else if (fromLayer == 'ui' && library == 'io') {
        reason = 'ui/ must not import dart:io';
      }
    } else if (target.isScheme('package')) {
      final segments = target.pathSegments;
      final name = segments.first;
      if (name == _package) {
        final to = segments.skip(1).toList();
        final toLayer = to.isEmpty ? '' : to.first;
        if (fromLayer == 'domain' && toLayer != 'domain') {
          reason = 'domain/ may import only domain/';
        } else if (_isDomainKind(from, 'model') && _isDomainKind(to, 'rules')) {
          reason = 'domain/**/model/ must not import domain/**/rules/';
        } else if (fromLayer == 'ui' &&
            !_uiImportableLayers.contains(toLayer)) {
          reason = 'ui/ must not import ${to.join('/')}';
        } else if (fromLayer == 'ui' &&
            toLayer == 'domain' &&
            !_isDomainKind(to, 'model')) {
          reason = 'ui/ may import only domain/**/model/';
        } else if (fromLayer == 'data' &&
            (toLayer == 'state' || toLayer == 'ui')) {
          reason = 'data/ must not import $toLayer/';
        } else if (fromLayer == 'state' && toLayer == 'ui') {
          reason = 'state/ must not import ui/';
        }
      } else if (fromLayer == 'domain' && !_domainPackages.contains(name)) {
        reason = 'domain/ may import only ${_domainPackages.join(', ')}';
      } else if (fromLayer == 'ui' &&
          (_isPersistence(name) || _dataShellPackages.contains(name))) {
        reason = 'ui/ must not import package:$name';
      }
    }

    if (reason != null) violations.add('lib/$libPath imports $uri: $reason');
  }
  return violations;
}

/// Violations for every Dart file under [lib], keyed by path relative to it.
Map<String, List<String>> scanLib(Directory lib) => {
  for (final file in lib.listSync(recursive: true).whereType<File>())
    if (file.path.endsWith('.dart'))
      _relative(lib, file): importViolations(
        _relative(lib, file),
        file.readAsStringSync(),
      ),
};

String _relative(Directory root, File file) => file.path
    .substring(root.path.length + 1)
    .replaceAll(Platform.pathSeparator, '/');

void main() {
  group('importViolations', () {
    void expectViolation(String path, String import) => expect(
      importViolations(path, "import '$import';"),
      hasLength(1),
      reason: '$path importing $import',
    );
    void expectAllowed(String path, String import) => expect(
      importViolations(path, "import '$import';"),
      isEmpty,
      reason: '$path importing $import',
    );

    test('domain must not import Flutter, drift, Riverpod or dart:io', () {
      for (final uri in [
        'package:flutter/foundation.dart',
        'package:flutter_localizations/flutter_localizations.dart',
        'dart:ui',
        'package:drift/drift.dart',
        'package:drift_flutter/drift_flutter.dart',
        'package:riverpod/riverpod.dart',
        'package:flutter_riverpod/flutter_riverpod.dart',
        'package:riverpod_annotation/riverpod_annotation.dart',
        'package:path_provider/path_provider.dart',
        'package:phosphoricons_flutter/phosphoricons_flutter.dart',
        'dart:io',
      ]) {
        expectViolation('domain/money/model/money.dart', uri);
        expectViolation('domain/time/rules/period.dart', uri);
      }
    });

    test('domain may import the SDK, meta, collection and crypto', () {
      expectAllowed('domain/money/model/money.dart', 'dart:math');
      expectAllowed(
        'domain/money/model/money.dart',
        'package:collection/collection.dart',
      );
      expectAllowed('domain/money/model/money.dart', 'package:meta/meta.dart');
      expectAllowed(
        'domain/parsing/rules/hash.dart',
        'package:crypto/crypto.dart',
      );
    });

    test('domain must not reach outside domain/', () {
      expectViolation('domain/money/rules/a.dart', '../../../data/db/db.dart');
      expectViolation(
        'domain/money/rules/a.dart',
        'package:budgetmane/state/s.dart',
      );
      expectViolation('domain/money/rules/a.dart', '../../../ui/w.dart');
      expectViolation(
        'domain/money/rules/a.dart',
        '../../../l10n/app_localizations.dart',
      );
      expectViolation('domain/money/rules/a.dart', '../../../main.dart');
      expectViolation('domain/money/rules/a.dart', '../../../utils/u.dart');
    });

    test('domain model must not import domain rules', () {
      expectViolation('domain/money/model/money.dart', '../rules/convert.dart');
      expectViolation(
        'domain/budget/model/budget.dart',
        'package:budgetmane/domain/money/rules/convert.dart',
      );
      expectAllowed('domain/money/rules/convert.dart', '../model/money.dart');
    });

    test('ui must not import rules, non-model domain, data or drift', () {
      expectViolation(
        'ui/screens/home.dart',
        '../../domain/money/rules/convert.dart',
      );
      expectViolation(
        'ui/screens/home.dart',
        'package:budgetmane/domain/money/money.dart',
      );
      expectViolation(
        'ui/screens/home.dart',
        'package:budgetmane/domain/money/rules/model/x.dart',
      );
      expectViolation('ui/screens/home.dart', '../../data/db/db.dart');
      expectViolation('ui/screens/home.dart', '../../main.dart');
      expectViolation('ui/widgets/row.dart', 'package:drift/drift.dart');
      expectViolation('ui/widgets/row.dart', 'package:sqlite3/sqlite3.dart');
      expectViolation(
        'ui/widgets/row.dart',
        'package:path_provider/path_provider.dart',
      );
      expectViolation('ui/widgets/row.dart', 'dart:io');
    });

    test('ui may import domain model, state, Flutter and l10n', () {
      expectAllowed(
        'ui/screens/home.dart',
        'package:budgetmane/domain/money/model/money.dart',
      );
      expectAllowed(
        'ui/screens/home.dart',
        '../../state/settings_provider.dart',
      );
      expectAllowed('ui/screens/home.dart', 'package:flutter/material.dart');
      expectAllowed(
        'ui/screens/home.dart',
        'package:flutter_riverpod/flutter_riverpod.dart',
      );
      expectAllowed(
        'ui/screens/home.dart',
        '../../l10n/app_localizations.dart',
      );
      expectAllowed('ui/screens/home.dart', '../widgets/row.dart');
    });

    test('data must not import state or ui; state must not import ui', () {
      expectViolation('data/repositories/t.dart', '../../state/s.dart');
      expectViolation(
        'data/repositories/t.dart',
        'package:budgetmane/ui/w.dart',
      );
      expectViolation('state/s.dart', '../ui/w.dart');
      expectAllowed('state/s.dart', '../data/repositories/t.dart');
      expectAllowed(
        'data/repositories/t.dart',
        '../../domain/money/rules/convert.dart',
      );
    });

    test('exports, conditional imports and multi-line directives are checked', () {
      expect(
        importViolations('domain/a/model/m.dart', "export 'dart:io';"),
        hasLength(1),
      );
      expect(
        importViolations(
          'domain/a/rules/r.dart',
          "import 'stub.dart'\n    if (dart.library.io) 'dart:io'\n    as io;",
        ),
        hasLength(1),
      );
    });

    test('commented-out imports are ignored', () {
      expect(
        importViolations(
          'domain/a/model/m.dart',
          "// import 'dart:io';\n/* import 'package:flutter/material.dart'; */",
        ),
        isEmpty,
      );
    });
  });

  test('scanLib finds a violation in a real file', () {
    final root = Directory.systemTemp.createTempSync('architecture_test');
    addTearDown(() => root.deleteSync(recursive: true));
    File('${root.path}/domain/x/model/a.dart')
      ..createSync(recursive: true)
      ..writeAsStringSync("import 'dart:io';\n");
    File('${root.path}/ui/home.dart')
      ..createSync(recursive: true)
      ..writeAsStringSync("import '../domain/x/model/a.dart';\n");

    final result = scanLib(root);

    expect(
      result.keys,
      unorderedEquals(['domain/x/model/a.dart', 'ui/home.dart']),
    );
    expect(result['domain/x/model/a.dart'], [
      startsWith('lib/domain/x/model/a.dart imports dart:io'),
    ]);
    expect(result['ui/home.dart'], isEmpty);
  });

  test('lib/ follows the AD-1 layer boundaries', () {
    final result = scanLib(Directory('lib'));
    expect(result.keys, contains('main.dart'));
    final violations = result.values.expand((v) => v).toList();
    expect(violations, isEmpty, reason: violations.join('\n'));
  });
}
