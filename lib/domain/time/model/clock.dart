/// The source of "now" and of the device's local time zone.
///
/// Every domain rule that needs the current instant or local time takes a
/// [Clock], so tests can fix both. Instants are UTC epoch milliseconds.
abstract interface class Clock {
  /// The current instant, in UTC epoch milliseconds.
  int nowUtcMs();

  /// The local time zone's offset from UTC at the instant [utcMs].
  Duration localOffsetAt(int utcMs);
}
