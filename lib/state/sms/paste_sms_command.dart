import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/errors/model/domain_error.dart';
import '../../domain/ledger/model/transaction_status.dart';
import '../../domain/ledger/rules/import_category.dart';
import '../../domain/parsing/model/banks.dart';
import '../../domain/parsing/model/sms_import.dart';
import '../../domain/parsing/rules/parse_sms.dart';
import '../../domain/parsing/rules/sender.dart';
import '../categories/categories_provider.dart';
import '../clock_provider.dart';
import '../merchant_rules/merchant_rules_provider.dart';
import '../transactions/transactions_provider.dart';

/// What [PasteSmsCommand.paste] did.
enum PasteOutcome {
  /// A new `review` row was stored.
  added,

  /// The message is already stored and still in review.
  alreadyInInbox,

  /// The message is already stored and was approved, added or ignored.
  alreadyImported,

  /// The message is empty or could not be read; nothing was stored.
  unreadable,
}

/// The Paste SMS command (AD-9 Importing: paste). The UI imports a pasted
/// message only through it.
final pasteSmsCommandProvider = NotifierProvider<PasteSmsCommand, void>(
  PasteSmsCommand.new,
);

class PasteSmsCommand extends Notifier<void> {
  @override
  void build() {}

  /// Parses [body] from [sender] with `parseSms` (generic patterns only when
  /// the sender is blank or not a valid `senderKey`), resolves its category
  /// (a merchant rule wins; else an unknown or archived slug lands in
  /// `transfers`) and imports it as a paste, dated now.
  ///
  /// A blank body, a body that does not parse, or a parse the
  /// `Transaction` constructor refuses is [PasteOutcome.unreadable] and
  /// stores nothing. Throws a `DataError` when reading or writing fails, and
  /// a [StateError] on a broken invariant: no `transfers` category (the seed
  /// rules it out), or a paste that claimed a row (only a captured message
  /// claims).
  Future<PasteOutcome> paste({
    required String sender,
    required String body,
  }) async {
    if (body.trim().isEmpty) return PasteOutcome.unreadable;
    final parsed = parseSms(normalizeSender(sender), body, banks);
    if (parsed == null) return PasteOutcome.unreadable;
    final categories = await ref.read(categoryRepositoryProvider).getAll();
    final rules = await ref.read(merchantRuleRepositoryProvider).getAll();
    final categoryId = resolveImportCategoryId(
      parsed.categorySlug,
      categories,
      merchant: parsed.merchant,
      rules: rules,
    );
    final ImportResult result;
    try {
      result = await ref
          .read(transactionRepositoryProvider)
          .importSms(
            PasteImport(
              rawSender: sender,
              body: body,
              parsed: parsed,
              categoryId: categoryId,
              nowMs: ref.read(clockProvider).nowUtcMs(),
            ),
          );
    } on DomainError {
      return PasteOutcome.unreadable;
    }
    return switch (result) {
      Inserted() => PasteOutcome.added,
      Duplicate(existingStatus: TransactionStatus.review) =>
        PasteOutcome.alreadyInInbox,
      Duplicate() => PasteOutcome.alreadyImported,
      // A paste never claims; only a captured message does.
      Claimed() => throw StateError('A paste claimed a row'),
    };
  }
}
