// Story 6.3: keeps the F-Droid recipe (metadata/com.budgetmane.app.yml) and
// the Fastlane store listing consistent with pubspec.yaml, the build and
// release workflows and the reproducibility spike (docs/spikes/fdroid-repro.md). A version bump that
// skips the recipe or the changelogs fails here.
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:yaml/yaml.dart';

const _appId = 'com.budgetmane.app';
const _repo = 'https://github.com/thesharmaabhinav/budgetmane';
const _workspace = '/home/runner/work/budgetmane/budgetmane';
const _ndk = '28.2.13676358';
const _listing = 'fastlane/metadata/android/en-US';

/// The split APKs and their versionCode digit (build × 10 + digit).
const _abis = {'armeabi-v7a': 1, 'arm64-v8a': 2, 'x86_64': 3};

/// The marker that stands in for the release certificate until Story 6.6.
const _certMarker = 'RELEASE_CERT_SHA256';

String _read(String path) =>
    File(path).readAsStringSync().replaceAll('\r\n', '\n');

/// The first line of the fenced `sh` block under [heading] in the spike.
String _spikeCommand(String spike, String heading) {
  final at = spike.indexOf('\n$heading\n');
  if (at == -1) throw StateError('spike has no "$heading" section');
  final block = RegExp(r'```sh\n(.+?)\n').firstMatch(spike.substring(at));
  if (block == null) throw StateError('no sh block under "$heading"');
  return block.group(1)!.trim();
}

/// Width and height from a PNG's IHDR chunk; fails unless [bytes] is a PNG.
(int, int) _pngSize(Uint8List bytes, String name) {
  const signature = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A];
  expect(bytes.length, greaterThan(24), reason: '$name is too short');
  expect(bytes.sublist(0, 8), signature, reason: '$name is not a PNG');
  expect(String.fromCharCodes(bytes.sublist(12, 16)), 'IHDR', reason: name);
  final data = ByteData.sublistView(bytes);
  return (data.getUint32(16), data.getUint32(20));
}

void main() {
  final pubspec = loadYaml(_read('pubspec.yaml')) as YamlMap;
  final version = RegExp(r'^(\d+\.\d+\.\d+(?:-[0-9A-Za-z.-]+)?)\+(\d+)$')
      .firstMatch(pubspec['version'] as String);
  final versionName = version!.group(1)!;
  final build = int.parse(version.group(2)!);
  final codes = {for (final e in _abis.entries) e.key: build * 10 + e.value};

  final buildYml = loadYaml(_read('.github/workflows/build.yml')) as YamlMap;
  final flutterVersion = (buildYml['env'] as YamlMap)['FLUTTER_VERSION'];

  final spike = _read('docs/spikes/fdroid-repro.md');
  final buildCommand = _spikeCommand(spike, '## Build command');
  final jniPatch = _spikeCommand(spike, '## jni: `--build-id=none` patch');

  final recipe = loadYaml(_read('metadata/$_appId.yml')) as YamlMap;
  final builds = (recipe['Builds'] as YamlList).cast<YamlMap>();

  group('recipe', () {
    test('describes the app', () {
      expect(recipe['Categories'], ['Money']);
      expect(recipe['License'], 'GPL-3.0-only');
      expect(recipe['AuthorName'], isA<String>());
      expect(recipe['SourceCode'], _repo);
      expect(recipe['IssueTracker'], '$_repo/issues');
      expect(recipe['Changelog'], '$_repo/releases');
      expect(recipe['AutoName'], 'BudgetMane');
      expect(recipe['RepoType'], 'git');
      expect(recipe['Repo'], '$_repo.git');
    });

    test('has one build per ABI for the pubspec version', () {
      expect(
        [for (final b in builds) b['versionCode']],
        [for (final abi in _abis.keys) codes[abi]],
      );
      for (final b in builds) {
        expect(b['versionName'], versionName);
        expect(b['commit'], 'v$versionName');
      }
    });

    test('each build outputs its ABI and names its release binary', () {
      for (final (i, abi) in _abis.keys.indexed) {
        final apk = 'app-$abi-fdroid-release.apk';
        expect(builds[i]['output'], 'build/app/outputs/flutter-apk/$apk');
        expect(builds[i]['binary'], '$_repo/releases/download/v%v/$apk');
      }
    });

    test('each build pins Flutter from build.yml and the NDK', () {
      expect(flutterVersion, isA<String>());
      for (final b in builds) {
        expect(b['srclibs'], ['flutter@$flutterVersion']);
        expect(b['ndk'], _ndk);
      }
    });

    test('each build relocates to the CI workspace before anything runs', () {
      for (final b in builds) {
        final sudo = (b['sudo'] as YamlList).cast<String>();
        expect(sudo.first, 'mkdir -p $_workspace');
        expect(sudo, contains(startsWith('chown ')));
        expect(
          sudo.last,
          matches(RegExp(r'^mount --bind \S+ ' + RegExp.escape(_workspace))),
        );
        for (final step in ['prebuild', 'build']) {
          final commands = (b[step] as YamlList).cast<String>();
          expect(commands.first, 'cd $_workspace', reason: step);
          expect(commands[1], r'export PUB_CACHE=$(pwd)/.pub-cache');
        }
        expect(b['scandelete'], isNull, reason: 'the build needs .pub-cache');
      }
    });

    test('each build runs the spike command and jni patch exactly', () {
      for (final b in builds) {
        final prebuild = (b['prebuild'] as YamlList).cast<String>();
        final buildSteps = (b['build'] as YamlList).cast<String>();
        expect(
          prebuild,
          contains(r'$$flutter$$/bin/flutter pub get --enforce-lockfile'),
        );
        expect(prebuild.last, jniPatch);
        expect(buildCommand, startsWith('flutter '));
        expect(buildSteps.last, '\$\$flutter\$\$/bin/$buildCommand');
      }
    });

    test('checks for updates from pubspec.yaml tags', () {
      expect(recipe['AutoUpdateMode'], 'Version');
      expect(recipe['UpdateCheckMode'], r'Tags ^v[0-9.]+$');
      expect(recipe['VercodeOperation'], [
        for (final digit in _abis.values) '10*%c+$digit',
      ]);
      final check = (recipe['UpdateCheckData'] as String).split('|');
      expect(check, hasLength(4));
      expect(check[0], 'pubspec.yaml');
      expect(check[2], '.');
      final source = _read('pubspec.yaml');
      expect(
        RegExp(check[1]).firstMatch(source)?.group(1),
        '$build',
        reason: 'versionCode regex',
      );
      expect(
        RegExp(check[3]).firstMatch(source)?.group(1),
        versionName,
        reason: 'versionName regex',
      );
      expect(recipe['CurrentVersion'], versionName);
      expect(recipe['CurrentVersionCode'], codes.values.reduce(_max));
    });

    test('pins the release certificate', () {
      final keys = recipe['AllowedAPKSigningKeys'];
      final list = keys is YamlList ? keys.cast<String>() : [keys as String];
      expect(list, isNotEmpty);
      for (final key in list) {
        expect(
          key == _certMarker || RegExp(r'^[0-9a-f]{64}$').hasMatch(key),
          isTrue,
          reason: '$key: lowercase, colon-free SHA-256 (or the marker)',
        );
      }
    });
  });

  group('store listing', () {
    void withinLimit(String path, int limit) {
      final file = File('$_listing/$path');
      expect(file.existsSync(), isTrue, reason: path);
      final text = file.readAsStringSync().trim();
      expect(text, isNotEmpty, reason: path);
      expect(text.runes.length, lessThanOrEqualTo(limit), reason: path);
    }

    test('text files are present and within limits', () {
      withinLimit('title.txt', 50);
      withinLimit('short_description.txt', 80);
      withinLimit('full_description.txt', 4000);
    });

    test('changelogs are exactly the current build versionCodes', () {
      final dir = Directory('$_listing/changelogs');
      final names = {
        for (final f in dir.listSync().whereType<File>())
          f.uri.pathSegments.last,
      };
      expect(names, {for (final c in codes.values) '$c.txt'});
      for (final name in names) {
        withinLimit('changelogs/$name', 500);
      }
    });

    test('icon is a 512×512 PNG', () {
      final bytes = File('$_listing/images/icon.png').readAsBytesSync();
      expect(_pngSize(bytes, 'icon.png'), (512, 512));
    });

    test('phone screenshots 1 to 4 are distinct portrait PNGs', () {
      final shots = <Uint8List>[];
      for (var n = 1; n <= 4; n++) {
        final file = File('$_listing/images/phoneScreenshots/$n.png');
        expect(file.existsSync(), isTrue, reason: '$n.png');
        final bytes = file.readAsBytesSync();
        final (w, h) = _pngSize(bytes, '$n.png');
        expect(h, greaterThan(w), reason: '$n.png is portrait');
        shots.add(bytes);
      }
      for (var a = 0; a < shots.length; a++) {
        for (var b = a + 1; b < shots.length; b++) {
          expect(
            shots[a],
            isNot(orderedEquals(shots[b])),
            reason: '${a + 1}.png and ${b + 1}.png are the same image',
          );
        }
      }
    });
  });

  test('launcher mipmaps are the rendered icon sizes', () {
    const sizes = {
      'mdpi': 48,
      'hdpi': 72,
      'xhdpi': 96,
      'xxhdpi': 144,
      'xxxhdpi': 192,
    };
    for (final MapEntry(key: density, value: px) in sizes.entries) {
      final path = 'android/app/src/main/res/mipmap-$density/ic_launcher.png';
      expect(_pngSize(File(path).readAsBytesSync(), path), (px, px));
    }
  });

  group('workflows', () {
    /// Every line of every `run` step in [workflow], trimmed, with any
    /// `2>&1 | tee …` tail removed.
    List<String> runLines(String workflow) {
      final yaml = loadYaml(_read(workflow)) as YamlMap;
      return [
        for (final job in (yaml['jobs'] as YamlMap).values.cast<YamlMap>())
          for (final step in (job['steps'] as YamlList).cast<YamlMap>())
            if (step['run'] case final String run)
              for (final line in run.split('\n'))
                line.split(' 2>&1 | tee ').first.trim(),
      ];
    }

    for (final workflow in [
      '.github/workflows/release.yml',
      '.github/workflows/build.yml',
    ]) {
      test('$workflow builds with the spike command and jni patch', () {
        final lines = runLines(workflow);
        final builds = lines.where(
          (l) => l.startsWith('flutter build apk --release'),
        );
        expect(builds, isNotEmpty, reason: 'no release build step');
        for (final line in builds) {
          expect(line, buildCommand);
        }
        final patches = lines.where(
          (l) => l.startsWith('sed ') && l.contains('--build-id=none'),
        );
        expect(patches, isNotEmpty, reason: 'no jni patch step');
        for (final line in patches) {
          expect(line, jniPatch);
        }
      });
    }

    test('release.yml publishes the APK each binary: names', () {
      final release =
          loadYaml(_read('.github/workflows/release.yml')) as YamlMap;
      final publish = [
        for (final job in (release['jobs'] as YamlMap).values.cast<YamlMap>())
          for (final step in (job['steps'] as YamlList).cast<YamlMap>())
            if (step['run'] case final String run
                when run.contains('gh release create'))
              run,
      ];
      expect(publish, hasLength(1), reason: 'one gh release create step');
      for (final (i, abi) in _abis.keys.indexed) {
        final apk = 'app-$abi-fdroid-release.apk';
        expect(publish.single, contains('apks/$apk'), reason: abi);
        expect(builds[i]['binary'], endsWith('/$apk'));
      }
    });
  });
}

int _max(int a, int b) => a > b ? a : b;
