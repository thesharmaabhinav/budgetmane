/// What one `SmsImportNotifier.drain()` did (AD-9 Draining).
final class DrainResult {
  const DrainResult({
    required this.added,
    required this.toReview,
    required this.dropped,
    required this.epoch,
  });

  /// New rows stored as `auto`. Claims and duplicates count in neither
  /// [added] nor [toReview].
  final int added;

  /// New rows stored as `review`.
  final int toReview;

  /// The last page's `dropped`: messages the store dropped at its cap and
  /// not yet acknowledged with `ackDropped`.
  final int dropped;

  /// The last page's store epoch, for `ackDropped`; 0 when no page was read.
  final int epoch;

  @override
  bool operator ==(Object other) =>
      other is DrainResult &&
      other.added == added &&
      other.toReview == toReview &&
      other.dropped == dropped &&
      other.epoch == epoch;

  @override
  int get hashCode => Object.hash(added, toReview, dropped, epoch);

  @override
  String toString() =>
      'DrainResult(added: $added, toReview: $toReview, '
      'dropped: $dropped, epoch: $epoch)';
}
