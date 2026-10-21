// The causes below are wrapped in a DataError (see data_error.dart).
/// The [DataError] cause when no sender rule has [senderKey].
final class SenderRuleNotFound implements Exception {
  const SenderRuleNotFound(this.senderKey);

  final String senderKey;

  @override
  String toString() => 'SenderRuleNotFound: $senderKey';
}
