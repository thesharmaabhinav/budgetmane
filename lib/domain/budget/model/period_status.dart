/// How a closed period of a budget ended, as the past-periods list shows it.
/// Computed only by `periodStatus` in `domain/game/rules/period_status.dart`.
enum PeriodStatus {
  /// Final and survived (AD-8).
  survived,

  /// Final, not survived, and HP or survival HP below 0: it failed on
  /// spending.
  debt,

  /// Final with HP and survival HP at or above 0, but not survived for a
  /// structural reason: a partial first period or one ended by a reset.
  partial,

  /// Its grace window is still open, so it is not final yet and its survival
  /// is pending (AD-8).
  inGrace,
}
