// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appTitle => 'BudgetMane';

  @override
  String get appTabHome => 'Home';

  @override
  String get appTabYou => 'You';

  @override
  String get appNavBadgeOverflow => '99+';

  @override
  String appNavBadgeSemantics(String tab, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count messages need review',
      one: '1 message needs review',
    );
    return '$tab, $_temp0';
  }
}
