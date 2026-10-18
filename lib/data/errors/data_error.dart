/// A storage failure, rethrown by a repository in place of the drift or
/// SQLite exception in [cause].
///
/// The UI shows a localized message for it and never shows [toString].
final class DataError implements Exception {
  const DataError(this.cause, [this.stackTrace]);

  /// The underlying exception.
  final Object cause;

  /// Where [cause] was thrown, when known.
  final StackTrace? stackTrace;

  @override
  String toString() => 'DataError: $cause';
}
