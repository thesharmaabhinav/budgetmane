import 'package:budgetmane/domain/budget/model/budget.dart';
import 'package:budgetmane/domain/budget/model/budget_card_data.dart';
import 'package:budgetmane/domain/budget/model/budget_view.dart';
import 'package:budgetmane/domain/budget/model/hp_band.dart';
import 'package:budgetmane/domain/ledger/model/category.dart';
import 'package:budgetmane/domain/money/model/money.dart';
import 'package:budgetmane/domain/time/model/time_range.dart';
import 'package:budgetmane/l10n/app_localizations.dart';
import 'package:budgetmane/ui/theme/app_theme.dart';
import 'package:flutter/material.dart';

/// The Food category the fixtures use.
final foodCategory = Category(
  id: 'cat-food-id',
  name: 'Food',
  iconKey: 'forkKnife',
  colorToken: 'cat-food',
  slug: 'food',
);

/// Card data for a Food budget in INR, in whole rupees: [limit], debt
/// [carried] in from the period before and [spent] this period. Max HP, HP,
/// ratio and band follow the AD-7 rules, worked out here for fixtures only.
BudgetCardData foodCard({
  int limit = 8000,
  int carried = 0,
  int spent = 0,
  int daysLeft = 12,
  int streak = 0,
  bool carry = false,
}) {
  Money inr(int rupees) => Money(rupees * 100, 'INR');
  final maxHp = (limit - carried).clamp(0, limit);
  final hp = maxHp - spent;
  final ratio = maxHp <= 0
      ? (hp < 0 ? -1.0 : 0.0)
      : (hp / maxHp).clamp(-1.0, 1.0);
  final band = ratio < 0
      ? HpBand.debt
      : ratio < 0.4
      ? HpBand.low
      : HpBand.healthy;
  return BudgetCardData(
    view: BudgetView(
      budget: Budget(
        id: 'budget-food',
        categoryId: foodCategory.id,
        currency: 'INR',
        carryPenalty: carry,
        startedAt: 0,
      ),
      period: const TimeRange(0, 1),
      limit: inr(limit),
      maxHp: inr(maxHp),
      netSpend: inr(spent),
      hp: inr(hp),
      hpRatio: ratio,
      carried: inr(carried),
      periodStreak: streak,
    ),
    category: foodCategory,
    daysLeft: daysLeft,
    band: band,
  );
}

/// [child] in a light-themed English app, optionally with animations
/// disabled.
Widget budgetHarness(Widget child, {bool disableAnimations = false}) =>
    MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      theme: AppTheme.light,
      builder: (context, app) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(disableAnimations: disableAnimations),
        child: app!,
      ),
      home: Scaffold(
        body: Padding(padding: const EdgeInsets.all(20), child: child),
      ),
    );
