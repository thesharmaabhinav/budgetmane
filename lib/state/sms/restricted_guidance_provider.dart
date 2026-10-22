import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/parsing/model/sms_capture_state.dart';
import '../../domain/parsing/rules/restricted_guidance.dart';
import '../settings/settings_provider.dart';
import 'sms_capture_available_provider.dart';

/// Whether the UI shows the "Allow restricted settings" steps
/// ([needsRestrictedGuidance] over the loaded capture state and the stored
/// `notificationAccessAsked`). False while the state is loading or failed.
final smsRestrictedGuidanceProvider = Provider<bool>((ref) {
  final state = switch (ref.watch(smsCaptureAvailableProvider)) {
    AsyncData<SmsCaptureState>(:final value) => value,
    _ => null,
  };
  if (state == null) return false;
  return needsRestrictedGuidance(
    state,
    notificationAccessAsked: ref.watch(
      settingsProvider.select((s) => s.notificationAccessAsked),
    ),
  );
});
