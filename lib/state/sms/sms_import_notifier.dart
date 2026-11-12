import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/errors/data_error.dart';
import '../../data/errors/sms_channel_error.dart';
import '../../data/sms/sms_channel_client.dart';
import '../../domain/errors/model/domain_error.dart';
import '../../domain/ledger/model/transaction_status.dart';
import '../../domain/ledger/rules/import_category.dart';
import '../../domain/parsing/model/banks.dart';
import '../../domain/parsing/model/drain_result.dart';
import '../../domain/parsing/model/sms_capture_state.dart';
import '../../domain/parsing/model/sms_import.dart';
import '../../domain/parsing/rules/parse_sms.dart';
import '../../domain/parsing/rules/sender.dart';
import '../backup/restoring_provider.dart';
import '../categories/categories_provider.dart';
import '../clock_provider.dart';
import '../merchant_rules/merchant_rules_provider.dart';
import '../settings/settings_provider.dart';
import '../transactions/transactions_provider.dart';
import 'sender_repository_provider.dart';
import 'sms_capture_available_provider.dart';
import 'sms_sender_mirror_provider.dart';

export '../../domain/parsing/model/drain_result.dart';

/// A finished drain that called the channel, for the UI's result snackbars.
final class DrainReport {
  const DrainReport(
    this.result,
    this.userInitiated,
    this.seq, {
    this.afterOnboarding = false,
  });

  final DrainResult result;

  /// Whether any call merged into this drain was a pull-to-refresh.
  final bool userInitiated;

  /// Increases with every report, so the UI shows each one once.
  final int seq;

  /// Whether this is the drain that onboarding's commit triggered (and it
  /// did not stop on a channel error with nothing imported).
  final bool afterOnboarding;

  @override
  bool operator ==(Object other) =>
      other is DrainReport &&
      other.result == result &&
      other.userInitiated == userInitiated &&
      other.seq == seq &&
      other.afterOnboarding == afterOnboarding;

  @override
  int get hashCode => Object.hash(result, userInitiated, seq, afterOnboarding);
}

/// The importer's state: whether a drain runs, and the last [DrainReport].
final class SmsImportState {
  const SmsImportState({this.draining = false, this.report});

  final bool draining;
  final DrainReport? report;

  @override
  bool operator ==(Object other) =>
      other is SmsImportState &&
      other.draining == draining &&
      other.report == report;

  @override
  int get hashCode => Object.hash(draining, report);
}

/// The SMS importer (AD-9). Story 3.8 created it with listener recovery and
/// the only routes to Settings; Story 3.9 adds [drain], the only importer of
/// captured messages.
///
/// `bootstrap` creates it once (after the sender mirror). It then runs
/// [recoverListener] at start and on every resume, and drains after the
/// first mirror push, on every resume, on every `sms_events` tick and on
/// pull-to-refresh.
final smsImportNotifierProvider =
    NotifierProvider<SmsImportNotifier, SmsImportState>(SmsImportNotifier.new);

class SmsImportNotifier extends Notifier<SmsImportState> {
  /// The running drain's result, while one runs.
  Future<DrainResult?>? _running;

  /// The single-flight lock: held by a running drain or by [runExclusive].
  Completer<void>? _lock;

  /// One more drain is owed once the current drain or the restore ends.
  bool _rerun = false;

  /// Whether any call merged into the running drain was user-initiated.
  bool _userInitiated = false;

  /// Whether the running drain is the post-onboarding one.
  bool _afterOnboarding = false;

  /// A post-onboarding call merged into a held lock: the next drain carries
  /// it.
  bool _afterOnboardingOwed = false;

  int _seq = 0;

  StreamSubscription<void>? _ticks;

  @override
  SmsImportState build() {
    final lifecycle = AppLifecycleListener(onResume: _onResume);
    ref.onDispose(lifecycle.dispose);
    // Keeps the mirror listened, so it pushes as soon as its sources change.
    ref.listen(smsSenderMirrorProvider, (_, _) {});
    ref.listen(restoringProvider, (previous, restoring) {
      if (previous == true && !restoring && _rerun) unawaited(drain());
    });
    // The onboarding command's commit trigger (AD-9 Draining): the command
    // stays channel-free, and the importer drains once onboarding is done.
    ref.listen(settingsProvider.select((s) => s.onboardingDone), (
      previous,
      done,
    ) {
      if (previous == false && done) unawaited(drain(afterOnboarding: true));
    });
    ref.onDispose(() => unawaited(_ticks?.cancel()));
    unawaited(Future.microtask(recoverListener));
    unawaited(_start());
    return const SmsImportState();
  }

  Future<void> _start() async {
    await ref.read(smsSenderMirrorProvider.notifier).firstPush;
    if (!ref.mounted) return;
    unawaited(drain());
    await _listenToTicks();
  }

  Future<void> _listenToTicks() async {
    final bool hasNotify;
    try {
      hasNotify = await ref.read(flavorHasNotifyProvider.future);
    } on SmsChannelError {
      return;
    }
    if (!ref.mounted || !hasNotify || _ticks != null) return;
    _ticks = ref
        .read(smsChannelClientProvider)
        .ticks()
        .listen(
          (_) => unawaited(drain()),
          onError: (Object error) {
            if (kDebugMode) debugPrint('sms_events failed: $error');
          },
        );
  }

  Future<void> _onResume() async {
    await recoverListener();
    if (ref.mounted) await drain();
  }

  /// Imports the captured messages (AD-9 Draining) and returns what it did,
  /// or null when it was guarded out or merged into a held lock.
  ///
  /// It returns null without calling the channel when `readSms` is off,
  /// capture is not available, onboarding isn't done or a restore is in
  /// progress (that last one records a rerun). A call while a drain runs
  /// records a rerun and returns the running drain's result; a call while
  /// [runExclusive] holds the lock records a rerun and returns null. When a
  /// drain or a restore ends with a rerun recorded, exactly one more drain
  /// runs.
  ///
  /// Messages are read in pages from `afterId = 0`. Each is dropped (a `-P`
  /// header, an invalid or inactive sender key), unparsed, or imported with
  /// `importSms`; all of those are acked per page. A message whose write
  /// throws a `DataError` stays pending for the next drain. A channel error
  /// stops the drain, keeps what it imported and re-derives the capture
  /// state.
  Future<DrainResult?> drain({
    bool userInitiated = false,
    bool afterOnboarding = false,
  }) {
    if (!ref.mounted) return Future.value();
    if (_running case final running?) {
      _rerun = true;
      if (userInitiated) _userInitiated = true;
      if (afterOnboarding) _afterOnboardingOwed = true;
      return running;
    }
    if (_lock != null) {
      _rerun = true;
      if (afterOnboarding) _afterOnboardingOwed = true;
      return Future.value();
    }
    final lock = _lock = Completer<void>();
    final done = Completer<DrainResult?>();
    _running = done.future;
    _rerun = false;
    _userInitiated = userInitiated;
    _afterOnboarding = afterOnboarding || _afterOnboardingOwed;
    _afterOnboardingOwed = false;
    unawaited(_drainLocked(lock, done));
    return done.future;
  }

  Future<void> _drainLocked(
    Completer<void> lock,
    Completer<DrainResult?> done,
  ) async {
    _Drain? run;
    try {
      run = await _pages();
    } catch (error, stackTrace) {
      // A broken invariant (for example no `transfers` category).
      _release(lock);
      if (ref.mounted) state = SmsImportState(report: state.report);
      done.completeError(error, stackTrace);
      return;
    }
    _release(lock);
    final result = run?.result;
    if (ref.mounted) {
      // A drain stopped by a channel error with nothing imported is neither
      // "nothing new" nor "ready".
      final failedEmpty =
          run != null &&
          run.channelFailed &&
          result!.added + result.toReview == 0;
      state = SmsImportState(
        report: run != null && run.calledChannel
            ? DrainReport(
                result!,
                _userInitiated && !failedEmpty,
                ++_seq,
                afterOnboarding: _afterOnboarding && !failedEmpty,
              )
            : state.report,
      );
    }
    _afterOnboarding = false;
    done.complete(result);
    if (_rerun && ref.mounted && !ref.read(restoringProvider)) {
      unawaited(drain());
    }
  }

  void _release(Completer<void> lock) {
    _running = null;
    if (identical(_lock, lock)) _lock = null;
    lock.complete();
  }

  Future<_Drain?> _pages() async {
    final run = _Drain();
    var afterId = 0;
    while (true) {
      if (!ref.mounted || !await _guardPasses()) {
        return run.calledChannel ? run : null;
      }
      if (!run.calledChannel && ref.mounted) {
        state = SmsImportState(draining: true, report: state.report);
      }
      final channel = ref.read(smsChannelClientProvider);
      final PendingSmsPage page;
      try {
        run.calledChannel = true;
        page = await channel.fetchPending(afterId: afterId);
      } on SmsChannelError catch (error) {
        run.channelFailed = true;
        await _onChannelError(error);
        return run;
      }
      run
        ..dropped = page.dropped
        ..epoch = page.epoch;
      if (!ref.mounted) return run;

      final List<int> processed;
      try {
        processed = await _importPage(page, run);
      } on DataError catch (error) {
        if (kDebugMode) debugPrint('SMS drain could not read rules: $error');
        return run;
      }
      if (processed.isNotEmpty) {
        try {
          await channel.ack(page.epoch, processed);
        } on SmsChannelError catch (error) {
          run.channelFailed = true;
          await _onChannelError(error);
          return run;
        }
      } else if (page.messages.isNotEmpty) {
        // Every write failed: stop, without a rerun, so a failing write
        // can't spin while holding the lock.
        _rerun = false;
        return run;
      }
      if (!page.more || page.messages.isEmpty) return run;
      afterId = page.messages.last.id;
    }
  }

  /// Imports [page]'s messages in id order and returns the processed ids.
  /// Throws a `DataError` when the sender rules, categories, merchant rules
  /// or settings can't be read.
  Future<List<int>> _importPage(PendingSmsPage page, _Drain run) async {
    final processed = <int>[];
    if (page.messages.isEmpty) return processed;
    final rules = await ref.read(senderRepositoryProvider).all();
    final active = {
      for (final rule in rules)
        if (rule.isActive) rule.senderKey,
    };
    final categories = await ref.read(categoryRepositoryProvider).getAll();
    final merchantRules = await ref
        .read(merchantRuleRepositoryProvider)
        .getAll();
    if (!ref.mounted) return processed;
    final autoAdd = ref.read(settingsProvider).autoAdd;
    final transactions = ref.read(transactionRepositoryProvider);
    final clock = ref.read(clockProvider);

    for (final message in page.messages) {
      final key = isPromotional(message.address)
          ? null
          : normalizeSender(message.address);
      if (key == null || !active.contains(key)) {
        processed.add(message.id);
        continue;
      }
      final parsed = parseSms(key, message.body, banks);
      if (parsed == null) {
        processed.add(message.id);
        continue;
      }
      final status = autoAdd && parsed.confidence >= autoAddThreshold
          ? TransactionStatus.auto
          : TransactionStatus.review;
      try {
        final result = await transactions.importSms(
          CapturedImport(
            senderKey: key,
            rawSender: message.address,
            body: message.body,
            receivedAtMs: message.receivedAtMs,
            parsed: parsed,
            categoryId: resolveImportCategoryId(
              parsed.categorySlug,
              categories,
              merchant: parsed.merchant,
              rules: merchantRules,
            ),
            status: status,
            nowMs: clock.nowUtcMs(),
          ),
        );
        processed.add(message.id);
        if (result case Inserted(:final transaction)) {
          if (transaction.status == TransactionStatus.auto) {
            run.added++;
          } else {
            run.toReview++;
          }
        }
      } on DomainError {
        processed.add(message.id);
      } on DataError catch (error) {
        if (kDebugMode) debugPrint('SMS ${message.id} failed: $error');
      }
    }
    return processed;
  }

  /// Whether a drain may call the channel now. A trip caused only by a
  /// restore in progress records a rerun.
  Future<bool> _guardPasses() async {
    final settings = ref.read(settingsProvider);
    if (!settings.readSms || !settings.onboardingDone) return false;
    var capture = ref.read(smsCaptureAvailableProvider);
    if (capture.isLoading && !capture.hasValue) {
      try {
        await ref.read(smsCaptureAvailableProvider.future);
      } on Object {
        // The error shows in the state read below.
      }
      if (!ref.mounted) return false;
      capture = ref.read(smsCaptureAvailableProvider);
    }
    if (capture is! AsyncData<SmsCaptureState> ||
        capture.value is! SmsCaptureAvailable) {
      return false;
    }
    if (ref.read(restoringProvider)) {
      _rerun = true;
      return false;
    }
    return true;
  }

  Future<void> _onChannelError(SmsChannelError error) async {
    if (kDebugMode) debugPrint('SMS drain stopped: $error');
    await _rederive();
  }

  /// Runs [body] while holding the drain's single-flight lock: it waits for
  /// a running drain to finish, then holds the lock until [body] ends.
  /// A drain called meanwhile returns null and records a rerun, which runs
  /// when `restoringProvider` turns false (AD-11, Story 6.4).
  Future<T> runExclusive<T>(Future<T> Function() body) async {
    for (var held = _lock; held != null; held = _lock) {
      await held.future;
    }
    final lock = _lock = Completer<void>();
    try {
      return await body();
    } finally {
      if (identical(_lock, lock)) _lock = null;
      lock.complete();
      // A rerun recorded while the lock was held, whose restore already ended.
      if (_rerun && ref.mounted && !ref.read(restoringProvider)) {
        unawaited(drain());
      }
    }
  }

  /// Acknowledges that the UI showed [n] dropped messages of [epoch]. A
  /// channel error is swallowed.
  Future<void> ackDropped(int epoch, int n) async {
    if (!ref.mounted) return;
    try {
      await ref.read(smsChannelClientProvider).ackDropped(epoch, n);
    } on SmsChannelError catch (error) {
      if (kDebugMode) debugPrint('ackDropped failed: $error');
    }
  }

  /// Asks Kotlin to rebind a listener the system has dropped (it acts only
  /// when access is enabled, the listener has been disconnected for 10 s and
  /// no toggle ran in the last minute), then re-derives the capture state.
  /// A flavor without capture makes no call. Never throws.
  Future<void> recoverListener() async {
    if (!ref.mounted) return;
    final bool hasNotify;
    try {
      hasNotify = await ref.read(flavorHasNotifyProvider.future);
    } on SmsChannelError catch (error) {
      if (kDebugMode) debugPrint('SMS capture flavor flag failed: $error');
      return;
    }
    if (!ref.mounted || !hasNotify) return;
    try {
      await ref.read(smsChannelClientProvider).recoverListener();
    } on SmsChannelError catch (error) {
      if (kDebugMode) debugPrint('recoverListener failed: $error');
    }
    await _rederive();
  }

  /// Records that notification access was asked for
  /// (`AppSettings.notificationAccessAsked`) and opens the notification-access
  /// settings. Returns whether a Settings page opened. The capture state
  /// re-derives when the app resumes.
  ///
  /// Throws `DataError` when the setting can't be saved; Settings then stays
  /// closed.
  Future<bool> openSmsCaptureSettings() async {
    await ref.read(settingsProvider.notifier).markNotificationAccessAsked();
    if (!ref.mounted) return false;
    try {
      return await ref.read(smsChannelClientProvider).openAccessSettings();
    } on SmsChannelError catch (error) {
      if (kDebugMode) debugPrint('openAccessSettings failed: $error');
      await _rederive();
      return false;
    }
  }

  /// Opens the app's info page (the restricted-settings path). Returns
  /// whether it opened.
  Future<bool> openAppDetails() async {
    if (!ref.mounted) return false;
    try {
      return await ref.read(smsChannelClientProvider).openAppDetails();
    } on SmsChannelError catch (error) {
      if (kDebugMode) debugPrint('openAppDetails failed: $error');
      await _rederive();
      return false;
    }
  }

  Future<void> _rederive() async {
    if (!ref.mounted) return;
    await ref.read(smsCaptureAvailableProvider.notifier).refresh();
  }
}

/// The running counts of one drain.
class _Drain {
  int added = 0;
  int toReview = 0;
  int dropped = 0;
  int epoch = 0;
  bool calledChannel = false;
  bool channelFailed = false;

  DrainResult get result => DrainResult(
    added: added,
    toReview: toReview,
    dropped: dropped,
    epoch: epoch,
  );
}
