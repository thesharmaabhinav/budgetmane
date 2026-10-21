/// Where a sender rule came from (AD-9).
enum SenderRuleOrigin {
  /// Seeded from the bank registry by `applyRegistry`.
  registry,

  /// Added by the user.
  user,
}

/// What `SenderRepository.addUser` did.
enum AddSenderResult {
  /// A new `user` rule was inserted.
  added,

  /// A removed rule was re-enabled; its origin stays.
  reEnabled,

  /// An active rule already existed; nothing was written.
  alreadyAdded,
}

/// One row of `sender_rules` (AD-9): messages from [senderKey] are captured
/// while the rule [isActive]. Removing a rule sets [disabledAt]; the rule is
/// kept so the registry never re-adds it.
final class SenderRule {
  const SenderRule({
    required this.senderKey,
    this.bankId,
    required this.origin,
    this.disabledAt,
  });

  /// A normalized sender key (`normalizeSender(senderKey) == senderKey`).
  final String senderKey;

  /// The registry bank that owns [senderKey], or null.
  final String? bankId;

  final SenderRuleOrigin origin;

  /// When the rule was removed, UTC epoch ms; null while active.
  final int? disabledAt;

  bool get isActive => disabledAt == null;

  /// A copy with the given fields replaced. Pass `clearDisabledAt: true` to
  /// re-enable.
  SenderRule copyWith({
    String? bankId,
    SenderRuleOrigin? origin,
    int? disabledAt,
    bool clearDisabledAt = false,
  }) => SenderRule(
    senderKey: senderKey,
    bankId: bankId ?? this.bankId,
    origin: origin ?? this.origin,
    disabledAt: clearDisabledAt ? null : (disabledAt ?? this.disabledAt),
  );

  @override
  bool operator ==(Object other) =>
      other is SenderRule &&
      other.senderKey == senderKey &&
      other.bankId == bankId &&
      other.origin == origin &&
      other.disabledAt == disabledAt;

  @override
  int get hashCode => Object.hash(senderKey, bankId, origin, disabledAt);

  @override
  String toString() =>
      'SenderRule($senderKey, ${origin.name}'
      '${bankId == null ? '' : ', $bankId'}'
      '${isActive ? '' : ', disabled $disabledAt'})';
}
