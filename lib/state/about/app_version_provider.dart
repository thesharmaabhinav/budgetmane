import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/settings/model/app_version.dart';
import '../sms/sms_capture_available_provider.dart';

/// The running app's version and build number, from `BuildConfig` over
/// `budgetmane/platform`. It errors with a `SmsChannelError` when the
/// channel fails, and is not retried; About then shows the version as
/// unknown.
final appVersionProvider = FutureProvider<AppVersion>(
  (ref) => ref.watch(platformChannelClientProvider).appVersion(),
  retry: (_, _) => null,
);
