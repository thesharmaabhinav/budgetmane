import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/budget/model/home_health_data.dart';
import '../../domain/budget/rules/display.dart';
import 'budget_views_provider.dart';
import 'budgets_provider.dart';

/// What Home's health card shows: [overallHealthProvider] with its band and
/// whole percent, and the bars of [budgetCardsProvider]. An error from
/// either source passes through, and it stays loading until both have a
/// value.
final homeHealthProvider = Provider<AsyncValue<HomeHealthData>>((ref) {
  final overall = ref.watch(overallHealthProvider);
  final cards = ref.watch(budgetCardsProvider);
  for (final source in <AsyncValue<Object?>>[overall, cards]) {
    if (source.hasError) {
      return AsyncError(source.error!, source.stackTrace ?? StackTrace.empty);
    }
  }
  if (!overall.hasValue || !cards.hasValue) return const AsyncLoading();
  final o = overall.requireValue;
  return AsyncData(
    HomeHealthData(
      overall: o,
      band: o == null ? null : hpBandOf(o),
      percent: o == null ? null : healthPercent(o),
      bars: cards.requireValue,
    ),
  );
});
