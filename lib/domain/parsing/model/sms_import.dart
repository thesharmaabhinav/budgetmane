import '../../ledger/model/transaction.dart';
import '../../ledger/model/transaction_status.dart';
import 'parsed_sms.dart';

/// One SMS for `TransactionRepository.importSms` (AD-9 Importing). Times are
/// UTC epoch ms.
sealed class SmsImport {
  const SmsImport({
    required this.rawSender,
    required this.body,
    required this.parsed,
    required this.categoryId,
    required this.nowMs,
  });

  /// The sender as typed or received, stored as `sender`.
  final String rawSender;

  /// The raw message text, stored as `rawBody`.
  final String body;

  /// What `parseSms` read from [body].
  final ParsedSms parsed;

  /// The resolved category (`resolveImportCategoryId`).
  final String categoryId;

  /// "Now": the new row's `createdAt`.
  final int nowMs;
}

/// A message the user pasted. It always lands in `review`, dated [nowMs].
final class PasteImport extends SmsImport {
  const PasteImport({
    required super.rawSender,
    required super.body,
    required super.parsed,
    required super.categoryId,
    required super.nowMs,
  });
}

/// A message captured from a notification, with its valid [senderKey].
final class CapturedImport extends SmsImport {
  const CapturedImport({
    required this.senderKey,
    required super.rawSender,
    required super.body,
    required this.receivedAtMs,
    required super.parsed,
    required super.categoryId,
    required this.status,
    required super.nowMs,
  });

  final String senderKey;

  /// When the message arrived: the new row's `occurredAt`.
  final int receivedAtMs;

  /// `auto` or `review`, for a new row; a claimed row keeps its own.
  final TransactionStatus status;
}

/// What `importSms` did.
sealed class ImportResult {
  const ImportResult();
}

/// A new row was stored.
final class Inserted extends ImportResult {
  const Inserted(this.transaction);

  final Transaction transaction;
}

/// A captured message claimed an unclaimed paste row; [transaction] is that
/// row as stored now.
final class Claimed extends ImportResult {
  const Claimed(this.transaction);

  final Transaction transaction;
}

/// The message is already stored; nothing was written.
final class Duplicate extends ImportResult {
  const Duplicate(this.existingStatus);

  /// The status of the row that already holds it.
  final TransactionStatus existingStatus;
}
