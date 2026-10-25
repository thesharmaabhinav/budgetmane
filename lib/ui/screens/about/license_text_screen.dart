import 'package:flutter/material.dart';

import '../../../l10n/app_localizations.dart';
import '../../shell/shell_insets.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_tokens.dart';
import '../../theme/app_typography.dart';
import '../../widgets/headers/back_header.dart';

/// The full GNU GPLv3 text, read from the bundled repo-root `LICENSE`
/// asset; nothing is fetched. Selectable and scrollable.
class LicenseTextScreen extends StatefulWidget {
  const LicenseTextScreen({super.key});

  /// The asset key of the license text.
  static const String asset = 'LICENSE';

  /// The license text widget's key, for tests.
  static const Key textKey = ValueKey('aboutLicenseText');

  @override
  State<LicenseTextScreen> createState() => _LicenseTextScreenState();
}

class _LicenseTextScreenState extends State<LicenseTextScreen> {
  Future<String>? _text;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _text ??= DefaultAssetBundle.of(context)
        .loadString(LicenseTextScreen.asset);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.colors;
    return Scaffold(
      backgroundColor: colors.pageBg,
      body: ListView(
        padding: ShellInsets.scroll(context),
        children: [
          BackHeader(title: l10n.aboutLicenseTitle),
          const SizedBox(height: AppSpacing.s4),
          FutureBuilder<String>(
            future: _text,
            builder: (context, snapshot) => switch (snapshot.data) {
              final data? => SelectableText(
                data,
                key: LicenseTextScreen.textKey,
                style: AppTypography.meta.copyWith(color: colors.inkPrimary),
              ),
              null => const SizedBox.shrink(),
            },
          ),
        ],
      ),
    );
  }
}
