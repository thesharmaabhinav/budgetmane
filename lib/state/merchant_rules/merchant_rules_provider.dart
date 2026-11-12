import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/repositories/merchant_rule_repository.dart';
import '../../domain/ledger/model/merchant_rule.dart';
import '../clock_provider.dart';
import '../database_provider.dart';

/// The [MerchantRuleRepository] over [databaseProvider].
final merchantRuleRepositoryProvider = Provider<MerchantRuleRepository>(
  (ref) => MerchantRuleRepository(
    ref.watch(databaseProvider),
    ref.watch(clockProvider),
  ),
);

/// Every learned merchant rule, sorted by merchant, for the Merchant rules
/// screen.
///
/// A failed read is not retried, so the error reaches the UI at once.
final merchantRulesProvider = StreamProvider.autoDispose<List<MerchantRule>>(
  retry: (_, _) => null,
  (ref) => ref.watch(merchantRuleRepositoryProvider).watchAll(),
);

/// The Merchant rules commands.
final merchantRulesCommandProvider =
    NotifierProvider<MerchantRulesCommand, void>(MerchantRulesCommand.new);

class MerchantRulesCommand extends Notifier<void> {
  @override
  void build() {}

  /// Forgets the rule for [merchantKey]: the next import from that merchant
  /// uses the parser's category again. Transactions keep their category.
  /// Throws a `DataError` when storage fails.
  Future<void> remove(String merchantKey) =>
      ref.read(merchantRuleRepositoryProvider).remove(merchantKey);
}
