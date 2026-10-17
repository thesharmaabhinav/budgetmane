import 'package:flutter/widgets.dart';

import '../theme/app_tokens.dart';

/// A Phosphor icon: the Regular glyph normally, the Fill glyph when [active].
///
/// Pass both forms of the same icon, for example
/// `AppIcon(PhosphorIconsRegular.house, PhosphorIconsFill.house)`.
class AppIcon extends StatelessWidget {
  const AppIcon(
    this.regular,
    this.fill, {
    super.key,
    this.active = false,
    this.size = AppIconSize.medium,
    this.color,
    this.semanticLabel,
  });

  final IconData regular;
  final IconData fill;
  final bool active;
  final AppIconSize size;
  final Color? color;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) => Icon(
    active ? fill : regular,
    size: size.value,
    color: color,
    semanticLabel: semanticLabel,
  );
}
