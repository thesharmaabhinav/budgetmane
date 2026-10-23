// The shader painter and icon rasterising are ported from GymMane's
// lib/widgets/medal.dart (_MedalPainter, _iconImage), GPLv3, as
// AwardMedalShaderPainter. The Image.asset art path follows its Medal. See
// CREDITS.md.
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../theme/app_colors.dart';
import '../theme/award_copy.dart';
import '../theme/award_icons.dart';

/// The shader asset, declared under `flutter: shaders:` in `pubspec.yaml`.
const _shaderAsset = 'assets/shaders/medal.frag';

/// The resting tilt of GymMane's medal.
const double _restTilt = 0.13;

/// DESIGN.md `brass`, as the shader's metal palette (sRGB hex).
abstract final class _Brass {
  static const int base = 0x8A6B41;
  static const int lip = 0xC9A66B;
  static const int plateTop = 0xE3C590;
  static const int plateLow = 0x9C7A45;
  static const int ink = 0x3A2A14;

  /// Unused without a gem, but the uniform still needs a value.
  static const int gem = 0x84C4E8;
}

Future<ui.FragmentProgram>? _programOnce;
final Map<int, Future<ui.Image>> _iconCache = {};
Future<ui.Image>? _backOnce;

/// An award's medal: its bundled art, `assets/badges/<id>.webp`, or
/// `<id>_off.webp` when [locked].
///
/// When the art fails to load, it falls back to GymMane's `medal.frag` disc
/// in brass with the award's Phosphor glyph, in a static pose. Until that
/// shader loads, or when it fails to, it paints a `surfaceRaised2` circle
/// with a 3px `brass` rim and the glyph in `brass` (`inkSecondary` when
/// [locked]). TalkBack reads it as one image named after the award,
/// "locked" when [locked].
class AwardMedal extends StatelessWidget {
  const AwardMedal({
    super.key,
    required this.awardId,
    required this.size,
    this.locked = false,
  });

  /// A `GameCatalog.awardIds` slug.
  final String awardId;
  final double size;
  final bool locked;

  /// The fallback disc's rim width.
  static const double fallbackRim = 3;

  /// The bundled art for award [awardId], the `_off` variant when [locked].
  static String assetFor(String awardId, {bool locked = false}) =>
      'assets/badges/$awardId${locked ? '_off' : ''}.webp';

  /// Loads the medal shader; tests swap it to make the load fail.
  @visibleForTesting
  static Future<ui.FragmentProgram> Function(String asset) debugLoadProgram =
      ui.FragmentProgram.fromAsset;

  /// Forgets the cached shader load, so the next medal loads again.
  @visibleForTesting
  static void debugResetProgram() => _programOnce = null;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final title = AwardCopy.title(l10n, awardId);
    return Semantics(
      image: true,
      label: locked ? l10n.gameAwardLockedSemantics(title) : title,
      child: ExcludeSemantics(
        child: SizedBox.square(
          dimension: size,
          child: Image.asset(
            assetFor(awardId, locked: locked),
            width: size,
            height: size,
            fit: BoxFit.contain,
            filterQuality: FilterQuality.medium,
            gaplessPlayback: true,
            cacheWidth: (size * MediaQuery.devicePixelRatioOf(context)).round(),
            // Until the art decodes, the plain disc shows, as it did before.
            frameBuilder: (context, child, frame, wasSynchronouslyLoaded) =>
                frame == null && !wasSynchronouslyLoaded
                ? _FallbackDisc(awardId: awardId, size: size, locked: locked)
                : child,
            errorBuilder: (context, error, stackTrace) =>
                _LiveMedal(awardId: awardId, size: size, locked: locked),
          ),
        ),
      ),
    );
  }
}

/// The placeholder for missing art: the live shader disc, or the fallback
/// disc until (or instead of) the shader.
class _LiveMedal extends StatefulWidget {
  const _LiveMedal({
    required this.awardId,
    required this.size,
    required this.locked,
  });

  final String awardId;
  final double size;
  final bool locked;

  @override
  State<_LiveMedal> createState() => _LiveMedalState();
}

class _LiveMedalState extends State<_LiveMedal> {
  ui.FragmentShader? _shader;
  ui.Image? _icon;
  ui.Image? _back;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(_LiveMedal oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.awardId != widget.awardId) {
      _icon = null;
      _load();
    }
  }

  Future<void> _load() async {
    final awardId = widget.awardId;
    try {
      final program = await (_programOnce ??= AwardMedal.debugLoadProgram(
        _shaderAsset,
      ));
      final icon = await AwardMedalShaderPainter.iconImage(
        AwardIcons.of(awardId),
      );
      final back = await AwardMedalShaderPainter.backImage();
      if (!mounted || widget.awardId != awardId) return;
      setState(() {
        _shader ??= program.fragmentShader();
        _icon = icon;
        _back = back;
      });
    } on Object catch (_) {
      // The fallback disc stays.
    }
  }

  @override
  void dispose() {
    _shader?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final shader = _shader;
    final icon = _icon;
    final back = _back;
    if (shader == null || icon == null || back == null) {
      return _FallbackDisc(
        awardId: widget.awardId,
        size: widget.size,
        locked: widget.locked,
      );
    }
    return RepaintBoundary(
      child: CustomPaint(
        size: Size.square(widget.size),
        painter: AwardMedalShaderPainter(
          shader: shader,
          icon: icon,
          back: back,
          locked: widget.locked,
        ),
      ),
    );
  }
}

class _FallbackDisc extends StatelessWidget {
  const _FallbackDisc({
    required this.awardId,
    required this.size,
    required this.locked,
  });

  final String awardId;
  final double size;
  final bool locked;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    // Locked medals are muted: brass is only for unlocked awards.
    final metal = locked ? colors.inkSecondary : colors.brass;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.surfaceRaised2,
        shape: BoxShape.circle,
        border: Border.all(color: metal, width: AwardMedal.fallbackRim),
      ),
      child: Center(
        child: Icon(AwardIcons.of(awardId), size: size * 0.46, color: metal),
      ),
    );
  }
}

/// Paints `medal.frag` as a round brass medal with no gem, facing front at
/// the resting tilt, at time 0.
///
/// It is the one source for both the live placeholder and the offline badge
/// renderer (`tool/badge_art/render_badges_test.dart`). The bundled art is a
/// snapshot: re-render it after changing the painter, palette or glyphs.
class AwardMedalShaderPainter extends CustomPainter {
  AwardMedalShaderPainter({
    required this.shader,
    required this.icon,
    required this.back,
    required this.locked,
  });

  /// A shader from the `assets/shaders/medal.frag` program.
  final ui.FragmentShader shader;

  /// The glyph, from [iconImage].
  final ui.Image icon;

  /// The back face, from [backImage].
  final ui.Image back;
  final bool locked;

  /// [icon] rasterised white on transparent, cached by code point.
  static Future<ui.Image> iconImage(IconData icon) {
    return _iconCache.putIfAbsent(icon.codePoint, () async {
      const px = 384.0;
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);
      final painter = TextPainter(
        text: TextSpan(
          text: String.fromCharCode(icon.codePoint),
          style: TextStyle(
            fontSize: px * 0.84,
            fontFamily: icon.fontFamily,
            package: icon.fontPackage,
            color: const Color(0xFFFFFFFF),
            height: 1,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      painter.paint(
        canvas,
        Offset((px - painter.width) / 2, (px - painter.height) / 2),
      );
      painter.dispose();
      return recorder.endRecording().toImage(px.toInt(), px.toInt());
    });
  }

  /// A 1×1 transparent image for the shader's (unseen) back face.
  static Future<ui.Image> backImage() => _backOnce ??= () {
    final recorder = ui.PictureRecorder();
    Canvas(recorder);
    return recorder.endRecording().toImage(1, 1);
  }();

  int _rgb(int hex, int at) {
    var i = at;
    for (final channel in [hex >> 16 & 255, hex >> 8 & 255, hex & 255]) {
      shader.setFloat(i++, math.pow(channel / 255, 2.2).toDouble());
    }
    return i;
  }

  @override
  void paint(Canvas canvas, Size size) {
    shader
      ..setFloat(0, size.width)
      ..setFloat(1, size.height)
      ..setFloat(2, 0) // uAngle: facing front
      ..setFloat(3, _restTilt) // uTilt
      ..setFloat(4, 0) // uTime
      ..setFloat(5, locked ? 1 : 0) // uLocked
      ..setFloat(6, 1) // uShape: round
      ..setFloat(7, 0) // uGem: none
      ..setFloat(8, 0.46); // uIconSpan without a gem
    var i = _rgb(_Brass.base, 9);
    i = _rgb(_Brass.lip, i);
    i = _rgb(_Brass.plateTop, i);
    i = _rgb(_Brass.plateLow, i);
    i = _rgb(_Brass.ink, i);
    _rgb(_Brass.gem, i);
    shader
      ..setImageSampler(0, icon)
      ..setImageSampler(1, back);
    canvas.drawRect(Offset.zero & size, Paint()..shader = shader);
  }

  @override
  bool shouldRepaint(AwardMedalShaderPainter old) =>
      old.shader != shader || old.icon != icon || old.locked != locked;
}
