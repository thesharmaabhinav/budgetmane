/// The named ranges that totals and insights are reported over.
enum RangeKind {
  /// Monday 00:00 local time to the next Monday.
  week,

  /// The calendar window: from the last calendar boundary to the next one.
  ///
  /// A budget's own period also clamps to its last reset, `startedAt` and
  /// `endedAt` (AD-6); that is a budget rule built on top of this window.
  period,

  /// The calendar year in local time.
  year,
}
