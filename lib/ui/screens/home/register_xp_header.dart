import '../../shell/shell_entries.dart';
import 'xp_header.dart';

/// Fills Home's `xpHeader` slot with [XpHeader].
void registerXpHeader(AppRegistrations r) =>
    r.homeSlots.register(HomeSlot.xpHeader, (_) => const XpHeader());
