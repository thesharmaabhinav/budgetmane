import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../state/sms/sms_import_notifier.dart';
import '../theme/app_colors.dart';

/// How long a drain runs before the progress bar shows.
const Duration kSmsImportProgressDelay = Duration(milliseconds: 300);

/// An indeterminate linear bar (ember on `surface-raised-2`) shown while an
/// SMS drain has run for [kSmsImportProgressDelay]; it hides as soon as the
/// drain ends, so a shorter drain shows nothing (UX-DR25).
///
/// It is excluded from semantics: the result snackbar is the announcement.
class SmsImportProgress extends ConsumerStatefulWidget {
  const SmsImportProgress({super.key});

  /// The bar's thickness.
  static const double height = 3;

  @override
  ConsumerState<SmsImportProgress> createState() => _SmsImportProgressState();
}

class _SmsImportProgressState extends ConsumerState<SmsImportProgress> {
  Timer? _delay;
  bool _visible = false;

  @override
  void initState() {
    super.initState();
    ref.listenManual(
      smsImportNotifierProvider.select((s) => s.draining),
      (_, draining) => _onDraining(draining),
      fireImmediately: true,
    );
  }

  void _onDraining(bool draining) {
    _delay?.cancel();
    _delay = null;
    if (draining) {
      _delay = Timer(kSmsImportProgressDelay, () {
        if (mounted) setState(() => _visible = true);
      });
    } else if (_visible) {
      setState(() => _visible = false);
    }
  }

  @override
  void dispose() {
    _delay?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_visible) return const SizedBox.shrink();
    final colors = context.colors;
    return ExcludeSemantics(
      child: LinearProgressIndicator(
        minHeight: SmsImportProgress.height,
        color: colors.ember,
        backgroundColor: colors.surfaceRaised2,
      ),
    );
  }
}
