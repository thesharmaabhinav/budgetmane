import '../../parsing/model/bank.dart';
import '../model/transaction.dart';
import '../model/transaction_status.dart';
import 'ledger_filter.dart';

/// The merchant `parseSms` gives a message that names none and comes from no
/// registry bank.
const String kUnknownMerchant = 'Unknown';

final RegExp _whitespace = RegExp(r'\s+');

/// The key a merchant rule is stored under: [merchant] trimmed, every run of
/// whitespace collapsed to one space, then case-folded with [foldCase]. So
/// "GROWW " and "Groww" share the key `groww`.
String merchantKey(String merchant) =>
    foldCase(merchant.trim().replaceAll(_whitespace, ' '));

/// The key a category pick on [t] may be remembered under, or null when it
/// must not be: [t] is not imported (no `sourceHash`), its merchant is
/// [kUnknownMerchant], or its merchant's key equals the key of a [registry]
/// bank's name (the parser names the bank when the message names no
/// merchant). The pick still changes [t]'s category either way.
String? learnableMerchantKey(Transaction t, List<Bank> registry) {
  if (t.sourceHash == null) return null;
  final key = merchantKey(t.merchant);
  if (key.isEmpty || key == merchantKey(kUnknownMerchant)) return null;
  for (final bank in registry) {
    if (merchantKey(bank.name) == key) return null;
  }
  return key;
}

/// The ids of the [rows] still in `review` whose merchant has [key], other
/// than [exceptId], in their given order: the waiting cards a new rule
/// moves. `auto`, `manual` and `ignored` rows are never included.
List<String> reviewIdsForMerchant(
  Iterable<Transaction> rows,
  String key, {
  String? exceptId,
}) => [
  for (final t in rows)
    if (t.status == TransactionStatus.review &&
        t.id != exceptId &&
        merchantKey(t.merchant) == key)
      t.id,
];
