import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../l10n/app_localizations.dart';
import '../../../state/sms/sms_import_notifier.dart';
import '../../shell/registrations.dart';
import '../../shell/shell_entries.dart';
import '../../widgets/rows/pref_row.dart';

/// The You section id of the debug SMS capture trigger.
const String kSmsDebugSectionId = 'smsDebug';

/// Story 3.8's temporary debug trigger: in debug builds only, a You row that
/// calls `openSmsCaptureSettings()` so the listener can be granted access
/// before Story 3.10 adds the real UI (Story 3.10 removes this file). Release
/// builds register nothing, and the `kDebugMode` constant strips it.
void registerSmsDebug(AppRegistrations r) {
  if (!kDebugMode) return;
  r.addYouSection(
    YouOrder.smsDebug,
    YouSection(
      id: kSmsDebugSectionId,
      builder: (context) => const _SmsDebugSection(),
    ),
  );
}

class _SmsDebugSection extends ConsumerWidget {
  const _SmsDebugSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) => PrefGroup(
    children: [
      PrefRow(
        icon: PhosphorIconsRegular.bug,
        label: AppLocalizations.of(context).smsDebugOpenCaptureSettings,
        onTap: () => unawaited(
          ref
              .read(smsImportNotifierProvider.notifier)
              .openSmsCaptureSettings()
              .catchError((Object _) => false),
        ),
      ),
    ],
  );
}
