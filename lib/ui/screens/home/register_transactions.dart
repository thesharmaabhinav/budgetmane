import '../../shell/shell_entries.dart';
import 'recent_slot.dart';
import 'totals_slot.dart';

/// Fills Home's `totals` slot with [TotalsSlot] and its `recent` slot with
/// [RecentSlot].
void registerTransactions(AppRegistrations r) {
  r.homeSlots.register(HomeSlot.totals, (_) => const TotalsSlot());
  r.homeSlots.register(HomeSlot.recent, (_) => const RecentSlot());
}
