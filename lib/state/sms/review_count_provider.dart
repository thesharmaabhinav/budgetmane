import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../transactions/transactions_provider.dart';

/// How many rows wait in the Inbox (`status = review`): the Inbox badge and
/// Home's review prompt. A failed read is not retried.
final reviewCountProvider = StreamProvider<int>(
  retry: (_, _) => null,
  (ref) => ref.watch(transactionRepositoryProvider).watchReviewCount(),
);

/// [reviewCountProvider] as a stream, for the Inbox tab's `badgeCount`.
///
/// A broadcast stream: the first listener starts a `listenManual`
/// subscription on [ref] (firing at once with the current count), and the
/// last one leaving closes it, so a re-mounted listener subscribes again.
/// Only loaded counts are emitted: while loading or after an error the
/// badge shows nothing new.
Stream<int> watchReviewCount(WidgetRef ref) {
  ProviderSubscription<AsyncValue<int>>? subscription;
  late final StreamController<int> controller;
  controller = StreamController<int>.broadcast(
    onListen: () {
      subscription = ref.listenManual(reviewCountProvider, (_, next) {
        if (next case AsyncData(:final value)) controller.add(value);
      }, fireImmediately: true);
    },
    onCancel: () {
      subscription?.close();
      subscription = null;
    },
  );
  return controller.stream;
}
