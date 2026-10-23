import '../../shell/registrations.dart';
import '../../shell/shell_entries.dart';
import '../you/progress_section.dart';
import 'awards_preview_section.dart';

/// The You section id of the Progress section.
const String kProgressSectionId = 'progress';

/// The You section id of the awards preview.
const String kAwardsSectionId = 'awards';

/// Adds the Progress section and the awards preview to the top of the You
/// tab.
void registerAwards(AppRegistrations r) {
  r.addYouSection(
    YouOrder.progress,
    YouSection(id: kProgressSectionId, builder: (_) => const ProgressSection()),
  );
  r.addYouSection(
    YouOrder.awards,
    YouSection(
      id: kAwardsSectionId,
      builder: (_) => const AwardsPreviewSection(),
    ),
  );
}
