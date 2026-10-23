import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:budgetmane/domain/game/model/catalog.dart';
import 'package:budgetmane/ui/theme/award_icons.dart';
import 'package:budgetmane/ui/widgets/award_medal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yaml/yaml.dart';

import '../../support/budget_card_fixtures.dart';
import '../../support/missing_badge_art.dart';

/// The badge art's width and height, matching GymMane's.
const _px = 320;

/// The ids whose art is GymMane's, unchanged, and its GymMane name.
const _reused = {
  'first-log': 'firstStep',
  'log-streak-7': 'streak7',
  'log-streak-30': 'streak30',
  'log-streak-100': 'streak100',
};

/// A parsed WebP header: its canvas size and whether it has alpha.
({int width, int height, bool alpha}) _webpInfo(Uint8List b) {
  String tag(int at) => String.fromCharCodes(b.sublist(at, at + 4));
  int u24(int at) => b[at] | b[at + 1] << 8 | b[at + 2] << 16;
  expect(tag(0), 'RIFF');
  expect(tag(8), 'WEBP');
  switch (tag(12)) {
    case 'VP8X':
      return (
        width: u24(24) + 1,
        height: u24(27) + 1,
        alpha: b[20] & 0x10 != 0,
      );
    case 'VP8L':
      expect(b[20], 0x2f, reason: 'VP8L signature');
      final bits = b[21] | b[22] << 8 | b[23] << 16 | b[24] << 24;
      return (
        width: (bits & 0x3fff) + 1,
        height: (bits >> 14 & 0x3fff) + 1,
        alpha: bits >> 28 & 1 == 1,
      );
    default:
      fail('a lossy VP8 WebP has no alpha: ${tag(12)}');
  }
}

void main() {
  group('assets', () {
    final declared = <String>[
      for (final a
          in ((loadYaml(File('pubspec.yaml').readAsStringSync())
                      as YamlMap)['flutter']
                  as YamlMap)['assets']
              as YamlList)
        a as String,
    ];

    for (final id in GameCatalog.awardIds) {
      for (final locked in [false, true]) {
        final path = AwardMedal.assetFor(id, locked: locked);
        test('$id: $path is a declared 320×320 WebP with alpha', () {
          final file = File(path);
          expect(file.existsSync(), isTrue, reason: 'missing art for $id');
          final info = _webpInfo(file.readAsBytesSync());
          expect(info.width, _px, reason: path);
          expect(info.height, _px, reason: path);
          expect(info.alpha, isTrue, reason: path);
          expect(
            declared.any((dir) => dir.endsWith('/') && path.startsWith(dir)),
            isTrue,
            reason: '$path is not under a pubspec.yaml asset directory',
          );
        });
      }
    }

    test('the art names match the catalog exactly', () {
      final files = {
        for (final f in Directory('assets/badges').listSync().whereType<File>())
          f.uri.pathSegments.last,
      };
      expect(files, {
        for (final id in GameCatalog.awardIds) ...[
          '$id.webp',
          '${id}_off.webp',
        ],
      });
    });

    // GymMane sits beside this repo (AGENTS.md).
    final gym = Directory('../GymMane/assets/badges');
    for (final MapEntry(key: id, value: source) in _reused.entries) {
      test('$id is GymMane\'s $source, byte for byte', () {
        for (final suffix in ['', '_off']) {
          expect(
            File('assets/badges/$id$suffix.webp').readAsBytesSync(),
            File('${gym.path}/$source$suffix.webp').readAsBytesSync(),
          );
        }
      }, skip: gym.existsSync() ? false : 'no GymMane checkout at ../GymMane');
    }

    testWidgets('every badge decodes to a 320×320 image', (tester) async {
      await tester.runAsync(() async {
        for (final id in GameCatalog.awardIds) {
          for (final locked in [false, true]) {
            final path = AwardMedal.assetFor(id, locked: locked);
            final codec = await ui.instantiateImageCodec(
              File(path).readAsBytesSync(),
            );
            final frame = await codec.getNextFrame();
            expect(frame.image.width, _px, reason: path);
            expect(frame.image.height, _px, reason: path);
            frame.image.dispose();
            codec.dispose();
          }
        }
      });
    });
  });

  group('widget', () {
    Image image(WidgetTester tester) => tester.widget<Image>(
      find.descendant(
        of: find.byType(AwardMedal),
        matching: find.byType(Image),
      ),
    );

    testWidgets('an unlocked medal shows its art', (tester) async {
      await tester.pumpWidget(
        budgetHarness(const AwardMedal(awardId: 'survivor', size: 72)),
      );
      final img = image(tester);
      expect((img.image as ResizeImage).imageProvider, isA<AssetImage>());
      expect(
        ((img.image as ResizeImage).imageProvider as AssetImage).assetName,
        'assets/badges/survivor.webp',
      );
      expect(img.filterQuality, FilterQuality.medium);
      expect(tester.getSize(find.byType(AwardMedal)), const Size.square(72));
    });

    testWidgets('a locked medal shows the off art', (tester) async {
      await tester.pumpWidget(
        budgetHarness(
          const AwardMedal(awardId: 'survivor', size: 72, locked: true),
        ),
      );
      final provider = image(tester).image as ResizeImage;
      expect(
        (provider.imageProvider as AssetImage).assetName,
        'assets/badges/survivor_off.webp',
      );
      expect(provider.width, (72 * tester.view.devicePixelRatio).round());
    });

    testWidgets('until the art decodes, the first frame shows the disc', (
      tester,
    ) async {
      await tester.pumpWidget(
        budgetHarness(const AwardMedal(awardId: 'survivor', size: 80)),
      );
      // Fake time: the WebP has not decoded yet.
      expect(find.byType(Image), findsOneWidget);
      expect(find.byType(RawImage), findsNothing);
      expect(find.byIcon(AwardIcons.of('survivor')), findsOneWidget);
      expect(image(tester).gaplessPlayback, isTrue);
    });

    testWidgets('missing art falls back to the disc, caught', (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        budgetHarness(
          withoutBadgeArt(
            const AwardMedal(awardId: 'survivor', size: 80, locked: true),
          ),
        ),
      );
      await settleBadgeArt(tester);
      expect(tester.takeException(), isNull);
      expect(find.byIcon(AwardIcons.of('survivor')), findsOneWidget);
      expect(
        find.byWidgetPredicate((w) => w.runtimeType.toString() == '_LiveMedal'),
        findsOneWidget,
      );
      expect(find.bySemanticsLabel('Survivor, locked'), findsOneWidget);
      handle.dispose();
    });
  });

  test('lib/ uses no network image or HTTP API', () {
    final banned = RegExp(
      r'Image\.network|NetworkImage|CachedNetworkImage|HttpClient|HttpRequest|'
      r'WebSocket|RawSocket|\bSocket\b|package:http/|package:dio/',
    );
    final offenders = [
      for (final f in Directory('lib').listSync(recursive: true))
        if (f is File &&
            f.path.endsWith('.dart') &&
            banned.hasMatch(f.readAsStringSync()))
          f.path,
    ];
    expect(offenders, isEmpty);
  });
}
