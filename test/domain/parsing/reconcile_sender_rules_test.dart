import 'package:budgetmane/domain/parsing/model/bank.dart';
import 'package:budgetmane/domain/parsing/model/banks.dart';
import 'package:budgetmane/domain/parsing/model/sender_rule.dart';
import 'package:budgetmane/domain/parsing/rules/reconcile_sender_rules.dart';
import 'package:flutter_test/flutter_test.dart';

Bank bank(String id, List<String> keys) => Bank(
  bankId: id,
  name: id,
  sector: BankSector.privateSector,
  senderKeys: keys,
  coverage: BankCoverage.generic,
  formats: const [],
);

SenderRule registryRule(String key, String bankId) => SenderRule(
  senderKey: key,
  bankId: bankId,
  origin: SenderRuleOrigin.registry,
);

void main() {
  final registry = [
    bank('alpha', ['ALPHAB', 'ALPHAX']),
    bank('empty', []),
    bank('beta', ['BETABK']),
  ];

  test('an empty rule list gives every registry key in order', () {
    expect(reconcileSenderRules(registry, const []), [
      registryRule('ALPHAB', 'alpha'),
      registryRule('ALPHAX', 'alpha'),
      registryRule('BETABK', 'beta'),
    ]);
  });

  test('active and disabled rules both suppress their key', () {
    final rules = [
      registryRule('ALPHAB', 'alpha'),
      registryRule('BETABK', 'beta').copyWith(disabledAt: 5),
    ];
    expect(reconcileSenderRules(registry, rules), [
      registryRule('ALPHAX', 'alpha'),
    ]);
  });

  test('a user rule for a registry key suppresses it', () {
    const rules = [
      SenderRule(senderKey: 'ALPHAX', origin: SenderRuleOrigin.user),
    ];
    expect(reconcileSenderRules(registry, rules).map((r) => r.senderKey), [
      'ALPHAB',
      'BETABK',
    ]);
  });

  test('every returned rule is an active registry rule', () {
    for (final rule in reconcileSenderRules(registry, const [])) {
      expect(rule.origin, SenderRuleOrigin.registry);
      expect(rule.isActive, isTrue);
    }
  });

  test('the real registry yields one rule per distinct key', () {
    final owner = {
      for (final b in banks)
        for (final k in b.senderKeys) k: b.bankId,
    };
    final rules = reconcileSenderRules(banks, const []);
    expect(rules, hasLength(owner.length));
    expect(rules.map((r) => r.senderKey).toSet(), hasLength(owner.length));
    for (final r in rules) {
      expect(r.bankId, owner[r.senderKey], reason: r.senderKey);
    }
    expect(reconcileSenderRules(banks, rules), isEmpty);
  });

  test('SenderRule copyWith can clear disabledAt', () {
    final disabled = registryRule('ALPHAB', 'alpha').copyWith(disabledAt: 9);
    expect(disabled.isActive, isFalse);
    expect(
      disabled.copyWith(clearDisabledAt: true),
      registryRule('ALPHAB', 'alpha'),
    );
  });
}
