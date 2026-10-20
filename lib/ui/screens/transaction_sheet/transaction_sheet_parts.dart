import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../domain/ledger/model/category.dart';
import '../../../domain/money/model/money.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_tokens.dart';
import '../../theme/app_typography.dart';
import '../../theme/category_icons.dart';
import '../../theme/category_palette.dart';

/// [money] as the sheet's amount fields take it, exactly from its minor
/// units and never through `double`: "450" when whole, else every minor
/// digit ("831.50").
String moneyInputText(Money money) {
  final exponent = money.exponent;
  final minor = money.amountMinor.abs();
  var unit = 1;
  for (var i = 0; i < exponent; i++) {
    unit *= 10;
  }
  final whole = minor ~/ unit;
  final fraction = minor % unit;
  if (fraction == 0) return '$whole';
  return '$whole.${'$fraction'.padLeft(exponent, '0')}';
}

/// The filled, borderless field style of the sheet's text inputs.
InputDecoration transactionFieldDecoration(
  BuildContext context, {
  required String label,
  String? error,
  Widget? prefixIcon,
}) {
  final colors = context.colors;
  return InputDecoration(
    labelText: label,
    labelStyle: AppTypography.body.copyWith(color: colors.inkSecondary),
    errorText: error,
    errorMaxLines: 3,
    prefixIcon: prefixIcon,
    filled: true,
    fillColor: colors.surfaceRaised2,
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(AppRadius.md),
      borderSide: BorderSide.none,
    ),
  );
}

/// A `label-caps` heading above a group of choices.
class TransactionGroupLabel extends StatelessWidget {
  const TransactionGroupLabel(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    child: Text(
      text.toUpperCase(),
      style: AppTypography.labelCaps.copyWith(
        color: context.colors.inkSecondary,
      ),
    ),
  );
}

/// An inline error under a field that is not a [TextField].
class TransactionFieldError extends StatelessWidget {
  const TransactionFieldError(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: Padding(
      padding: const EdgeInsets.only(left: AppSpacing.s3, top: AppSpacing.s1),
      child: Text(
        text,
        style: AppTypography.meta.copyWith(
          color: Theme.of(context).colorScheme.error,
        ),
      ),
    ),
  );
}

/// Two mutually exclusive choices side by side, each at least 48dp tall.
/// The selected one is an ember pill; color is not the only signal, since
/// TalkBack reads "selected" and the label weight changes.
class TransactionSegments<T> extends StatelessWidget {
  const TransactionSegments({
    super.key,
    required this.options,
    required this.selected,
    required this.onSelect,
  });

  /// Each choice with its label and key.
  final List<({T value, String label, Key key})> options;
  final T selected;
  final ValueChanged<T> onSelect;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.surfaceRaised2,
        borderRadius: BorderRadius.circular(AppRadius.full),
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.s1),
        // Equal heights when one label wraps at a large text scale.
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final option in options)
                Expanded(
                  child: _Segment(
                    key: option.key,
                    label: option.label,
                    selected: option.value == selected,
                    onTap: () => onSelect(option.value),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Segment extends StatelessWidget {
  const _Segment({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Semantics(
      button: true,
      selected: selected,
      inMutuallyExclusiveGroup: true,
      label: label,
      excludeSemantics: true,
      onTap: onTap,
      child: Material(
        color: selected ? colors.ember : Colors.transparent,
        shape: const StadiumBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: AppSpacing.touchMin),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.s3,
                vertical: AppSpacing.s2,
              ),
              child: Center(
                child: Text(
                  label,
                  textAlign: TextAlign.center,
                  style: AppTypography.headline.copyWith(
                    color: selected ? colors.onEmber : colors.inkPrimary,
                    fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// One category choice: its icon in its color and its name, at least 48dp
/// tall. The selected one gets an ember ring and the Fill glyph.
class TransactionCategoryChip extends StatelessWidget {
  const TransactionCategoryChip({
    super.key,
    required this.category,
    required this.selected,
    required this.onTap,
  });

  final Category category;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final icon = CategoryIcons.resolve(category.iconKey);
    final tint = CategoryPalette.resolve(category.colorToken)
        .resolve(Theme.of(context).brightness);
    return Semantics(
      button: true,
      selected: selected,
      inMutuallyExclusiveGroup: true,
      label: category.name,
      excludeSemantics: true,
      onTap: onTap,
      child: Material(
        color: colors.surfaceRaised2,
        shape: StadiumBorder(
          side: selected
              ? BorderSide(color: colors.ember, width: 2)
              : BorderSide.none,
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minHeight: AppSpacing.touchMin,
              minWidth: AppSpacing.touchMin,
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.s3,
                vertical: AppSpacing.s2,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    selected ? icon.fill : icon.regular,
                    size: AppIconSize.small.value,
                    color: tint,
                  ),
                  const SizedBox(width: AppSpacing.s2),
                  Flexible(
                    child: Text(
                      category.name,
                      style: AppTypography.body.copyWith(
                        color: colors.inkPrimary,
                        fontWeight: selected
                            ? FontWeight.w700
                            : FontWeight.w400,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A filled, tappable field showing a [label] over a [value], with a
/// leading [icon]. TalkBack reads [semanticLabel].
class TransactionPickerField extends StatelessWidget {
  const TransactionPickerField({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
    required this.semanticLabel,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final String value;
  final String semanticLabel;

  /// Opens the picker; null makes the field read-only: no tap, no caret and
  /// not a button for TalkBack.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Semantics(
      button: onTap != null,
      label: semanticLabel,
      excludeSemantics: true,
      onTap: onTap,
      child: Material(
        color: colors.surfaceRaised2,
        borderRadius: BorderRadius.circular(AppRadius.md),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: AppSpacing.touchMin),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.s3,
                vertical: AppSpacing.s2,
              ),
              child: Row(
                children: [
                  Icon(
                    icon,
                    size: AppIconSize.small.value,
                    color: colors.inkSecondary,
                  ),
                  const SizedBox(width: AppSpacing.s3),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          label,
                          style: AppTypography.meta.copyWith(
                            color: colors.inkSecondary,
                          ),
                        ),
                        Text(
                          value,
                          style: AppTypography.body.copyWith(
                            color: colors.inkPrimary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (onTap != null)
                    Icon(
                      PhosphorIconsRegular.caretDown,
                      size: AppIconSize.small.value,
                      color: colors.inkSecondary,
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A storage failure under the sheet's fields: a warning icon and [text],
/// announced by TalkBack.
class TransactionFailure extends StatelessWidget {
  const TransactionFailure(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.s4),
      child: Semantics(
        liveRegion: true,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              PhosphorIconsRegular.warningCircle,
              size: AppIconSize.small.value,
              color: colors.hpDebt,
            ),
            const SizedBox(width: AppSpacing.s2),
            Expanded(
              child: Text(
                text,
                style: AppTypography.body.copyWith(color: colors.inkPrimary),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
