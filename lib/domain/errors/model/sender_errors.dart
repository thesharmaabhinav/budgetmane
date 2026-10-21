import 'domain_error.dart';

/// Thrown when a sender the user typed does not normalize to a valid
/// `senderKey` (for example a phone number or a blank).
final class InvalidSenderError extends DomainError {
  const InvalidSenderError(this.rawSender);

  final String rawSender;

  @override
  String toString() => 'InvalidSenderError: "$rawSender"';
}
