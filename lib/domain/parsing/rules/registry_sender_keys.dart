import '../model/bank.dart';

/// Every sender key of every bank in [registry]: what the sender mirror
/// captures during onboarding, before the onboarding command has applied the
/// registry to `sender_rules` (AD-9 Mirror).
Set<String> registrySenderKeys(List<Bank> registry) => {
  for (final bank in registry) ...bank.senderKeys,
};
