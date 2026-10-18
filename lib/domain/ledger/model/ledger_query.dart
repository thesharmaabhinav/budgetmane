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
/// everything) and an optional [categoryId]. A value type, so it can key a
/// provider family.
final class LedgerQuery {
  const LedgerQuery({
    this.status = LedgerStatusFilter.all,
    this.text = '',
    this.categoryId,
  });

  final LedgerStatusFilter status;
  final String text;
  final String? categoryId;

  @override
  bool operator ==(Object other) =>
      other is LedgerQuery &&
      other.status == status &&
      other.text == text &&
      other.categoryId == categoryId;

  @override
  int get hashCode => Object.hash(status, text, categoryId);

  @override
  String toString() =>
      'LedgerQuery(status: $status, text: "$text", categoryId: $categoryId)';
}
