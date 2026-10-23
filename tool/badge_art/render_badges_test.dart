// Renders the award art that BudgetMane draws itself (every catalog id that
// does not reuse a GymMane badge) to PNGs, through the production
// AwardMedalShaderPainter. It lives outside test/, so a plain `flutter test`
// never runs it, and it does nothing unless BADGE_OUT names a directory.
//
//   BADGE_OUT=<dir> flutter test --enable-impeller tool/badge_art/render_badges_test.dart
//
// Then encode the PNGs to assets/badges/ as tool/badge_art/README.md says.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:budgetmane/domain/game/model/catalog.dart';
import 'package:budgetmane/ui/theme/award_icons.dart';
import 'package:budgetmane/ui/widgets/award_medal.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// The badge size, matching GymMane's art.
const _px = 320;

/// The ids whose art is copied from GymMane, not rendered.
const _reused = {
  'first-log',
  'log-streak-7',
  'log-streak-30',
  'log-streak-100',
};

/// The 14 ids rendered here: the catalog minus [_reused].
const _rendered = {
  'first-budget',
  'first-sms',
  'log-streak-365',
  'survivor',
  'period-streak-3',
  'period-streak-6',
  'period-streak-12',
  'untouched',
  'comeback',
  'full-house',
  'level-5',
  'level-10',
  'level-20',
  'level-30',
};

Future<void> _loadPhosphorFill() async {
  final icon = AwardIcons.of(GameCatalog.awardIds.first);
  final loader = FontLoader('packages/${icon.fontPackage}/${icon.fontFamily}')
    ..addFont(
      rootBundle.load(
        'packages/${icon.fontPackage}/lib/fonts/Phosphor-Fill.ttf',
      ),
    );
  await loader.load();
}

Future<Uint8List> _render(
  ui.FragmentProgram program,
  String id,
  bool locked,
) async {
  final icon = await AwardMedalShaderPainter.iconImage(AwardIcons.of(id));
  final back = await AwardMedalShaderPainter.backImage();
  final shader = program.fragmentShader();
  final recorder = ui.PictureRecorder();
  AwardMedalShaderPainter(
    shader: shader,
    icon: icon,
    back: back,
    locked: locked,
  ).paint(Canvas(recorder), const Size.square(_px * 1.0));
  final image = await recorder.endRecording().toImage(_px, _px);
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  shader.dispose();
  return data!.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
}

void main() {
  final out = Platform.environment['BADGE_OUT'];

  testWidgets('renders the BudgetMane award art', (tester) async {
    if (out == null || out.isEmpty) {
      markTestSkipped('BADGE_OUT is unset: nothing to render');
      return;
    }
    final dir = Directory(out)..createSync(recursive: true);
    final written = <String>{};
    await tester.runAsync(() async {
      await _loadPhosphorFill();
      final program = await ui.FragmentProgram.fromAsset(
        'assets/shaders/medal.frag',
      );
      for (final id in GameCatalog.awardIds) {
        if (!_rendered.contains(id)) {
          expect(_reused, contains(id), reason: '$id has no art source');
          continue;
        }
        for (final locked in [false, true]) {
          final name = '$id${locked ? '_off' : ''}.png';
          written.add(name);
          File('${dir.path}/$name')
              .writeAsBytesSync(await _render(program, id, locked));
        }
      }
    });
    expect(written, {
      for (final id in _rendered) ...['$id.png', '${id}_off.png'],
    });
    for (final name in written) {
      expect(File('${dir.path}/$name').existsSync(), isTrue, reason: name);
    }
  });
}
