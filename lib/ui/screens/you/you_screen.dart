import 'package:flutter/widgets.dart';

import '../../../state/registries/ordered_registry.dart';
import '../../shell/shell_insets.dart';
import '../../shell/shell_entries.dart';

/// The You tab: every registered [YouSection], lowest order first.
class YouScreen extends StatelessWidget {
  const YouScreen({super.key, required this.sections});

  final OrderedRegistry<YouSection> sections;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: ShellInsets.scroll(context),
      children: [
        for (final section in sections.entries) section.builder(context),
      ],
    );
  }
}
