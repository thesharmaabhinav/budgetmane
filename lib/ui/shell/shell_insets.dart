import 'package:flutter/widgets.dart';

import '../theme/app_tokens.dart';

/// Gap between the nav pill and the screen sides and gesture inset.
const double kNavPillMargin = 18;

/// Bottom space scrolling content keeps free of the floating nav pill.
abstract final class ShellInsets {
  /// `navClearance` plus the system gesture inset.
  static double scrollBottom(BuildContext context) =>
      AppSpacing.navClearance + MediaQuery.viewPaddingOf(context).bottom;

  /// Padding for a tab's root list: the status bar on top, screen margins on
  /// the sides and [scrollBottom] below.
  static EdgeInsets scroll(BuildContext context) => EdgeInsets.fromLTRB(
    AppSpacing.marginMobile,
    MediaQuery.paddingOf(context).top,
    AppSpacing.marginMobile,
    scrollBottom(context),
  );
}
