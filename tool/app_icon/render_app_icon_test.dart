// Renders BudgetMane's app icon: the brass, unlocked award medal with the
// Phosphor heart (health) glyph, through the production
// AwardMedalShaderPainter, on a transparent background. It lives outside
// test/, so a plain `flutter test` never runs it, and it does nothing unless
// APP_ICON_OUT names a directory.
//
//   APP_ICON_OUT=<dir> flutter test --enable-impeller tool/app_icon/render_app_icon_test.dart
//
// Then copy the PNGs as tool/app_icon/README.md says.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:budgetmane/ui/widgets/award_medal.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

/// The glyph: health, as in a budget's health bar.
const _glyph = PhosphorIconsFill.heart;

/// The store icon (512) and the launcher mipmaps, mdpi to xxxhdpi.
const _sizes = [512, 192, 144, 96, 72, 48];

Future<void> _loadPhosphorFill() async {
  final loader =
      FontLoader('packages/${_glyph.fontPackage}/${_glyph.fontFamily}')
        ..addFont(
          rootBundle.load(
            'packages/${_glyph.fontPackage}/lib/fonts/Phosphor-Fill.ttf',
          ),
        );
  await loader.load();
}

Future<Uint8List> _render(ui.FragmentProgram program, int px) async {
  final icon = await AwardMedalShaderPainter.iconImage(_glyph);
  final back = await AwardMedalShaderPainter.backImage();
  final shader = program.fragmentShader();
  final recorder = ui.PictureRecorder();
  AwardMedalShaderPainter(
    shader: shader,
    icon: icon,
    back: back,
    locked: false,
  ).paint(Canvas(recorder), Size.square(px * 1.0));
  final image = await recorder.endRecording().toImage(px, px);
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  shader.dispose();
  return data!.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
}

void main() {
  final out = Platform.environment['APP_ICON_OUT'];

  testWidgets('renders the BudgetMane app icon', (tester) async {
    if (out == null || out.isEmpty) {
      markTestSkipped('APP_ICON_OUT is unset: nothing to render');
      return;
    }
    final dir = Directory(out)..createSync(recursive: true);
    await tester.runAsync(() async {
      await _loadPhosphorFill();
      final program = await ui.FragmentProgram.fromAsset(
        'assets/shaders/medal.frag',
      );
      for (final px in _sizes) {
        File('${dir.path}/icon-$px.png')
            .writeAsBytesSync(await _render(program, px));
      }
    });
    for (final px in _sizes) {
      expect(
        File('${dir.path}/icon-$px.png').existsSync(),
        isTrue,
        reason: 'icon-$px.png',
      );
    }
  });
}
