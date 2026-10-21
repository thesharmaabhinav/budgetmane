import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/time/rules/local_time.dart';
import '../clock_provider.dart';
import '../transactions/transactions_provider.dart';

/// The Inbox: every `review` row, newest first, each with its local wall
/// clock.
///
/// A failed read is not retried, so the error reaches the UI at once.
final inboxProvider = StreamProvider.autoDispose<List<TransactionListItem>>(
  retry: (_, _) => null,
  (ref) {
    final clock = ref.watch(clockProvider);
    return ref
        .watch(transactionRepositoryProvider)
        .watchReview()
        .map(
          (list) => [
            for (final t in list)
              TransactionListItem(t, localWallClock(t.occurredAt, clock)),
          ],
        );
  },
);
