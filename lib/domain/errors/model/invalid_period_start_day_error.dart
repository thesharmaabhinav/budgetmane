import 'domain_error.dart';

/// Thrown when a period start day is outside 1–31.
final class InvalidPeriodStartDayError extends DomainError {
  const InvalidPeriodStartDayError(this.day);

  final int day;

  @override
  String toString() => 'InvalidPeriodStartDayError: $day is not in 1–31';
}
