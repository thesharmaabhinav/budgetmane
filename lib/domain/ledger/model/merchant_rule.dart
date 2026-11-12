/// One row of `merchant_rules`: SMS imports from the merchant whose key is
/// [merchantKey] land in [categoryId], because the user picked that category
/// for one of its review rows.
///
/// [merchant] is the display name the rule was learned from, and
/// [updatedAt] is UTC epoch ms.
final class MerchantRule {
  const MerchantRule({
    required this.merchantKey,
    required this.merchant,
    required this.categoryId,
    required this.updatedAt,
  });

  /// `merchantKey(merchant)`: trimmed, whitespace collapsed, case-folded.
  final String merchantKey;
  final String merchant;
  final String categoryId;
  final int updatedAt;

  @override
  bool operator ==(Object other) =>
      other is MerchantRule &&
      other.merchantKey == merchantKey &&
      other.merchant == merchant &&
      other.categoryId == categoryId &&
      other.updatedAt == updatedAt;

  @override
  int get hashCode => Object.hash(merchantKey, merchant, categoryId, updatedAt);

  @override
  String toString() =>
      'MerchantRule($merchantKey -> $categoryId, "$merchant", $updatedAt)';
}
