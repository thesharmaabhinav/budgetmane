import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../../tool/release_tag.dart';

Matcher throwsFormat(Pattern message) => throwsA(
  isA<FormatException>().having((e) => e.message, 'message', contains(message)),
);

void main() {
  group('parseReleaseTag', () {
    test('v0 tag is a pre-release', () {
      final tag = parseReleaseTag('v0.1.0', '0.1.0+1');
      expect(tag.version, '0.1.0');
      expect(tag.prerelease, isTrue);
      expect(tag.buildNumber, 1);
    });

    test('rc tag is a pre-release', () {
      final tag = parseReleaseTag('v1.2.3-rc.1', '1.2.3-rc.1+7');
      expect(tag.version, '1.2.3-rc.1');
      expect(tag.prerelease, isTrue);
      expect(tag.buildNumber, 7);
    });

    test('stable tag is not a pre-release', () {
      final tag = parseReleaseTag('v1.0.0', '1.0.0+20');
      expect(tag.version, '1.0.0');
      expect(tag.prerelease, isFalse);
      expect(tag.buildNumber, 20);
    });

    test('accepts multi-digit and hyphenated identifiers', () {
      expect(parseReleaseTag('v10.20.30', '10.20.30+5').prerelease, isFalse);
      expect(
        parseReleaseTag('v1.0.0-beta-2.10', '1.0.0-beta-2.10+3').prerelease,
        isTrue,
      );
      expect(parseReleaseTag('v1.0.0-0', '1.0.0-0+3').prerelease, isTrue);
    });

    for (final bad in [
      'v1.2',
      '1.2.3',
      'v01.2.3',
      'v1.02.3',
      'v1.2.03',
      'v1.2.3+5',
      'v1.2.3-',
      'v1.2.3-rc..1',
      'V1.2.3',
      '',
    ]) {
      test('rejects malformed tag "$bad"', () {
        expect(
          () => parseReleaseTag(bad, '1.2.3+1'),
          throwsFormat('is not v<major>'),
        );
      });
    }

    for (final bad in ['v1.2.3-01', 'v1.2.3-rc.01', 'v1.2.3-00']) {
      test('rejects leading zero in numeric pre-release "$bad"', () {
        expect(() => parseReleaseTag(bad, '1.2.3+1'), throwsFormat('leading'));
      });
    }

    test('rejects a tag that differs from the pubspec version name', () {
      expect(
        () => parseReleaseTag('v0.2.0', '0.1.0+1'),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            allOf(contains('0.2.0'), contains('0.1.0')),
          ),
        ),
      );
      expect(
        () => parseReleaseTag('v1.2.3', '1.2.3-rc.1+7'),
        throwsFormat('pubspec.yaml version is 1.2.3-rc.1'),
      );
    });

    test('rejects a pubspec version without a build number', () {
      expect(
        () => parseReleaseTag('v0.1.0', '0.1.0'),
        throwsFormat('<name>+<build number>'),
      );
    });

    test('rejects a build number out of versionCode range', () {
      expect(
        () => parseReleaseTag('v0.1.0', '0.1.0+0'),
        throwsFormat('between 1 and'),
      );
      expect(
        () => parseReleaseTag('v0.1.0', '0.1.0+${maxBuildNumber + 1}'),
        throwsFormat('between 1 and'),
      );
      expect(
        parseReleaseTag('v0.1.0', '0.1.0+$maxBuildNumber').buildNumber,
        maxBuildNumber,
      );
    });
  });

  group('readPubspecVersion', () {
    test('reads the version line', () {
      expect(
        readPubspecVersion(
          'name: budgetmane\n'
          'description: "x"\n'
          'version: 0.1.0+1\n'
          'environment:\n'
          '  sdk: ^3.13.0\n',
        ),
        '0.1.0+1',
      );
    });

    test('reads a quoted version with a trailing comment', () {
      expect(
        readPubspecVersion("version: '1.2.3-rc.1+7' # release\n"),
        '1.2.3-rc.1+7',
      );
    });

    test('ignores indented version keys', () {
      expect(
        readPubspecVersion(
          'dependencies:\n  foo:\n    version: 9.9.9\nversion: 0.3.0+4\n',
        ),
        '0.3.0+4',
      );
    });

    test('throws without a version line', () {
      expect(
        () => readPubspecVersion('name: budgetmane\n'),
        throwsFormat('no version'),
      );
    });
  });

  // release.yml reads these exact lines from stdout into $GITHUB_OUTPUT.
  group('main (CLI)', () {
    late Directory temp;

    setUpAll(() => temp = Directory.systemTemp.createTempSync('release_tag'));
    tearDownAll(() => temp.deleteSync(recursive: true));

    Future<ProcessResult> runTool(String tag, String pubspecPath) =>
        Process.run('dart', [
          'run',
          'tool/release_tag.dart',
          tag,
          pubspecPath,
        ], runInShell: Platform.isWindows);

    String pubspec(String version) {
      final file = File('${temp.path}/pubspec-$version.yaml')
        ..writeAsStringSync('name: budgetmane\nversion: $version\n');
      return file.path;
    }

    String stdoutOf(ProcessResult r) =>
        (r.stdout as String).replaceAll('\r\n', '\n');

    test('v0.1.0 prints a pre-release', () async {
      final r = await runTool('v0.1.0', pubspec('0.1.0+1'));
      expect(r.exitCode, 0, reason: '${r.stderr}');
      expect(stdoutOf(r), 'version=0.1.0\nprerelease=true\nbuild_number=1\n');
    });

    test('v1.0.0 prints a full release', () async {
      final r = await runTool('v1.0.0', pubspec('1.0.0+20'));
      expect(r.exitCode, 0, reason: '${r.stderr}');
      expect(stdoutOf(r), 'version=1.0.0\nprerelease=false\nbuild_number=20\n');
    });

    test('a mismatched tag exits 1 with the message on stderr', () async {
      final r = await runTool('v0.2.0', pubspec('0.1.0+1'));
      expect(r.exitCode, 1);
      expect(stdoutOf(r), isEmpty);
      expect(
        r.stderr as String,
        contains(
          'Tag "v0.2.0" is version 0.2.0, but pubspec.yaml version is 0.1.0.',
        ),
      );
    });

    test("reads the repo's own pubspec.yaml", () async {
      final version = readPubspecVersion(
        File('pubspec.yaml').readAsStringSync(),
      );
      final [name, build] = version.split('+');
      final r = await runTool('v$name', 'pubspec.yaml');
      expect(r.exitCode, 0, reason: '${r.stderr}');
      expect(stdoutOf(r), startsWith('version=$name\nprerelease='));
      expect(stdoutOf(r), endsWith('build_number=$build\n'));
    });
  });
}
