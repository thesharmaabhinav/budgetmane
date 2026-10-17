// Ported from GymMane's lib/widgets/glass.dart (showAppSheet,
// _GlassSheetRoute, _BlurBarrier), GPLv3. See CREDITS.md.
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../theme/app_colors.dart';
import '../../theme/app_tokens.dart';

/// Peak scrim blur, in sigma.
const double kSheetBlur = 14;

/// Opacity of the black scrim drawn under the blur.
const double kSheetScrimAlpha = 0.32;

/// The sheet's enter and exit motion.
const AnimationStyle kSheetAnimationStyle = AnimationStyle(
  duration: AppMotion.sheetEnter,
  curve: AppMotion.sheetEnterCurve,
  reverseDuration: AppMotion.sheetExit,
  reverseCurve: AppMotion.sheetExitCurve,
);

/// Opens a modal bottom sheet on `surfaceRaised` with `AppRadius.xl` top
/// corners over a blurred scrim.
Future<T?> showAppSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool isScrollControlled = false,
  bool isDismissible = true,
  bool enableDrag = true,
  bool useSafeArea = false,
}) {
  final nav = Navigator.of(context, rootNavigator: true);
  return nav.push(
    AppSheetRoute<T>(
      builder: builder,
      isScrollControlled: isScrollControlled,
      backgroundColor: context.colors.surfaceRaised,
      elevation: 0,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.xl)),
      ),
      clipBehavior: Clip.antiAlias,
      isDismissible: isDismissible,
      enableDrag: enableDrag,
      useSafeArea: useSafeArea,
      modalBarrierColor: Colors.black.withValues(alpha: kSheetScrimAlpha),
      capturedThemes: InheritedTheme.capture(from: context, to: nav.context),
      barrierLabel: MaterialLocalizations.of(context).scrimLabel,
      sheetAnimationStyle: MediaQuery.disableAnimationsOf(context)
          ? AnimationStyle.noAnimation
          : kSheetAnimationStyle,
    ),
  );
}

/// The route [showAppSheet] pushes.
class AppSheetRoute<T> extends ModalBottomSheetRoute<T> {
  AppSheetRoute({
    required super.builder,
    required super.isScrollControlled,
    super.backgroundColor,
    super.elevation,
    super.shape,
    super.clipBehavior,
    super.isDismissible,
    super.enableDrag,
    super.useSafeArea,
    super.modalBarrierColor,
    super.capturedThemes,
    super.barrierLabel,
    super.sheetAnimationStyle,
  });

  @override
  Widget buildModalBarrier() =>
      _BlurBarrier(animation: animation!, child: super.buildModalBarrier());
}

/// Blurs what is behind the scrim, from 0 to [kSheetBlur] with the route.
class _BlurBarrier extends StatelessWidget {
  const _BlurBarrier({required this.animation, required this.child});

  final Animation<double> animation;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: animation,
      child: child,
      builder: (context, barrier) {
        final sigma =
            kSheetBlur *
            Curves.easeOut.transform(animation.value.clamp(0.0, 1.0));
        return BackdropFilter(
          enabled: sigma >= 0.3,
          filter: ui.ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
          child: barrier,
        );
      },
    );
  }
}
