import '../model/bank.dart';
import '../model/sender_rule.dart';

/// The rules to add so every key in [registry] has one (AD-9).
///
/// Returns one `registry` rule, active and carrying its bank's `bankId`, per
/// registry `senderKey` that has no rule in [rules] at all. A disabled rule
/// still counts, so a removed sender is never re-added; a user rule counts
/// too. The result is in registry order, and a key listed twice appears
/// once.
List<SenderRule> reconcileSenderRules(
  List<Bank> registry,
  Iterable<SenderRule> rules,
) {
  final seen = {for (final r in rules) r.senderKey};
  return [
    for (final bank in registry)
      for (final key in bank.senderKeys)
        if (seen.add(key))
          SenderRule(
            senderKey: key,
            bankId: bank.bankId,
            origin: SenderRuleOrigin.registry,
          ),
  ];
}
