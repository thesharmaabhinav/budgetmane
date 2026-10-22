import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/errors/sms_channel_error.dart';
import '../../domain/parsing/model/banks.dart';
import '../../domain/parsing/rules/registry_sender_keys.dart';
import '../onboarding/onboarding_draft_provider.dart';
import '../settings/settings_provider.dart';
import 'sender_repository_provider.dart';
import 'sms_capture_available_provider.dart';

/// The keys of the active sender rules, re-emitted whenever `sender_rules`
/// changes (and again after the database provider is invalidated).
///
/// A failed read is not retried.
final activeSenderKeysProvider = StreamProvider<Set<String>>(
  retry: (_, _) => null,
  (ref) => ref
      .watch(senderRepositoryProvider)
      .watchAll()
      .map(
        (rules) => {
          for (final rule in rules)
            if (rule.isActive) rule.senderKey,
        },
      ),
);

/// The sender-key mirror sync (AD-9 Mirror): the only caller of
/// `SmsChannelClient.setSenderKeys`.
///
/// In a flavor with capture it pushes, after onboarding, the active sender
/// keys when `readSms` is on, else an empty set. Before onboarding is done
/// it pushes the registry-derived keys while the onboarding draft has
/// `readSms` set, else an empty set. It pushes only from loaded data, never from a
/// loading or error state, and pushes again on every later emission without
/// de-duplicating, including the first one after the database provider is
/// invalidated. It never clears pending messages.
///
/// It must stay listened (`bootstrap` and `SmsImportNotifier` do), so it
/// rebuilds as soon as its sources change.
final smsSenderMirrorProvider = NotifierProvider<SmsSenderMirror, void>(
  SmsSenderMirror.new,
);

class SmsSenderMirror extends Notifier<void> {
  final Completer<void> _firstPush = Completer<void>();

  /// Completes after the first push attempt (whether it succeeded or not),
  /// or once the flavor flag is known to be `false` or has failed, so the
  /// app-start drain runs after the mirror holds the loaded keys.
  Future<void> get firstPush => _firstPush.future;

  @override
  void build() {
    final hasNotify = ref.watch(flavorHasNotifyProvider);
    switch (hasNotify) {
      case AsyncData(value: true):
        break;
      case AsyncData() || AsyncError():
        // No capture in this flavor, or the flag can't be read: no push.
        _completeFirst();
        return;
      default:
        return;
    }
    final onboarded = ref.watch(
      settingsProvider.select((s) => s.onboardingDone),
    );
    if (!onboarded) {
      // During onboarding: the registry keys once "Turn on SMS capture" set
      // the draft's readSms, so SMS arriving meanwhile are buffered.
      final draftOn = ref.watch(
        onboardingDraftProvider.select((s) => s.readSms),
      );
      unawaited(_push(draftOn ? registrySenderKeys(banks) : const {}));
      return;
    }
    final wanted = ref.watch(settingsProvider.select((s) => s.readSms));
    if (!wanted) {
      unawaited(_push(const {}));
      return;
    }
    switch (ref.watch(activeSenderKeysProvider)) {
      case AsyncData(:final value):
        unawaited(_push(value));
      case AsyncError(:final error):
        // Nothing to push from an error; don't hold up the start drain.
        if (kDebugMode) debugPrint('Sender keys failed to load: $error');
        _completeFirst();
      default:
        break;
    }
  }

  Future<void> _push(Set<String> keys) async {
    try {
      await ref.read(smsChannelClientProvider).setSenderKeys(keys);
    } on SmsChannelError catch (error) {
      if (kDebugMode) debugPrint('setSenderKeys failed: $error');
    } finally {
      _completeFirst();
    }
  }

  void _completeFirst() {
    if (!_firstPush.isCompleted) _firstPush.complete();
  }
}
