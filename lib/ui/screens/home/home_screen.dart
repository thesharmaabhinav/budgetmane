import 'package:flutter/widgets.dart';

import '../../../state/registries/ordered_registry.dart';
import '../../shell/shell_insets.dart';
import '../../shell/shell_entries.dart';

/// The Home tab: each filled [HomeSlot] in enum order; empty slots add
/// nothing.
class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key, required this.slots});

  final SlotRegistry<HomeSlot, WidgetBuilder> slots;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: ShellInsets.scroll(context),
      children: [
        for (final slot in HomeSlot.values)
          if (slots[slot] case final builder?) builder(context),
      ],
    );
  }
}
