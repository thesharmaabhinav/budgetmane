/// A half-open span of time `[startUtcMs, endUtcMs)` in UTC epoch
/// milliseconds.
final class TimeRange {
  const TimeRange(this.startUtcMs, this.endUtcMs);

  final int startUtcMs;
  final int endUtcMs;

  /// Whether [utcMs] lies inside the range; the end is excluded.
  bool contains(int utcMs) => startUtcMs <= utcMs && utcMs < endUtcMs;

  @override
  bool operator ==(Object other) =>
      other is TimeRange &&
      other.startUtcMs == startUtcMs &&
      other.endUtcMs == endUtcMs;

  @override
  int get hashCode => Object.hash(startUtcMs, endUtcMs);

  @override
  String toString() => 'TimeRange($startUtcMs, $endUtcMs)';
}
