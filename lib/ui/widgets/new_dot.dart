import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../theme/app_colors.dart';

/// The copper `accent` dot that marks an award unlocked since the Awards
/// screen last opened. TalkBack reads it as "new", so colour is never the
/// only signal.
class NewDot extends StatelessWidget {
  const NewDot({super.key});

  /// The dot's diameter.
  static const double diameter = 10;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: AppLocalizations.of(context).gameAwardNew,
      child: SizedBox.square(
        dimension: diameter,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: context.colors.accent,
            shape: BoxShape.circle,
          ),
        ),
      ),
    );
  }
}
