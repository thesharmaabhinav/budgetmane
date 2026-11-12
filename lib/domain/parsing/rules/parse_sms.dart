// Ported from Kharcha's mobile/src/lib/parser.ts (MIT). See CREDITS.md.

import '../../errors/model/domain_error.dart';
import '../../ledger/model/category_seed.dart';
import '../../ledger/model/transaction_direction.dart';
import '../../money/model/iso4217.dart';
import '../../money/model/money.dart';
import '../../money/rules/parse_money.dart';
import '../model/bank.dart';
import '../model/format_row.dart';
import '../model/parsed_sms.dart';

/// The confidence at or above which a captured message may be counted
/// without review (AD-9). The only definition.
const double autoAddThreshold = 0.9;

/// Kharcha's cap on one transaction, in major units.
const int _maxMajorUnits = 10000000;

/// Kharcha's cap on a body's length.
const int _maxBodyLength = 4000;

/// The merchant when neither the body nor the sender names one.
const String _unknownMerchant = 'Unknown';

/// A currency token: an alias, or an uppercase ISO-4217 code (checked in
/// code, because the patterns are case-insensitive).
const String _currencyToken = r'(\bRs\.?|\bINR|₹|\bUS\$|\b[A-Z]{3}\b)';

/// An alias-only currency token, for the non-contextual fallback.
const String _aliasToken = r'(\bRs\.?|\bINR|₹|\bUS\$)';

/// An amount: a digit, then digits and commas, with optional decimals. The
/// decimals are checked against the currency's exponent by `parseMoney`.
const String _number = r'(\d[\d,]*(?:\.\d+)?)';

RegExp _ci(String source) => RegExp(source, caseSensitive: false);

final RegExp _amountPattern = _ci('$_aliasToken\\s*$_number');

/// Each has the currency token in group 1 and the amount in group 2.
final List<RegExp> _contextualAmountPatterns = [
  _ci(
    r'\b(?:debited by|credited by|spent|paid|received)\s*'
    '(?:$_currencyToken\\s*)?$_number',
  ),
  _ci(
    '$_currencyToken\\s*$_number\\s*(?:has been|was|is)?\\s*'
    r'(?:debited|credited|spent|paid|received|withdrawn|deposited)\b',
  ),
];

final RegExp _debitPattern = _ci(
  r'\b(debit(?:ed)?|spent|paid|purchase|withdrawn|sent|transferred)\b',
);
final RegExp _creditPattern = _ci(
  r'\b(credit(?:ed)?|received|refund|deposited)\b',
);

/// A refund is money coming back, whatever purchase it names.
final RegExp _refundPattern = _ci(r'\brefund(?:ed)?\b');

/// "Credit card" and "debit card" name an instrument, not a direction.
final RegExp _cardWords = _ci(r'\b(?:credit|debit)\s+card\b');

/// Safety boilerplate on real alerts ("Do not share your OTP/PIN with
/// anyone."), removed before the OTP and promo checks.
final RegExp _safetyAdvice = _ci(
  r"\b(?:do not|don[’']t|never)\s+share\s+(?:your\s+)?"
  r'(?:otp|pin|password|cvv)\b[^.!?]*[.!?]?',
);

final RegExp _otpPattern = _ci(
  r'\b(otp|one.time.password|verification code|login code|do not share|'
  r'valid for \d+ min(?:ute)?s?)\b',
);
final RegExp _promoPattern = _ci(
  r'\b(cashback offer|discount|coupon|apply now|limited time|shop now|'
  r'sale ends|pre.approved loan)\b',
);
final RegExp _referencePattern = _ci(
  r'(?:UPI\s*Ref|Ref(?:erence)?\s*(?:no|number)?|RRN|UTR)\s*[:#.-]?\s*'
  r'([A-Z0-9]{8,})',
);
final RegExp _accountPattern = _ci(
  r'\b(?:A\/c|Acct|Account|Card)\s*(?:no\.?\s*)?(?:[Xx*·-]+)?\s*(\d{3,4})\b',
);

/// Balance wording right before a fallback amount: that amount is the
/// balance, not the transaction.
final RegExp _balanceBefore = _ci(
  r'\b(?:(?:avl|available)\.?\s*)?bal(?:ance)?\.?\s*(?:is\s*)?[:-]?\s*$',
);

/// A `.` or `;` ends a merchant only when a space or the end follows, so
/// `rahul.k@oksbi` and `amazon.in` stay whole.
const String _sentenceEnd = r'[.;](?:\s|$)';

final List<RegExp> _merchantPatterns = [
  _ci(
    r'\b(?:to\s+VPA|trf\s+to|paid\s+to)\s+([A-Z0-9._@ -]+?)'
    '(?=\\s*\\(|\\s+Ref|\\s+on\\s+\\d|$_sentenceEnd|\$)',
  ),
  _ci(
    r'\b(?:at|from)\s+(?:VPA\s+)?([A-Z][A-Z0-9&._@ -]+?)'
    r'(?=\s+via\s+(?:UPI|IMPS|NEFT|RTGS|card)\b|\s+on\s+\d|\s*\(|'
    '$_sentenceEnd|\$)',
  ),
  _ci(
    r'\b(?:NEFT|IMPS|RTGS)\s+(?:to|from)\s+([A-Z0-9 &._-]+?)'
    '(?=\\s+on\\s+\\d|\\s*\\(|$_sentenceEnd|\$)',
  ),
];
final RegExp _merchantTail = _ci(r'\s+(?:Ref|UPI|via)$');

/// A merchant candidate that is really the user's own account.
final RegExp _accountWording = _ci(
  r'^(?:your\s+)?(?:a\/?c|acct|account|savings|current|card)\b',
);

final RegExp _whitespace = RegExp(r'\s+');
final RegExp _wordStart = RegExp(r'\b\p{L}', unicode: true);
final RegExp _letterRun = RegExp(r'(\p{L})(\p{L}+)', unicode: true);
final RegExp _isoCode = RegExp(r'^[A-Z]{3}$');

/// Uppercase words that sit before numbers in bank SMS and are never
/// currencies.
const Set<String> _notCurrencies = {
  'REF',
  'VPA',
  'UPI',
  'ATM',
  'RRN',
  'UTR',
  'AVL',
  'BAL',
  'POS',
  'TXN',
};

/// The ISO code for each alias, keyed lowercase.
const Map<String, String> _aliases = {
  'rs': 'INR',
  'rs.': 'INR',
  'inr': 'INR',
  '₹': 'INR',
  r'us$': 'USD',
};

final List<(RegExp, String)> _categoryRules = [
  // BudgetMane: investment platforms first, so a broker's name wins over a
  // generic word later in the body. Dhan is left out (it is a common name
  // and word); merchant memory learns it after one pick.
  (
    RegExp(
      r'\b(?:groww|nextbillion|zerodha|angel\s*(?:one|broking)|ind\s*money|'
      r'upstox|rksv|kuvera|paytm\s*money|et\s*money|smallcase)',
    ),
    kInvestmentsSlug,
  ),
  (
    RegExp(r'\b(?:swiggy|zomato|restaurant|cafe\b|coffee|domino|food\b)'),
    'food',
  ),
  (
    RegExp(r'\b(?:blinkit|zepto|bigbasket|grocer|supermarket|dmart)'),
    'groceries',
  ),
  (
    RegExp(r'\b(?:uber|ola\b|metro\b|irctc|flight|bus\b|travel|petrol|fuel)'),
    'travel',
  ),
  (
    RegExp(r'\b(?:electric|airtel|jio\b|water bill|rent\b|broadband|utility)'),
    'bills',
  ),
  (
    RegExp(r'\b(?:amazon|flipkart|myntra|shopping|store|book\s*(?:mart|shop))'),
    'shopping',
  ),
  (
    RegExp(r'\b(?:pharm|apollo|hospital|clinic|doctor|medicine|health)'),
    'health',
  ),
  (RegExp(r'\b(?:netflix|spotify|movie|cinema|prime video)'), 'entertainment'),
  // BudgetMane: SIP, mutual-fund, exchange and clearing wording last, so a
  // café, store or other merchant keyword wins.
  (
    RegExp(
      r'\b(?:mutual\s*funds?|sip\b|bse\s*star|nse\b|bse\b|iccl\b|'
      r'indian\s*clearing|nse\s*clearing)',
    ),
    kInvestmentsSlug,
  ),
];

/// The category slug [merchant] and [body] get from Kharcha's keyword table
/// plus BudgetMane's investment rules (platform names first, SIP and
/// mutual-fund wording last), matched case-insensitively: one of
/// `kCategorySeeds`' slugs, [kTransfersSlug] when nothing matches.
String categorySlugFor(String merchant, String body) {
  final text = '$merchant $body'.toLowerCase();
  for (final (pattern, slug) in _categoryRules) {
    if (pattern.hasMatch(text)) return slug;
  }
  return kTransfersSlug;
}

/// Parses one bank SMS [body] into a transaction, or null when it is not one
/// (AD-9). [senderKey] is the normalized sender; [registry] is the bank list.
///
/// In order: a body that is empty, longer than 4000 characters, or has OTP
/// or promotional wording is null. Then the format rows of the bank owning
/// [senderKey] are tried in order, and the first match wins; a row that does
/// not compile or names a group the pattern lacks is skipped. A row that
/// matches but whose amount or currency is invalid makes the result null; it
/// does not fall through to the generic patterns. Otherwise the generic
/// patterns decide. Amounts are exact; an unknown currency, a zero amount,
/// too many decimals or more than 10,000,000 major units is null. Safety
/// advice such as "Do not share your OTP" is ignored by the OTP check.
///
/// It is pure and never throws.
ParsedSms? parseSms(String? senderKey, String body, List<Bank> registry) {
  if (!_isTransactionMessage(body)) return null;
  final bank = senderKey == null ? null : _bankFor(senderKey, registry);
  if (bank != null) {
    for (final row in bank.formats) {
      final result = _parseRow(row, body, bank);
      if (result is _Parsed) return result.sms;
      if (result is _Rejected) return null;
    }
  }
  return _parseGeneric(body, bank);
}

bool _isTransactionMessage(String body) {
  if (body.isEmpty || body.length > _maxBodyLength) return false;
  final text = body.replaceAll(_safetyAdvice, ' ');
  return !_otpPattern.hasMatch(text) && !_promoPattern.hasMatch(text);
}

Bank? _bankFor(String senderKey, List<Bank> registry) {
  for (final bank in registry) {
    if (bank.senderKeys.contains(senderKey)) return bank;
  }
  return null;
}

/// What one format row made of a body.
sealed class _RowResult {
  const _RowResult();
}

/// The row does not apply; try the next one.
final class _Skipped extends _RowResult {
  const _Skipped();
}

/// The row matched but its amount or currency is invalid.
final class _Rejected extends _RowResult {
  const _Rejected();
}

final class _Parsed extends _RowResult {
  const _Parsed(this.sms);
  final ParsedSms sms;
}

_RowResult _parseRow(FormatRow row, String body, Bank bank) {
  final confidence = row.confidence;
  if (!(confidence >= 0 && confidence <= 1)) return const _Skipped();
  final RegExp pattern;
  try {
    pattern = RegExp(row.pattern, caseSensitive: false);
  } on FormatException {
    return const _Skipped();
  }
  final match = pattern.firstMatch(body);
  if (match == null) return const _Skipped();

  final groups = [
    row.amountGroup,
    row.merchantGroup,
    row.currencyGroup,
    row.accountGroup,
    row.referenceGroup,
  ];
  for (final group in groups) {
    if (group != null && (group < 1 || group > match.groupCount)) {
      return const _Skipped();
    }
  }
  String? read(int? group) => group == null ? null : match.group(group);

  final amountText = read(row.amountGroup);
  if (amountText == null) return const _Skipped();
  final token = read(row.currencyGroup)?.trim();
  final currency = token == null || token.isEmpty
      ? 'INR'
      : _aliases[token.toLowerCase()] ?? token.toUpperCase();
  final amount = _money(amountText, currency);
  if (amount == null) return const _Rejected();

  final merchant = read(row.merchantGroup)?.trim() ?? '';
  final account = read(row.accountGroup)?.trim();
  final reference = read(row.referenceGroup)?.trim();
  return _Parsed(
    ParsedSms(
      amount: amount,
      direction: row.direction,
      merchant: _displayMerchant(merchant, bank),
      categorySlug: categorySlugFor(merchant, body),
      confidence: confidence,
      accountLast4: account == null || account.isEmpty ? null : account,
      reference: reference == null || reference.isEmpty ? null : reference,
    ),
  );
}

ParsedSms? _parseGeneric(String body, Bank? bank) {
  final direction = _transactionDirection(body);
  if (direction == null) return null;
  final amount = _transactionAmount(body);
  if (amount == null) return null;
  final merchant = _transactionMerchant(body);
  final account = _accountPattern.firstMatch(body)?.group(1);
  final reference = _referencePattern.firstMatch(body)?.group(1);
  return ParsedSms(
    amount: amount.money,
    direction: direction,
    merchant: _displayMerchant(merchant, bank),
    categorySlug: categorySlugFor(merchant, body),
    confidence: _transactionConfidence(
      merchant,
      account,
      reference,
      contextual: amount.contextual,
    ),
    accountLast4: account,
    reference: reference,
  );
}

String _displayMerchant(String merchant, Bank? bank) =>
    merchant.isEmpty ? (bank?.name ?? _unknownMerchant) : _titleCase(merchant);

/// A refund is a credit; otherwise debit words XOR credit words, ignoring
/// "credit card" and "debit card".
TransactionDirection? _transactionDirection(String body) {
  if (_refundPattern.hasMatch(body)) return TransactionDirection.credit;
  final text = body.replaceAll(_cardWords, 'card');
  final debit = _debitPattern.hasMatch(text);
  final credit = _creditPattern.hasMatch(text);
  if (debit == credit) return null;
  return debit ? TransactionDirection.debit : TransactionDirection.credit;
}

/// The amount from the first contextual phrase whose token is a currency,
/// else from the first currency-prefixed number that is not a balance; null
/// when there is none or that amount is invalid.
({Money money, bool contextual})? _transactionAmount(String body) {
  for (final pattern in _contextualAmountPatterns) {
    for (final match in pattern.allMatches(body)) {
      final currency = _contextualCurrency(match.group(1));
      if (currency == null) continue;
      final money = _money(match.group(2)!, currency);
      return money == null ? null : (money: money, contextual: true);
    }
  }
  for (final match in _amountPattern.allMatches(body)) {
    if (_balanceBefore.hasMatch(body.substring(0, match.start))) continue;
    final money = _money(
      match.group(2)!,
      _aliases[match.group(1)!.toLowerCase()]!,
    );
    return money == null ? null : (money: money, contextual: false);
  }
  return null;
}

/// The currency a contextual phrase's [token] names: INR with no token, the
/// alias's code, or an uppercase ISO-4217 code. Null when the token is a
/// word or an uppercase code not in ISO-4217: the phrase is not an amount
/// (decision of 2026-10-21 in the spec).
String? _contextualCurrency(String? token) {
  if (token == null) return 'INR';
  final alias = _aliases[token.toLowerCase()];
  if (alias != null) return alias;
  if (!_isoCode.hasMatch(token) || _notCurrencies.contains(token)) return null;
  return Iso4217.isValid(token) ? token : null;
}

/// [number] (commas allowed) in [currency], exactly, or null when it is not
/// a valid amount above 0 and at most 10,000,000 major units.
Money? _money(String number, String currency) {
  try {
    final money = parseMoney(number.replaceAll(',', ''), currency);
    var cap = _maxMajorUnits;
    for (var i = 0; i < money.exponent; i++) {
      cap *= 10;
    }
    return money.amountMinor > cap ? null : money;
  } on DomainError {
    return null;
  }
}

String _transactionMerchant(String body) {
  for (final pattern in _merchantPatterns) {
    var start = 0;
    while (start <= body.length) {
      final match = pattern.allMatches(body, start).firstOrNull;
      if (match == null) break;
      final merchant = match.group(1)?.trim() ?? '';
      if (merchant.isNotEmpty && !_accountWording.hasMatch(merchant)) {
        return merchant.replaceFirst(_merchantTail, '').trim();
      }
      start = match.start + 1;
    }
  }
  return '';
}

double _transactionConfidence(
  String merchant,
  String? accountLast4,
  String? reference, {
  required bool contextual,
}) {
  var base = 0.45;
  if (merchant.isNotEmpty && accountLast4 != null && reference != null) {
    base = 0.95;
  } else if (merchant.isNotEmpty && accountLast4 != null) {
    base = 0.84;
  } else if (merchant.isNotEmpty) {
    base = 0.68;
  }
  return contextual ? base : (base < 0.68 ? base : 0.68);
}

String _titleCase(String input) => input
    .trim()
    .replaceAll(_whitespace, ' ')
    .replaceAllMapped(_wordStart, (m) => m[0]!.toUpperCase())
    .replaceAllMapped(_letterRun, (m) => '${m[1]}${m[2]!.toLowerCase()}');
