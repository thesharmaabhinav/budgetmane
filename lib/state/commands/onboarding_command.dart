import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/errors/data_error.dart';
import '../database_provider.dart';
import '../onboarding/onboarding_draft_provider.dart';
import '../registries/onboarding_step_registry.dart';
import '../settings/settings_provider.dart';
import '../sms/sender_repository_provider.dart';

/// The [OnboardingCommand].
final onboardingCommandProvider = Provider<OnboardingCommand>(
  OnboardingCommand.new,
);

/// Finishes first-run onboarding in one `db.transaction` (AD-3): every
/// step's write, in order, then `SenderRepository.applyRegistry()`, then the
/// draft settings with `onboardingDone`.
///
/// It knows nothing about specific steps and never calls the SMS channel;
/// `SmsImportNotifier` drains once `onboardingDone` turns true.
class OnboardingCommand {
  OnboardingCommand(this._ref);

  final Ref _ref;

  /// Runs each of [writes] in order, then saves the onboarding draft with
  /// `onboardingDone = true`, all in one transaction. When the stored
  /// settings are already onboarded, it writes nothing and adopts them. Only after the commit
  /// does `settingsProvider` take the saved value.
  ///
  /// Any exception rolls the whole transaction back and is rethrown as a
  /// [DataError]; the settings state stays as it was.
  Future<void> complete(Iterable<OnboardingWrite> writes) async {
    final db = _ref.read(databaseProvider);
    final repository = _ref.read(settingsRepositoryProvider);
    var saved = _ref
        .read(onboardingDraftProvider)
        .copyWith(onboardingDone: true);
    try {
      await db.transaction(() async {
        // Settings that failed to load at startup may already be onboarded;
        // keep them rather than saving the draft's defaults over them.
        final stored = await repository.load();
        if (stored.onboardingDone) {
          saved = stored;
          return;
        }
        for (final write in writes) {
          await write();
        }
        // AD-3: the onboarding command is settings + sender_rules.
        await _ref.read(senderRepositoryProvider).applyRegistry();
        // `openSmsCaptureSettings` stores the flag mid-onboarding; the draft
        // was taken before that, so keep whichever is set.
        saved = saved.copyWith(
          notificationAccessAsked:
              stored.notificationAccessAsked || saved.notificationAccessAsked,
        );
        await repository.save(saved);
      });
    } on DataError {
      rethrow;
    } on Exception catch (error, stackTrace) {
      throw DataError(error, stackTrace);
    }
    if (_ref.mounted) _ref.read(settingsProvider.notifier).adopt(saved);
  }
}
