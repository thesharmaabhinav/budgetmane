import '../../ledger/model/transaction.dart';
import '../model/bank.dart';
import '../model/confidence_hint.dart';
import 'parse_sms.dart';

/// The review card's confidence hint for [t]: [ConfidenceHint.high] when
/// `parseSms(t.senderKey, t.rawBody, registry)` reaches [autoAddThreshold],
/// else [ConfidenceHint.low], including when [t] has no `rawBody` or the
/// body no longer parses. Derived on read, never stored (AD-2).
ConfidenceHint reviewConfidence(Transaction t, List<Bank> registry) {
  final body = t.rawBody;
  if (body == null) return ConfidenceHint.low;
  final parsed = parseSms(t.senderKey, body, registry);
  if (parsed == null || parsed.confidence < autoAddThreshold) {
    return ConfidenceHint.low;
  }
  return ConfidenceHint.high;
}
