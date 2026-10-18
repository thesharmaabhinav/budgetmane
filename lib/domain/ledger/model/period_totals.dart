import '../../money/model/money.dart';

/// What went out ([debits]) and came in ([credits]) over one period.
///
/// The type only holds the lists, unmodifiable; it does not check them.
/// `totalsFor` builds them with one non-zero [Money] per currency, never
/// summed across currencies (AD-4), the leading currency first and the rest
/// by ISO code.
final class PeriodTotals {
  PeriodTotals({List<Money> debits = const [], List<Money> credits = const []})
    : debits = List.unmodifiable(debits),
      credits = List.unmodifiable(credits);

  final List<Money> debits;
  final List<Money> credits;

  /// Whether nothing was counted: no debits and no credits.
  bool get isEmpty => debits.isEmpty && credits.isEmpty;

  @override
  bool operator ==(Object other) =>
      other is PeriodTotals &&
      _sameList(other.debits, debits) &&
      _sameList(other.credits, credits);

  @override
  int get hashCode =>
      Object.hash(Object.hashAll(debits), Object.hashAll(credits));

  @override
  String toString() => 'PeriodTotals(debits: $debits, credits: $credits)';
}

bool _sameList(List<Money> a, List<Money> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}
