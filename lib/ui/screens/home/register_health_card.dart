import '../../shell/shell_entries.dart';
import 'health_card.dart';

/// Fills Home's `healthCard` slot with [HealthCard].
void registerHealthCard(AppRegistrations r) =>
    r.homeSlots.register(HomeSlot.healthCard, (_) => const HealthCard());
