import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/parsing/model/banks.dart';
import '../../domain/parsing/model/confidence_hint.dart';
import '../../domain/parsing/rules/review_confidence.dart';
import '../../domain/time/rules/local_time.dart';
import '../clock_provider.dart';
import '../transactions/transactions_provider.dart';

/// One Inbox row: the review [item] and its [confidence] hint, re-derived
/// from the raw SMS against [banks] (never stored, AD-2).
class ReviewItem {
  const ReviewItem(this.item, this.confidence);

  final TransactionListItem item;
  final ConfidenceHint confidence;
}

/// The Inbox: every `review` row, newest first, each with its local wall
/// clock and confidence hint.
///
/// A failed read is not retried, so the error reaches the UI at once.
final inboxProvider = StreamProvider.autoDispose<List<ReviewItem>>(
  retry: (_, _) => null,
  (ref) {
    final clock = ref.watch(clockProvider);
    return ref
        .watch(transactionRepositoryProvider)
        .watchReview()
        .map(
          (list) => [
            for (final t in list)
              ReviewItem(
                TransactionListItem(t, localWallClock(t.occurredAt, clock)),
                reviewConfidence(t, banks),
              ),
          ],
        );
  },
);
