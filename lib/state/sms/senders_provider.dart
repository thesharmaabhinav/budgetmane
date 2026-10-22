import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/errors/model/sender_errors.dart';
import '../../domain/parsing/model/banks.dart';
import '../../domain/parsing/model/sender_rule.dart';
import '../../domain/parsing/rules/sender.dart';
import 'sender_repository_provider.dart';

/// One Senders row: an active [rule] and the name of the registry bank whose
/// `bankId` it carries, or null.
class SenderListItem {
  const SenderListItem(this.rule, this.bankName);

  final SenderRule rule;
  final String? bankName;
}

/// The Senders screen's groups. Disabled rules are never included.
class SendersView {
  const SendersView(this.seeded, this.user);

  /// Active `registry` rules, sorted by bank name and then key, with the
  /// rules that have no bank name last.
  final List<SenderListItem> seeded;

  /// Active `user` rules, sorted by key.
  final List<SenderListItem> user;
}

final Map<String, String> _bankNames = {
  for (final b in banks) b.bankId: b.name,
};

SenderListItem _item(SenderRule rule) =>
    SenderListItem(rule, rule.bankId == null ? null : _bankNames[rule.bankId]);

/// Groups and sorts [rules] into a [SendersView], dropping disabled rules.
SendersView sendersViewOf(List<SenderRule> rules) {
  final seeded = <SenderListItem>[];
  final user = <SenderListItem>[];
  for (final rule in rules) {
    if (!rule.isActive) continue;
    switch (rule.origin) {
      case SenderRuleOrigin.registry:
        seeded.add(_item(rule));
      case SenderRuleOrigin.user:
        user.add(_item(rule));
    }
  }
  seeded.sort((a, b) {
    final an = a.bankName;
    final bn = b.bankName;
    if (an == null && bn != null) return 1;
    if (an != null && bn == null) return -1;
    if (an != null && bn != null) {
      final byName = an.compareTo(bn);
      if (byName != 0) return byName;
    }
    return a.rule.senderKey.compareTo(b.rule.senderKey);
  });
  user.sort((a, b) => a.rule.senderKey.compareTo(b.rule.senderKey));
  return SendersView(seeded, user);
}

/// The active sender rules, grouped for the Senders screen.
///
/// A failed read is not retried, so the error reaches the UI at once.
final sendersProvider = StreamProvider.autoDispose<SendersView>(
  retry: (_, _) => null,
  (ref) => ref.watch(senderRepositoryProvider).watchAll().map(sendersViewOf),
);

/// What [SendersCommand.add] did.
enum SenderAddOutcome {
  /// A new `user` rule was stored.
  added,

  /// A removed rule was re-enabled.
  reEnabled,

  /// The sender is already active; nothing was written.
  alreadyAdded,

  /// The text is not a valid sender ID; nothing was written.
  invalid,
}

/// The result of [SendersCommand.add]: its outcome and the normalized key,
/// which is null when the outcome is [SenderAddOutcome.invalid].
typedef SenderAddResult = ({SenderAddOutcome outcome, String? senderKey});

/// The Senders commands. Neither touches the SMS channel or the sender
/// mirror; the capture filter picks changes up through the mirror sync.
final sendersCommandProvider = NotifierProvider<SendersCommand, void>(
  SendersCommand.new,
);

class SendersCommand extends Notifier<void> {
  @override
  void build() {}

  /// Adds the sender [raw] as a user rule, or re-enables it when removed.
  /// Throws a `DataError` when storage fails.
  Future<SenderAddResult> add(String raw) async {
    final key = normalizeSender(raw);
    final AddSenderResult result;
    try {
      result = await ref.read(senderRepositoryProvider).addUser(raw);
    } on InvalidSenderError {
      return (outcome: SenderAddOutcome.invalid, senderKey: null);
    }
    final outcome = switch (result) {
      AddSenderResult.added => SenderAddOutcome.added,
      AddSenderResult.reEnabled => SenderAddOutcome.reEnabled,
      AddSenderResult.alreadyAdded => SenderAddOutcome.alreadyAdded,
    };
    return (outcome: outcome, senderKey: key);
  }

  /// Removes [senderKey] (sets its `disabledAt`). Transactions already
  /// imported from it are left as they are. Throws a `DataError` when
  /// storage fails.
  Future<void> remove(String senderKey) =>
      ref.read(senderRepositoryProvider).remove(senderKey);
}
