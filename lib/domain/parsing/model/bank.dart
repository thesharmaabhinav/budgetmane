import 'package:collection/collection.dart';

import 'format_row.dart';

/// How far the parser is proven for a bank (AD-9).
enum BankCoverage {
  /// Has debit and credit fixtures in `test/fixtures/sms/<bankId>.yaml`.
  verified,

  /// Not yet proven by debit and credit fixtures; parsed by the generic
  /// patterns plus any format rows the bank has.
  generic,
}

/// The RBI group a bank is listed under.
enum BankSector {
  publicSector,
  privateSector,
  smallFinance,
  payments,
  localArea,
  foreign,
}

/// One entry of the bank registry `banks.dart` (AD-9).
final class Bank {
  const Bank({
    required this.bankId,
    required this.name,
    required this.sector,
    required this.senderKeys,
    required this.coverage,
    required this.formats,
  });

  /// A short common name matching `^[a-z][a-z0-9_]*$`, such as `sbi`.
  final String bankId;

  /// The name as the RBI list spells it.
  final String name;

  /// The RBI group the bank is listed under.
  final BankSector sector;

  /// Normalized sender keys (`normalizeSender(key) == key`) this bank sends
  /// from. Empty when no key has a qualifying source.
  final List<String> senderKeys;

  /// Whether the parser is proven for this bank.
  final BankCoverage coverage;

  /// Bank-specific format rows, tried before the generic patterns.
  final List<FormatRow> formats;

  static const _keysEquality = ListEquality<String>();
  static const _formatsEquality = ListEquality<FormatRow>();

  @override
  bool operator ==(Object other) =>
      other is Bank &&
      other.bankId == bankId &&
      other.name == name &&
      other.sector == sector &&
      _keysEquality.equals(other.senderKeys, senderKeys) &&
      other.coverage == coverage &&
      _formatsEquality.equals(other.formats, formats);

  @override
  int get hashCode => Object.hash(
    bankId,
    name,
    sector,
    _keysEquality.hash(senderKeys),
    coverage,
    _formatsEquality.hash(formats),
  );

  @override
  String toString() =>
      'Bank(bankId: $bankId, name: $name, sector: $sector, '
      'senderKeys: $senderKeys, coverage: $coverage, formats: $formats)';
}
