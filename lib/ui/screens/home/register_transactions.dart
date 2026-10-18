import '../../shell/shell_entries.dart';
import 'recent_slot.dart';

/// Fills Home's `recent` slot with [RecentSlot].
void registerTransactions(AppRegistrations r) =>
    r.homeSlots.register(HomeSlot.recent, (_) => const RecentSlot());
