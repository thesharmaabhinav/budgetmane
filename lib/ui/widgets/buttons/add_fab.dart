// Shadow geometry ported from GymMane's lib/screens/nutrition_screen.dart, GPLv3.
import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../theme/app_colors.dart';
import '../app_icon.dart';

/// The add FAB: a 56dp ember circle with a Phosphor plus and `emberShadow`.
class AddFab extends StatelessWidget {
  const AddFab({
    super.key,
    required this.semanticLabel,
    required this.onPressed,
  });

  static const double size = 56;

  /// GymMane's `emberShadow` geometry.
  static const double shadowBlur = 10;
  static const Offset shadowOffset = Offset(0, 3);

  final String semanticLabel;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Semantics(
      button: true,
      enabled: onPressed != null,
      label: semanticLabel,
      onTap: onPressed,
      excludeSemantics: true,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          boxShadow: [
            BoxShadow(
              color: colors.emberShadow,
              blurRadius: shadowBlur,
              offset: shadowOffset,
            ),
          ],
        ),
        child: Material(
          color: colors.ember,
          shape: const CircleBorder(),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onPressed,
            child: Center(
              child: AppIcon(
                PhosphorIconsRegular.plus,
                PhosphorIconsFill.plus,
                color: colors.onEmber,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
