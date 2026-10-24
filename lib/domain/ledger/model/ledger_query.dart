import '../../time/model/time_range.dart';
import 'transaction_direction.dart';

/// Which statuses the All transactions list shows.
enum LedgerStatusFilter {
  /// Every status.
  all,

  /// Rows that count toward totals (`auto` and `manual`).
  counted,

  /// Rows waiting for review.
  review,

  /// Rows the user ignored.
  ignored,
}

/// What the All transactions list shows: a [status] filter, a merchant
/// search [text] (trimmed and case-folded when matched; blank matches
/// everything), an optional [categoryId], an optional [range] (half-open,
/// on `occurredAt`), an optional [direction] and an optional [currency]
/// (matched against `amount.currency`, never `converted`). A value type, so
/// it can key a provider family.
final class LedgerQuery {
  const LedgerQuery({
    this.status = LedgerStatusFilter.all,
    this.text = '',
    this.categoryId,
    this.range,
    this.direction,
    this.currency,
  });

  final LedgerStatusFilter status;
  final String text;
  final String? categoryId;
  final TimeRange? range;
  final TransactionDirection? direction;
  final String? currency;

  @override
  bool operator ==(Object other) =>
      other is LedgerQuery &&
      other.status == status &&
      other.text == text &&
      other.categoryId == categoryId &&
      other.range == range &&
      other.direction == direction &&
      other.currency == currency;

  @override
  int get hashCode =>
      Object.hash(status, text, categoryId, range, direction, currency);

  @override
  String toString() =>
      'LedgerQuery(status: $status, text: "$text", categoryId: $categoryId, '
      'range: $range, direction: $direction, currency: $currency)';
}
