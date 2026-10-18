import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../domain/money/model/iso4217.dart';
import '../../../l10n/app_localizations.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_tokens.dart';
import '../../theme/app_typography.dart';
import '../../widgets/sheets/app_sheet.dart';
import 'settings_sheet_parts.dart';

/// Opens a currency picker; completes with the tapped code, or `null` when
/// dismissed. Without [title] it is the default currency picker, with the
/// keep-their-currency notice; with one it is a plain picker under [title].
Future<String?> showCurrencySheet(
  BuildContext context, {
  required String current,
  String? title,
}) => showAppSheet<String>(
  context: context,
  isScrollControlled: true,
  builder: (_) => CurrencySheet(current: current, title: title),
);

/// Every ISO-4217 code sorted by code, filtered by a search over code and
/// name. For the default currency (no [title]), the notice that existing
/// budgets and transactions keep their currency stays pinned at the top
/// while the list scrolls.
class CurrencySheet extends StatefulWidget {
  const CurrencySheet({super.key, required this.current, this.title});

  /// The current choice, shown selected.
  final String current;

  /// The sheet's title. When null the sheet is the default currency picker
  /// and shows the keep-their-currency notice.
  final String? title;

  /// Share of the screen height the sheet takes.
  static const double heightFactor = 0.85;

  /// The key of the row for [code], for tests.
  static Key codeKey(String code) => ValueKey('currency$code');

  /// The key of the keep-their-currency notice, for tests.
  static const Key noticeKey = ValueKey('currencyKeepNotice');

  @override
  State<CurrencySheet> createState() => _CurrencySheetState();
}

class _CurrencySheetState extends State<CurrencySheet> {
  final _search = TextEditingController();

  @override
  void initState() {
    super.initState();
    _search.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.colors;
    final media = MediaQuery.of(context);
    final query = _search.text.trim().toLowerCase();
    final matches = [
      for (final code in Iso4217.codes)
        if (query.isEmpty ||
            code.toLowerCase().contains(query) ||
            l10n.settingsCurrencyName(code).toLowerCase().contains(query))
          code,
    ];
    final available =
        media.size.height - media.viewInsets.bottom - media.padding.top;
    final height = (media.size.height * CurrencySheet.heightFactor).clamp(
      0.0,
      available.clamp(0.0, double.infinity),
    );
    final padding = settingsSheetPadding(context);

    return Padding(
      padding: EdgeInsets.only(bottom: media.viewInsets.bottom),
      child: SizedBox(
        height: height,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(
                padding.left,
                padding.top,
                padding.right,
                AppSpacing.s2,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SettingsSheetTitle(
                    widget.title ?? l10n.settingsDefaultCurrency,
                  ),
                  if (widget.title == null) ...[
                    const SizedBox(height: AppSpacing.s3),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(
                            top: AppSpacing.s1 / 2,
                          ),
                          child: Icon(
                            PhosphorIconsRegular.info,
                            size: AppIconSize.small.value,
                            color: colors.info,
                          ),
                        ),
                        const SizedBox(width: AppSpacing.s2),
                        Expanded(
                          child: Text(
                            l10n.settingsCurrencyKeepNotice,
                            key: CurrencySheet.noticeKey,
                            style: AppTypography.meta.copyWith(
                              color: colors.inkSecondary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                  const SizedBox(height: AppSpacing.s4),
                  TextField(
                    controller: _search,
                    textInputAction: TextInputAction.search,
                    style: AppTypography.body.copyWith(
                      color: colors.inkPrimary,
                    ),
                    decoration: InputDecoration(
                      hintText: l10n.settingsCurrencySearch,
                      hintStyle: AppTypography.body.copyWith(
                        color: colors.inkSecondary,
                      ),
                      prefixIcon: Icon(
                        PhosphorIconsRegular.magnifyingGlass,
                        size: AppIconSize.small.value,
                        color: colors.inkSecondary,
                      ),
                      filled: true,
                      fillColor: colors.surfaceRaised2,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(AppRadius.md),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView.builder(
                padding: EdgeInsets.fromLTRB(
                  padding.left - AppSpacing.s3,
                  0,
                  padding.right - AppSpacing.s3,
                  padding.bottom,
                ),
                itemCount: matches.length,
                itemBuilder: (context, i) {
                  final code = matches[i];
                  return SettingsOptionRow(
                    key: CurrencySheet.codeKey(code),
                    label: code,
                    detail: l10n.settingsCurrencyName(code),
                    selected: code == widget.current,
                    onTap: () => Navigator.of(context).pop(code),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
