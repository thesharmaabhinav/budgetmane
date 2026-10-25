import '../../time/model/clock.dart';
import '../../time/rules/local_time.dart';

/// The backup zip's name for an export at [utcMs]:
/// `budgetmane-backup-<yyyyMMdd-HHmmss>.zip`, in [clock]'s local time.
String backupFileName(int utcMs, Clock clock) {
  final t = localWallClock(utcMs, clock);
  String two(int n) => n.toString().padLeft(2, '0');
  final date =
      '${t.year.toString().padLeft(4, '0')}${two(t.month)}${two(t.day)}';
  final time = '${two(t.hour)}${two(t.minute)}${two(t.second)}';
  return 'budgetmane-backup-$date-$time.zip';
}
