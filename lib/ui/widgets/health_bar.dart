import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../domain/budget/model/budget_card_data.dart';
import '../../domain/budget/model/hp_band.dart';
import '../../domain/money/model/money.dart';
import '../../l10n/app_localizations.dart';
import '../theme/app_colors.dart';
import '../theme/app_tokens.dart';
import '../theme/app_typography.dart';
import '../theme/category_icons.dart';
import '../theme/category_palette.dart';
import 'transaction_row.dart';

/// One budget's health bar: the category icon and name, a 14px pill, then
/// "HP / max HP" in `moneyRow` ("₹3,200 / ₹8,000").
///
/// - **Normal:** the fill is `max(hpRatio, 0)` of the usable width, in the
///   band's `hp-*` color.
/// - **Carry:** with `carried > 0`, the right `min(carried / limit, 1)` of
///   the track is a hatched ghost, and the fill uses the rest.
/// - **Debt (HP < 0):** the track is tinted `hp-debt`, a red segment grows
///   from the left by `min(|hpRatio|, 1)` of the whole width, and the label
///   reads "−₹1,200 debt".
/// - **Max HP 0 with no spend:** the whole track is the ghost, with
///   `budgetCarryCoversAll` beneath.
///
/// Increases animate over [AppMotion.hpFill]; decreases jump (the damage
/// look is Story 2.11). With animations disabled every change jumps.
/// TalkBack reads one sentence, for example "Food budget, ₹3,200 of ₹8,000
/// left, 40 percent, healthy", with the percent rounded down so it never
/// crosses a band edge. When carried debt shrinks the bar, a note follows:
/// the carried amount, or `budgetCarryCoversAll` when it takes the whole bar.
class HealthBar extends StatefulWidget {
  const HealthBar({super.key, required this.data});

  /// Must have its period fields filled.
  final BudgetCardData data;

  /// The pill's height.
  static const double barHeight = 14;

  /// Opacity of the `hp-debt` tint over the track while in debt.
  static const double debtTintAlpha = 0.2;

  /// Keys, for tests.
  static const Key barKey = ValueKey('healthBarPill');
  static const Key labelKey = ValueKey('healthBarLabel');
  static const Key coversAllKey = ValueKey('healthBarCoversAll');

  /// The sentence TalkBack reads for [data]'s bar, with its carry note.
  static String semanticsLabel(AppLocalizations l10n, BudgetCardData data) {
    final view = data.view;
    final hp = view.hp!;
    final maxHp = view.maxHp!;
    final limit = view.limit!;
    final carried = view.carried ?? Money(0, limit.currency);
    final locale = l10n.localeName;
    final inDebt = hp.amountMinor < 0;
    final coversAll = !inDebt && maxHp.amountMinor == 0;
    final hpText = formatMoney(hp, locale);
    final ghost = limit.amountMinor > 0 && carried.amountMinor > 0;
    // Floored, with a little slack for float error (0.29 * 100 is
    // 28.999...), so 0.396 reads 39 and never sounds like the healthy band.
    final percent = ((view.hpRatio ?? 0) * 100 + 1e-9).floor();
    final sentence = inDebt
        ? l10n.budgetDebtSemantics(data.category.name, hpText)
        : l10n.budgetBarSemantics(
            data.category.name,
            hpText,
            formatMoney(maxHp, locale),
            percent,
            l10n.budgetBand(data.band.name),
          );
    final note = coversAll
        ? l10n.budgetCarryCoversAll
        : !inDebt && ghost
        ? l10n.budgetCarriedSemantics(formatMoney(carried, locale))
        : null;
    return note == null
        ? sentence
        : l10n.budgetSemanticsWithNote(sentence, note);
  }

  @override
  State<HealthBar> createState() => _HealthBarState();
}

class _HealthBarState extends State<HealthBar>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: AppMotion.hpFill,
    value: 1,
  );
  late Animation<double> _ratio = AlwaysStoppedAnimation(_target);

  double get _target => widget.data.view.hpRatio ?? 0;

  @override
  void didUpdateWidget(HealthBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    final target = _target;
    final shown = _ratio.value;
    if (target == shown) return;
    if (target > shown && !MediaQuery.disableAnimationsOf(context)) {
      _ratio = Tween(begin: shown, end: target).animate(
        CurvedAnimation(parent: _controller, curve: AppMotion.hpFillCurve),
      );
      _controller.forward(from: 0);
    } else {
      _controller.stop();
      _ratio = AlwaysStoppedAnimation(target);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.colors;
    final data = widget.data;
    final view = data.view;
    final category = data.category;
    final hp = view.hp!;
    final maxHp = view.maxHp!;
    final limit = view.limit!;
    final carried = view.carried ?? Money(0, limit.currency);
    final locale = l10n.localeName;
    final inDebt = hp.amountMinor < 0;
    final coversAll = !inDebt && maxHp.amountMinor == 0;

    final hpText = formatMoney(hp, locale);
    final maxText = formatMoney(maxHp, locale);
    final label = inDebt
        ? l10n.budgetDebtLabel(hpText)
        : l10n.budgetHpLabel(hpText, maxText);
    final ghost = limit.amountMinor <= 0 || carried.amountMinor <= 0
        ? 0.0
        : math.min(carried.amountMinor / limit.amountMinor, 1.0);
    final semantics = HealthBar.semanticsLabel(l10n, data);
    final tint = CategoryPalette.resolve(category.colorToken)
        .resolve(Theme.of(context).brightness);

    return Semantics(
      container: true,
      label: semantics,
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(
                CategoryIcons.resolve(category.iconKey).regular,
                size: AppIconSize.small.value,
                color: tint,
              ),
              const SizedBox(width: AppSpacing.s2),
              Expanded(
                child: Text(
                  category.name,
                  style: AppTypography.headline.copyWith(
                    color: colors.inkPrimary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.s2),
          SizedBox(
            height: HealthBar.barHeight,
            child: AnimatedBuilder(
              animation: _ratio,
              builder: (context, _) => CustomPaint(
                key: HealthBar.barKey,
                size: const Size.fromHeight(HealthBar.barHeight),
                painter: HealthBarPainter(
                  ratio: _ratio.value,
                  ghost: ghost,
                  band: data.band,
                  colors: colors,
                ),
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.s2),
          Text(
            label,
            key: HealthBar.labelKey,
            style: AppTypography.moneyRow.copyWith(color: colors.inkPrimary),
          ),
          if (coversAll) ...[
            const SizedBox(height: AppSpacing.s1),
            Text(
              l10n.budgetCarryCoversAll,
              key: HealthBar.coversAllKey,
              style: AppTypography.meta.copyWith(color: colors.inkSecondary),
            ),
          ],
        ],
      ),
    );
  }
}

/// Paints the pill of a [HealthBar] at [ratio], the shown `hpRatio` (which
/// moves during an increase animation).
class HealthBarPainter extends CustomPainter {
  const HealthBarPainter({
    required this.ratio,
    required this.ghost,
    required this.band,
    required this.colors,
  });

  /// The `hpRatio` drawn, in [-1, 1].
  final double ratio;

  /// The share of the track, from the right, given to the carry ghost, in
  /// [0, 1]. Not drawn while [ratio] is below 0.
  final double ghost;

  /// The band that colors a fill at or above 0.
  final HpBand band;

  final AppColors colors;

  /// Gap between the ghost's hatch lines.
  static const double hatchSpacing = 6;

  /// Width of a ghost hatch line.
  static const double hatchStroke = 2;

  /// The fill's share of the whole track width: `max(ratio, 0)` of the
  /// usable width when not in debt, else `min(|ratio|, 1)`.
  double get fillShare =>
      ratio < 0 ? math.min(-ratio, 1.0) : math.max(ratio, 0) * (1 - ghostShare);

  /// The ghost's share of the whole track width; 0 in debt.
  double get ghostShare => ratio < 0 ? 0 : ghost.clamp(0.0, 1.0);

  /// The fill color: `hp-debt` in debt, else the [band]'s color.
  Color get fillColor => ratio < 0
      ? colors.hpDebt
      : switch (band) {
          HpBand.healthy => colors.hpHealthy,
          HpBand.low => colors.hpLow,
          // Rising out of debt: the fill is still drawn at or above 0.
          HpBand.debt => colors.hpLow,
        };

  @override
  void paint(Canvas canvas, Size size) {
    final radius = Radius.circular(size.height / 2);
    final track = RRect.fromRectAndRadius(Offset.zero & size, radius);
    canvas.save();
    canvas.clipRRect(track);
    canvas.drawRect(Offset.zero & size, Paint()..color = colors.mutedFill);

    if (ratio < 0) {
      canvas.drawRect(
        Offset.zero & size,
        Paint()
          ..color = colors.hpDebt.withValues(alpha: HealthBar.debtTintAlpha),
      );
    }

    final ghostWidth = size.width * ghostShare;
    if (ghostWidth > 0) {
      final ghostRect = Rect.fromLTWH(
        size.width - ghostWidth,
        0,
        ghostWidth,
        size.height,
      );
      canvas.save();
      canvas.clipRect(ghostRect);
      final hatch = Paint()
        ..color = colors.inkSecondary.withValues(alpha: 0.5)
        ..strokeWidth = hatchStroke;
      for (
        var x = ghostRect.left - size.height;
        x < ghostRect.right;
        x += hatchSpacing
      ) {
        canvas.drawLine(
          Offset(x, size.height),
          Offset(x + size.height, 0),
          hatch,
        );
      }
      canvas.restore();
    }

    final fillWidth = size.width * fillShare;
    if (fillWidth > 0) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(0, 0, fillWidth, size.height),
          radius,
        ),
        Paint()..color = fillColor,
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(HealthBarPainter old) =>
      old.ratio != ratio ||
      old.ghost != ghost ||
      old.band != band ||
      old.colors != colors;
}
