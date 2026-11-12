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

  @override
  String get appYouSettings => 'Settings';

  @override
  String get appYouCategories => 'Categories';

  @override
  String get settingsTitle => 'Settings';

  @override
  String get settingsGroupGeneral => 'General';

  @override
  String get settingsPeriodStartDay => 'Period start day';

  @override
  String get settingsPeriodStartDayHint => 'Short months use their last day.';

  @override
  String get settingsDefaultCurrency => 'Default currency';

  @override
  String get settingsCurrencySearch => 'Search code or name';

  @override
  String get settingsCurrencyKeepNotice =>
      'Existing budgets and transactions keep their currency.';

  @override
  String get settingsTheme => 'Theme';

  @override
  String get settingsThemeSystem => 'System';

  @override
  String get settingsThemeLight => 'Light';

  @override
  String get settingsThemeDark => 'Dark';

  @override
  String get settingsThemeAmoled => 'AMOLED';

  @override
  String get settingsSaveFailed => 'Couldn’t save that setting. Try again.';

  @override
  String settingsCurrencyName(String code) {
    String _temp0 = intl.Intl.selectLogic(code, {
      'AED': 'UAE Dirham',
      'AFN': 'Afghani',
      'ALL': 'Lek',
      'AMD': 'Armenian Dram',
      'AOA': 'Kwanza',
      'ARS': 'Argentine Peso',
      'AUD': 'Australian Dollar',
      'AWG': 'Aruban Florin',
      'AZN': 'Azerbaijan Manat',
      'BAM': 'Convertible Mark',
      'BBD': 'Barbados Dollar',
      'BDT': 'Taka',
      'BHD': 'Bahraini Dinar',
      'BIF': 'Burundi Franc',
      'BMD': 'Bermudian Dollar',
      'BND': 'Brunei Dollar',
      'BOB': 'Boliviano',
      'BOV': 'Mvdol',
      'BRL': 'Brazilian Real',
      'BSD': 'Bahamian Dollar',
      'BTN': 'Ngultrum',
      'BWP': 'Pula',
      'BYN': 'Belarusian Ruble',
      'BZD': 'Belize Dollar',
      'CAD': 'Canadian Dollar',
      'CDF': 'Congolese Franc',
      'CHE': 'WIR Euro',
      'CHF': 'Swiss Franc',
      'CHW': 'WIR Franc',
      'CLF': 'Unidad de Fomento',
      'CLP': 'Chilean Peso',
      'CNY': 'Yuan Renminbi',
      'COP': 'Colombian Peso',
      'COU': 'Unidad de Valor Real',
      'CRC': 'Costa Rican Colon',
      'CUP': 'Cuban Peso',
      'CVE': 'Cabo Verde Escudo',
      'CZK': 'Czech Koruna',
      'DJF': 'Djibouti Franc',
      'DKK': 'Danish Krone',
      'DOP': 'Dominican Peso',
      'DZD': 'Algerian Dinar',
      'EGP': 'Egyptian Pound',
      'ERN': 'Nakfa',
      'ETB': 'Ethiopian Birr',
      'EUR': 'Euro',
      'FJD': 'Fiji Dollar',
      'FKP': 'Falkland Islands Pound',
      'GBP': 'Pound Sterling',
      'GEL': 'Lari',
      'GHS': 'Ghana Cedi',
      'GIP': 'Gibraltar Pound',
      'GMD': 'Dalasi',
      'GNF': 'Guinean Franc',
      'GTQ': 'Quetzal',
      'GYD': 'Guyana Dollar',
      'HKD': 'Hong Kong Dollar',
      'HNL': 'Lempira',
      'HTG': 'Gourde',
      'HUF': 'Forint',
      'IDR': 'Rupiah',
      'ILS': 'New Israeli Sheqel',
      'INR': 'Indian Rupee',
      'IQD': 'Iraqi Dinar',
      'IRR': 'Iranian Rial',
      'ISK': 'Iceland Krona',
      'JMD': 'Jamaican Dollar',
      'JOD': 'Jordanian Dinar',
      'JPY': 'Yen',
      'KES': 'Kenyan Shilling',
      'KGS': 'Som',
      'KHR': 'Riel',
      'KMF': 'Comorian Franc',
      'KPW': 'North Korean Won',
      'KRW': 'Won',
      'KWD': 'Kuwaiti Dinar',
      'KYD': 'Cayman Islands Dollar',
      'KZT': 'Tenge',
      'LAK': 'Lao Kip',
      'LBP': 'Lebanese Pound',
      'LKR': 'Sri Lanka Rupee',
      'LRD': 'Liberian Dollar',
      'LSL': 'Loti',
      'LYD': 'Libyan Dinar',
      'MAD': 'Moroccan Dirham',
      'MDL': 'Moldovan Leu',
      'MGA': 'Malagasy Ariary',
      'MKD': 'Denar',
      'MMK': 'Kyat',
      'MNT': 'Tugrik',
      'MOP': 'Pataca',
      'MRU': 'Ouguiya',
      'MUR': 'Mauritius Rupee',
      'MVR': 'Rufiyaa',
      'MWK': 'Malawi Kwacha',
      'MXN': 'Mexican Peso',
      'MXV': 'Mexican Unidad de Inversion (UDI)',
      'MYR': 'Malaysian Ringgit',
      'MZN': 'Mozambique Metical',
      'NAD': 'Namibia Dollar',
      'NGN': 'Naira',
      'NIO': 'Cordoba Oro',
      'NOK': 'Norwegian Krone',
      'NPR': 'Nepalese Rupee',
      'NZD': 'New Zealand Dollar',
      'OMR': 'Rial Omani',
      'PAB': 'Balboa',
      'PEN': 'Sol',
      'PGK': 'Kina',
      'PHP': 'Philippine Peso',
      'PKR': 'Pakistan Rupee',
      'PLN': 'Zloty',
      'PYG': 'Guarani',
      'QAR': 'Qatari Rial',
      'RON': 'Romanian Leu',
      'RSD': 'Serbian Dinar',
      'RUB': 'Russian Ruble',
      'RWF': 'Rwanda Franc',
      'SAR': 'Saudi Riyal',
      'SBD': 'Solomon Islands Dollar',
      'SCR': 'Seychelles Rupee',
      'SDG': 'Sudanese Pound',
      'SEK': 'Swedish Krona',
      'SGD': 'Singapore Dollar',
      'SHP': 'Saint Helena Pound',
      'SLE': 'Leone',
      'SOS': 'Somali Shilling',
      'SRD': 'Surinam Dollar',
      'SSP': 'South Sudanese Pound',
      'STN': 'Dobra',
      'SVC': 'El Salvador Colon',
      'SYP': 'Syrian Pound',
      'SZL': 'Lilangeni',
      'THB': 'Baht',
      'TJS': 'Somoni',
      'TMT': 'Turkmenistan New Manat',
      'TND': 'Tunisian Dinar',
      'TOP': 'Pa’anga',
      'TRY': 'Turkish Lira',
      'TTD': 'Trinidad and Tobago Dollar',
      'TWD': 'New Taiwan Dollar',
      'TZS': 'Tanzanian Shilling',
      'UAH': 'Hryvnia',
      'UGX': 'Uganda Shilling',
      'USD': 'US Dollar',
      'USN': 'US Dollar (Next day)',
      'UYI': 'Uruguay Peso en Unidades Indexadas (UI)',
      'UYU': 'Peso Uruguayo',
      'UYW': 'Unidad Previsional',
      'UZS': 'Uzbekistan Sum',
      'VED': 'Bolívar Soberano (VED)',
      'VES': 'Bolívar Soberano',
      'VND': 'Dong',
      'VUV': 'Vatu',
      'WST': 'Tala',
      'XAF': 'CFA Franc BEAC',
      'XCD': 'East Caribbean Dollar',
      'XCG': 'Caribbean Guilder',
      'XOF': 'CFA Franc BCEAO',
      'XPF': 'CFP Franc',
      'YER': 'Yemeni Rial',
      'ZAR': 'Rand',
      'ZMW': 'Zambian Kwacha',
      'ZWG': 'Zimbabwe Gold',
      'other': '$code',
    });
    return '$_temp0';
  }

  @override
  String get categoriesTitle => 'Categories';

  @override
  String get categoriesAdd => 'Add category';

  @override
  String get categoriesArchivedGroup => 'Archived';

  @override
  String get categoriesName => 'Name';

  @override
  String get categoriesIcon => 'Icon';

  @override
  String get categoriesColor => 'Color';

  @override
  String get categoriesSave => 'Save';

  @override
  String get categoriesArchive => 'Archive';

  @override
  String get categoriesRestore => 'Restore';

  @override
  String get categoriesDelete => 'Delete';

  @override
  String categoriesDeleteConfirm(String name) {
    return 'Delete $name? This can’t be undone.';
  }

  @override
  String get categoriesNameEmpty => 'Give it a name.';

  @override
  String get categoriesNameDuplicate =>
      'You already have a category with that name.';

  @override
  String get categoriesRefusedTransfers =>
      'Transfers stays. Imports fall back to it.';

  @override
  String get categoriesRefusedLast => 'Keep at least one category active.';

  @override
  String get categoriesRefusedBudget => 'End its budget first.';

  @override
  String get categoriesSaveFailed => 'Couldn’t save that change. Try again.';

  @override
  String categoriesIconName(String key) {
    String _temp0 = intl.Intl.selectLogic(key, {
      'forkKnife': 'Fork and knife',
      'shoppingCart': 'Shopping cart',
      'airplaneTilt': 'Airplane',
      'receipt': 'Receipt',
      'shoppingBag': 'Shopping bag',
      'heartbeat': 'Heartbeat',
      'filmSlate': 'Film slate',
      'arrowsLeftRight': 'Arrows',
      'house': 'House',
      'car': 'Car',
      'gasPump': 'Fuel pump',
      'coffee': 'Coffee cup',
      'gift': 'Gift',
      'graduationCap': 'Graduation cap',
      'pawPrint': 'Paw print',
      'barbell': 'Barbell',
      'wrench': 'Wrench',
      'lightning': 'Lightning',
      'phone': 'Phone',
      'tShirt': 'T-shirt',
      'bus': 'Bus',
      'book': 'Book',
      'gameController': 'Game controller',
      'piggyBank': 'Piggy bank',
      'other': 'Icon',
    });
    return '$_temp0';
  }

  @override
  String categoriesColorName(String name) {
    String _temp0 = intl.Intl.selectLogic(name, {
      'food': 'Orange',
      'groceries': 'Green',
      'travel': 'Blue',
      'bills': 'Purple',
      'shopping': 'Pink',
      'health': 'Teal',
      'entertainment': 'Gold',
      'transfers': 'Taupe',
      'rose': 'Rose',
      'amber': 'Amber',
      'olive': 'Olive',
      'emerald': 'Emerald',
      'cyan': 'Cyan',
      'indigo': 'Indigo',
      'plum': 'Plum',
      'slate': 'Slate',
      'other': 'Color',
    });
    return '$_temp0';
  }

  @override
  String get ledgerAdd => 'Add transaction';

  @override
  String get ledgerSheetTitle => 'Add transaction';

  @override
  String get ledgerDebit => 'Debit';

  @override
  String get ledgerCredit => 'Credit';

  @override
  String get ledgerAmount => 'Amount';

  @override
  String get ledgerCurrency => 'Currency';

  @override
  String ledgerCurrencySemantics(String code, String name) {
    return 'Currency, $code, $name';
  }

  @override
  String get ledgerMerchant => 'Merchant';

  @override
  String get ledgerCategory => 'Category';

  @override
  String get ledgerDate => 'Date';

  @override
  String ledgerDateSemantics(String date) {
    return 'Date, $date';
  }

  @override
  String get ledgerConverted => 'Converted amount';

  @override
  String get ledgerEnterRate => 'Enter rate';

  @override
  String get ledgerEnterCharged => 'Enter charged amount';

  @override
  String ledgerRateHint(String from, String to) {
    return '1 $from = ? $to';
  }

  @override
  String ledgerChargedHint(String currency) {
    return 'Charged in $currency';
  }

  @override
  String get ledgerSave => 'Save';

  @override
  String get ledgerAmountInvalid => 'Enter an amount above 0.';

  @override
  String ledgerAmountTooManyDecimals(String currency, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$currency has $count decimal places.',
      one: '$currency has 1 decimal place.',
      zero: '$currency has no decimal places.',
    );
    return '$_temp0';
  }

  @override
  String get ledgerMerchantEmpty => 'Add who you paid or who paid you.';

  @override
  String get ledgerCategoryEmpty => 'Pick a category.';

  @override
  String get ledgerConvertedInvalid =>
      'Enter a rate or charged amount above 0.';

  @override
  String get ledgerSaveFailed => 'Couldn’t save that. Try again.';

  @override
  String get ledgerRecent => 'Recent';

  @override
  String get ledgerRecentEmpty => 'Nothing logged yet. Add one.';

  @override
  String ledgerAmountDebit(String amount) {
    return '−$amount';
  }

  @override
  String ledgerAmountCredit(String amount) {
    return '+$amount';
  }

  @override
  String ledgerRowSemantics(String direction, String amount, String merchant) {
    String _temp0 = intl.Intl.selectLogic(direction, {
      'debit': 'spent $amount at $merchant',
      'credit': 'received $amount from $merchant',
      'other': '$amount, $merchant',
    });
    return '$_temp0';
  }

  @override
  String ledgerRowMeta(String date, String category) {
    return '$date · $category';
  }

  @override
  String get ledgerEditTitle => 'Edit transaction';

  @override
  String get ledgerDelete => 'Delete';

  @override
  String get ledgerDeleted => 'Deleted.';

  @override
  String get ledgerUndo => 'Undo';

  @override
  String get ledgerDeleteFailed => 'Couldn’t delete that. Try again.';

  @override
  String get ledgerUndoFailed => 'Couldn’t bring that back.';

  @override
  String get ledgerSwipeHint => 'Swipe a row left to delete it.';

  @override
  String get ledgerSeeAll => 'See all';

  @override
  String get ledgerAllTitle => 'All transactions';

  @override
  String get ledgerSearchHint => 'Search merchants';

  @override
  String get ledgerFilterAll => 'All';

  @override
  String get ledgerFilterCounted => 'Counted';

  @override
  String get ledgerFilterReview => 'Review';

  @override
  String get ledgerFilterIgnored => 'Ignored';

  @override
  String get ledgerAllEmpty => 'Nothing matches.';

  @override
  String get ledgerAllLoadFailed => 'Couldn’t load your transactions.';

  @override
  String get ledgerThisPeriod => 'This period';

  @override
  String get ledgerSpent => 'Spent';

  @override
  String get ledgerReceived => 'Received';

  @override
  String get ledgerTotalsEmpty => 'Nothing counted this period.';

  @override
  String get ledgerTotalsLoadFailed =>
      'Couldn’t work out this period’s totals.';

  @override
  String ledgerTotalsSemantics(String label, String amounts) {
    return '$label this period: $amounts';
  }

  @override
  String get budgetTab => 'Budgets';

  @override
  String get budgetTitle => 'Budgets';

  @override
  String get budgetEmpty => 'Give a category a health bar.';

  @override
  String get budgetNew => 'New budget';

  @override
  String get budgetAllBudgeted => 'Every category already has a budget.';

  @override
  String get budgetLoadFailed => 'Couldn’t load your budgets.';

  @override
  String get budgetCategory => 'Category';

  @override
  String get budgetCategoryEmpty => 'Pick a category.';

  @override
  String get budgetCurrency => 'Currency';

  @override
  String budgetCurrencySemantics(String code, String name) {
    return 'Currency, $code, $name';
  }

  @override
  String get budgetLimit => 'Limit';

  @override
  String get budgetLimitInvalid => 'Enter a limit above 0.';

  @override
  String budgetLimitTooManyDecimals(String currency, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$currency has $count decimal places.',
      one: '$currency has 1 decimal place.',
      zero: '$currency has no decimal places.',
    );
    return '$_temp0';
  }

  @override
  String get budgetCarry => 'Carry overspending';

  @override
  String get budgetCarryHint => 'Overspending shrinks next month’s bar.';

  @override
  String get budgetSave => 'Create budget';

  @override
  String get budgetSaveFailed => 'Couldn’t create that budget. Try again.';

  @override
  String budgetHpLabel(String hp, String maxHp) {
    return '$hp / $maxHp';
  }

  @override
  String budgetDebtLabel(String amount) {
    return '−$amount debt';
  }

  @override
  String get budgetCarryCoversAll => 'Carried debt covers this whole month.';

  @override
  String budgetBand(String band) {
    String _temp0 = intl.Intl.selectLogic(band, {
      'healthy': 'healthy',
      'low': 'low',
      'other': 'in debt',
    });
    return '$_temp0';
  }

  @override
  String budgetBarSemantics(
    String category,
    String hp,
    String maxHp,
    int percent,
    String band,
  ) {
    return '$category budget, $hp of $maxHp left, $percent percent, $band';
  }

  @override
  String budgetDebtSemantics(String category, String amount) {
    return '$category budget, $amount in debt';
  }

  @override
  String budgetDaysLeft(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count days left',
      one: '1 day left',
    );
    return '$_temp0';
  }

  @override
  String get budgetLastDay => 'Last day';

  @override
  String budgetStreakSemantics(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count periods survived in a row',
      one: '1 period survived in a row',
    );
    return '$_temp0';
  }

  @override
  String get budgetCarryOnSemantics => 'Overspending carries into next month';

  @override
  String budgetCarriedSemantics(String amount) {
    return '$amount carried from last period';
  }

  @override
  String budgetSemanticsWithNote(String sentence, String note) {
    return '$sentence. $note';
  }

  @override
  String budgetCurrencyValue(String code, String name) {
    return '$code  $name';
  }

  @override
  String get budgetOverallTitle => 'Overall health';

  @override
  String budgetOverallPercent(int percent) {
    return '$percent%';
  }

  @override
  String budgetBandLabel(String band) {
    String _temp0 = intl.Intl.selectLogic(band, {
      'healthy': 'Healthy',
      'low': 'Low',
      'other': 'Debt',
    });
    return '$_temp0';
  }

  @override
  String budgetOverallSemantics(int percent, String band) {
    return 'Overall health, $percent percent, $band';
  }

  @override
  String budgetDetailPeriod(String start, String end) {
    return 'HP · $start – $end';
  }

  @override
  String budgetDetailDebtHp(String amount) {
    return '−$amount';
  }

  @override
  String budgetDetailSummary(String maxHp, String days) {
    return 'left of $maxHp · $days';
  }

  @override
  String budgetDetailDebtSummary(String maxHp, String days) {
    return 'in debt · max HP $maxHp · $days';
  }

  @override
  String budgetDetailStreak(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count periods survived in a row',
      one: '1 period survived in a row',
      zero: 'No streak yet',
    );
    return '$_temp0';
  }

  @override
  String budgetCarriedFrom(String amount, String start, String end) {
    return '$amount carried from $start – $end.';
  }

  @override
  String get budgetCarrySaveFailed => 'Couldn’t change carry. Try again.';

  @override
  String get budgetPastPeriods => 'Past periods';

  @override
  String budgetPeriodRange(String start, String end) {
    return '$start – $end';
  }

  @override
  String budgetPastPeriodMeta(String limit, String spent) {
    return 'Limit $limit · $spent spent';
  }

  @override
  String get budgetPastPeriodsEmpty => 'No past periods yet.';

  @override
  String get budgetNotCounted => 'Not counted yet';

  @override
  String get budgetDetailUnavailable => 'This budget isn’t available any more.';

  @override
  String get budgetStatusSurvived => 'Survived';

  @override
  String get budgetStatusDebt => 'Debt';

  @override
  String get budgetStatusPartial => 'Partial';

  @override
  String get budgetStatusInGrace => 'In grace';

  @override
  String get budgetNeedsRate => 'Needs rate';

  @override
  String budgetNeedsRateHint(String currency) {
    return 'Needs a rate to count toward your $currency budget.';
  }

  @override
  String get budgetEditLimit => 'Edit limit';

  @override
  String get budgetLimitSave => 'Save limit';

  @override
  String get budgetLimitConfirm =>
      'Applies from now on. Past months keep their old limit.';

  @override
  String get budgetLimitApply => 'Change limit';

  @override
  String get budgetLimitSaveFailed => 'Couldn’t change the limit. Try again.';

  @override
  String get budgetReset => 'Reset';

  @override
  String get budgetResetConfirm =>
      'Starts a fresh bar now. Earns no XP and breaks this budget’s streak.';

  @override
  String get budgetEnd => 'End budget';

  @override
  String get budgetEndConfirm => 'Removes the bar. History and XP stay.';

  @override
  String get budgetActionFailed => 'Couldn’t save that. Try again.';

  @override
  String get budgetEndedTitle => 'Ended budgets';

  @override
  String budgetEndedOn(String date) {
    return 'Ended $date';
  }

  @override
  String budgetDamage(String amount) {
    return '−$amount';
  }

  @override
  String onboardingProgress(int current, int total) {
    return 'Step $current of $total';
  }

  @override
  String get onboardingNext => 'Next';

  @override
  String get onboardingBack => 'Back';

  @override
  String get onboardingFinish => 'Finish';

  @override
  String get onboardingFinishFailed => 'Couldn’t finish setup. Try again.';

  @override
  String get onboardingPeriodTitle => 'When does your month start?';

  @override
  String get onboardingPeriodBody => 'Totals and budgets reset on this day.';

  @override
  String get onboardingCurrencyTitle => 'What currency do you spend in?';

  @override
  String get onboardingCurrencyBody =>
      'New entries start in this currency. You can log others too.';

  @override
  String get onboardingThemeTitle => 'Pick a look';

  @override
  String get onboardingThemeBody => 'You can change this later in Settings.';

  @override
  String get smsDebugOpenCaptureSettings => 'Debug: open SMS capture settings';

  @override
  String get smsTab => 'Inbox';

  @override
  String get smsInboxTitle => 'Inbox';

  @override
  String get smsInboxEmpty => 'All clear.';

  @override
  String get smsInboxLoadFailed => 'Couldn\'t load your Inbox.';

  @override
  String get smsPaste => 'Paste SMS';

  @override
  String get smsPasteTitle => 'Paste an SMS';

  @override
  String get smsPasteSender => 'Sender (optional)';

  @override
  String get smsPasteSenderHint => 'e.g. VM-HDFCBK-T';

  @override
  String get smsPasteMessage => 'Message';

  @override
  String get smsPasteSubmit => 'Add to Inbox';

  @override
  String get smsPasteMessageEmpty => 'Paste or type the message.';

  @override
  String get smsPasteUnreadable =>
      'Couldn\'t find a transaction in this message.';

  @override
  String get smsPasteAlreadyInInbox => 'Already in your Inbox.';

  @override
  String get smsPasteAlreadyImported => 'Already imported.';

  @override
  String get smsPasteFailed => 'Couldn\'t save the message. Try again.';

  @override
  String get smsPasteAdded => 'Added to your Inbox.';

  @override
  String get smsReviewChip => 'Needs review';

  @override
  String smsReviewSemantics(String row) {
    return 'Needs review, $row';
  }

  @override
  String get smsReviewConfidenceHigh => 'Confident match';

  @override
  String get smsReviewConfidenceLow => 'Check the details';

  @override
  String get smsReviewApprove => 'Approve';

  @override
  String get smsReviewEdit => 'Edit';

  @override
  String get smsReviewIgnore => 'Ignore';

  @override
  String get smsReviewIgnored => 'Ignored.';

  @override
  String get smsReviewApproveFailed => 'Couldn\'t approve that. Try again.';

  @override
  String get smsReviewIgnoreFailed => 'Couldn\'t ignore that. Try again.';

  @override
  String get smsReviewCategoryHint => 'Change category';

  @override
  String get smsReviewCategoryTitle => 'Change category';

  @override
  String get smsReviewCategoryBudgeted => 'With a budget';

  @override
  String get smsReviewCategoryOthers => 'Other categories';

  @override
  String get smsReviewCategoryLoadFailed => 'Couldn\'t load your categories.';

  @override
  String get smsReviewCategoryFailed =>
      'Couldn\'t change the category. Try again.';

  @override
  String get smsRawLabel => 'Original SMS';

  @override
  String get smsDeletedImported => 'Ignored. It won\'t come back.';

  @override
  String smsReviewPrompt(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count messages need a look.',
      one: '1 message needs a look.',
    );
    return '$_temp0';
  }

  @override
  String get smsReviewPromptAction => 'Review ›';

  @override
  String smsReviewPromptSemantics(String prompt) {
    return '$prompt Review';
  }

  @override
  String get smsSendersTitle => 'Senders';

  @override
  String get smsSendersAdd => 'Add sender';

  @override
  String get smsSendersSeededGroup => 'Bank senders';

  @override
  String get smsSendersUserGroup => 'Added by you';

  @override
  String get smsSendersEmpty =>
      'No senders yet. Add one, or paste a message from your Inbox.';

  @override
  String get smsSendersLoadFailed => 'Couldn\'t load your senders.';

  @override
  String smsSenderRowSemantics(String key, String bank) {
    return '$key, $bank';
  }

  @override
  String smsSenderRemoveSemantics(String key) {
    return 'Remove $key';
  }

  @override
  String smsSenderRemoveConfirm(String key) {
    return 'Stop reading messages from $key? Messages already imported stay as they are.';
  }

  @override
  String get smsSenderRemove => 'Remove';

  @override
  String get smsSenderRemoveFailed =>
      'Couldn\'t remove that sender. Try again.';

  @override
  String get smsSenderAddTitle => 'Add a sender';

  @override
  String get smsSenderAddField => 'Sender ID';

  @override
  String get smsSenderAddHint => 'e.g. VM-HDFCBK-T';

  @override
  String get smsSenderAddSubmit => 'Add';

  @override
  String get smsSenderAddInvalid =>
      'That isn\'t a bank sender ID. Use the letters your bank\'s messages come from, like HDFCBK.';

  @override
  String smsSenderAddAlready(String key) {
    return '$key is already added.';
  }

  @override
  String get smsSenderAddFailed => 'Couldn\'t add that sender. Try again.';

  @override
  String smsSenderAdded(String key) {
    return 'New messages from $key will be captured from now on. Older ones can be pasted from your Inbox.';
  }

  @override
  String smsImportAddedAndReview(int added, int toReview) {
    String _temp0 = intl.Intl.pluralLogic(
      added,
      locale: localeName,
      other: '$added added',
    );
    String _temp1 = intl.Intl.pluralLogic(
      toReview,
      locale: localeName,
      other: '$toReview to review',
    );
    return '$_temp0 · $_temp1';
  }

  @override
  String smsImportAdded(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count added',
    );
    return '$_temp0';
  }

  @override
  String smsImportToReview(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count to review',
    );
    return '$_temp0';
  }

  @override
  String smsImportResultSemantics(int added, int toReview) {
    String _temp0 = intl.Intl.pluralLogic(
      toReview,
      locale: localeName,
      other: '$added transactions added and $toReview waiting for review.',
      one: '$added transactions added and 1 waiting for review.',
      zero: '$added transactions added.',
    );
    String _temp1 = intl.Intl.pluralLogic(
      toReview,
      locale: localeName,
      other: '1 transaction added and $toReview waiting for review.',
      one: '1 transaction added and 1 waiting for review.',
      zero: '1 transaction added.',
    );
    String _temp2 = intl.Intl.pluralLogic(
      toReview,
      locale: localeName,
      other: '$toReview transactions waiting for review.',
      one: '1 transaction waiting for review.',
    );
    String _temp3 = intl.Intl.pluralLogic(
      added,
      locale: localeName,
      other: '$_temp0',
      one: '$_temp1',
      zero: '$_temp2',
    );
    return '$_temp3';
  }

  @override
  String get smsImportNothingNew => 'Nothing new';

  @override
  String get smsImportDropped =>
      'Some messages were missed while BudgetMane was closed for a long time. Paste them from your Inbox.';

  @override
  String get smsImportReady => 'New bank SMS will land here as they arrive.';

  @override
  String get smsOnboardingTitle => 'Bank SMS';

  @override
  String get smsOnboardingBody =>
      'BudgetMane reads only bank SMS notifications from known bank senders, to add your spending for you. Nothing leaves your phone.';

  @override
  String get smsOnboardingPaste =>
      'Rather not? You can paste a bank SMS from your Inbox any time.';

  @override
  String get smsCaptureTurnOn => 'Turn on SMS capture';

  @override
  String get smsCaptureIsOn => 'SMS capture is on';

  @override
  String get smsCaptureIsOff => 'SMS capture is off.';

  @override
  String get smsCapturePasteOnly => 'This build imports by paste only.';

  @override
  String get smsCaptureLowRam =>
      'This phone can\'t run SMS capture, so paste your bank SMS instead.';

  @override
  String get smsCaptureNoSmsApp =>
      'This phone has no default SMS app, so SMS capture can\'t run; paste your bank SMS instead.';

  @override
  String get smsAutoAdd => 'Auto-add confident matches';

  @override
  String get smsAutoAddHint => 'Other matches wait in your Inbox for review.';

  @override
  String get smsSettingsGroup => 'SMS';

  @override
  String get smsSettingsCapture => 'SMS capture';

  @override
  String get smsSettingsRevokeHint =>
      'To fully stop it, turn off BudgetMane\'s notification access in Android Settings.';

  @override
  String get smsRestrictedTitle => 'If Android said this setting is restricted';

  @override
  String get smsRestrictedStep1 => '1. Open app settings for BudgetMane.';

  @override
  String get smsRestrictedStep2 =>
      '2. Open the ⋮ menu and tap \"Allow restricted settings\".';

  @override
  String get smsRestrictedStep3 => '3. Come back and turn on SMS capture.';

  @override
  String get smsRestrictedOpenAppSettings => 'Open app settings';

  @override
  String gameXpProgress(int into, int next) {
    final intl.NumberFormat intoNumberFormat = intl.NumberFormat.decimalPattern(
      localeName,
    );
    final String intoString = intoNumberFormat.format(into);
    final intl.NumberFormat nextNumberFormat = intl.NumberFormat.decimalPattern(
      localeName,
    );
    final String nextString = nextNumberFormat.format(next);

    return '$intoString / $nextString XP';
  }

  @override
  String gameXpSemantics(int level, int into, int next, int nextLevel) {
    final intl.NumberFormat levelNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String levelString = levelNumberFormat.format(level);
    final intl.NumberFormat intoNumberFormat = intl.NumberFormat.decimalPattern(
      localeName,
    );
    final String intoString = intoNumberFormat.format(into);
    final intl.NumberFormat nextNumberFormat = intl.NumberFormat.decimalPattern(
      localeName,
    );
    final String nextString = nextNumberFormat.format(next);
    final intl.NumberFormat nextLevelNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String nextLevelString = nextLevelNumberFormat.format(nextLevel);

    return 'Level $levelString, $intoString of $nextString XP to level $nextLevelString';
  }

  @override
  String gameLogStreakSemantics(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString-day logging streak',
      one: '1-day logging streak',
    );
    return '$_temp0';
  }

  @override
  String gameXpSemanticsWithStreak(String xp, String streak) {
    return '$xp, $streak';
  }

  @override
  String get gameAwardFirstLogTitle => 'First log';

  @override
  String get gameAwardFirstLogCondition => 'Logged your first transaction';

  @override
  String get gameAwardFirstBudgetTitle => 'First budget';

  @override
  String get gameAwardFirstBudgetCondition => 'Created your first budget';

  @override
  String get gameAwardFirstSmsTitle => 'First import';

  @override
  String get gameAwardFirstSmsCondition =>
      'Imported a transaction from a bank SMS';

  @override
  String gameAwardLogStreakTitle(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString-day streak';
  }

  @override
  String gameAwardLogStreakCondition(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Logged something $countString days in a row';
  }

  @override
  String get gameAwardSurvivorTitle => 'Survivor';

  @override
  String get gameAwardSurvivorCondition => 'Survived a full budget period';

  @override
  String gameAwardPeriodStreakTitle(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString-period streak';
  }

  @override
  String gameAwardPeriodStreakCondition(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'One budget survived $countString periods in a row';
  }

  @override
  String get gameAwardUntouchedTitle => 'Untouched';

  @override
  String get gameAwardUntouchedCondition =>
      'Survived a period with at least half its HP left';

  @override
  String get gameAwardComebackTitle => 'Comeback';

  @override
  String get gameAwardComebackCondition =>
      'Survived a period right after one that ended in debt';

  @override
  String get gameAwardFullHouseTitle => 'Full house';

  @override
  String get gameAwardFullHouseCondition =>
      '3 or more budgets all survived the same period';

  @override
  String gameAwardLevelTitle(int level) {
    final intl.NumberFormat levelNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String levelString = levelNumberFormat.format(level);

    return 'Level $levelString';
  }

  @override
  String gameAwardLevelCondition(int level) {
    final intl.NumberFormat levelNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String levelString = levelNumberFormat.format(level);

    return 'Reached level $levelString';
  }

  @override
  String get gameAwardUnlocked => 'Award unlocked';

  @override
  String gameAwardUnlockedSemantics(String name) {
    return 'Award unlocked: $name';
  }

  @override
  String gameAwardsUnlockedSummary(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString awards unlocked',
      one: '1 award unlocked',
    );
    return '$_temp0';
  }

  @override
  String get gameAwardDismiss => 'Nice';

  @override
  String gameAwardLockedSemantics(String name) {
    return '$name, locked';
  }

  @override
  String gameTotalXp(int total) {
    final intl.NumberFormat totalNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String totalString = totalNumberFormat.format(total);

    return '$totalString XP total';
  }

  @override
  String gameYouProgressSemantics(String xp, int total) {
    final intl.NumberFormat totalNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String totalString = totalNumberFormat.format(total);

    return '$xp, $totalString XP total';
  }

  @override
  String get gameAwardsTitle => 'Awards';

  @override
  String gameAwardsCount(int unlocked, int total) {
    final intl.NumberFormat unlockedNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String unlockedString = unlockedNumberFormat.format(unlocked);
    final intl.NumberFormat totalNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String totalString = totalNumberFormat.format(total);

    return '$unlockedString of $totalString unlocked';
  }

  @override
  String gameAwardsNewCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString new',
      one: '1 new',
    );
    return '$_temp0';
  }

  @override
  String get gameAwardNew => 'new';

  @override
  String gameAwardUnlockedOn(String date) {
    return 'Unlocked $date';
  }

  @override
  String gameAwardsPreviewSemantics(int unlocked, int total) {
    final intl.NumberFormat unlockedNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String unlockedString = unlockedNumberFormat.format(unlocked);
    final intl.NumberFormat totalNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String totalString = totalNumberFormat.format(total);

    return 'Awards, $unlockedString of $totalString unlocked';
  }

  @override
  String gameAwardsPreviewNewSemantics(String preview, String newCount) {
    return '$preview, $newCount';
  }

  @override
  String gameAwardTileNewSemantics(String tile) {
    return '$tile, new';
  }

  @override
  String gameAwardTileUnlockedSemantics(String title, String date) {
    return '$title, unlocked $date';
  }

  @override
  String gameAwardTileLockedSemantics(String title, String condition) {
    return '$title, locked, $condition';
  }

  @override
  String get insightsTab => 'Insights';

  @override
  String get insightsTitle => 'Insights';

  @override
  String get insightsWeek => 'Week';

  @override
  String get insightsMonth => 'Month';

  @override
  String get insightsYear => 'Year';

  @override
  String insightsRange(String start, String end) {
    return '$start – $end';
  }

  @override
  String get insightsSpent => 'Spent';

  @override
  String get insightsReceived => 'Received';

  @override
  String insightsTotalsSemantics(String label, String amounts) {
    return '$label: $amounts';
  }

  @override
  String get insightsEmpty =>
      'Nothing logged yet. Add one, or let your bank SMS land here.';

  @override
  String get insightsLoadFailed => 'Couldn’t work out these totals.';

  @override
  String get insightsChartSpent => 'Spent by category';

  @override
  String get insightsChartReceived => 'Received by category';

  @override
  String insightsChartCurrency(String heading, String currency) {
    return '$heading · $currency';
  }

  @override
  String insightsSummarySpent(String category, String range, String amount) {
    String _temp0 = intl.Intl.selectLogic(range, {
      'week': 'this week',
      'month': 'this month',
      'year': 'this year',
      'other': 'this period',
    });
    return '$category is your biggest spend $_temp0, $amount';
  }

  @override
  String insightsSummaryReceived(String category, String range, String amount) {
    String _temp0 = intl.Intl.selectLogic(range, {
      'week': 'this week',
      'month': 'this month',
      'year': 'this year',
      'other': 'this period',
    });
    return '$category is your biggest income $_temp0, $amount';
  }

  @override
  String insightsBarSemantics(String category, String amount) {
    return '$category, $amount';
  }

  @override
  String insightsDrillDownLabel(
    String dates,
    String direction,
    String currency,
  ) {
    return '$dates · $direction · $currency';
  }

  @override
  String get aboutTitle => 'About';

  @override
  String get aboutYouLink => 'About';

  @override
  String get aboutVersion => 'Version';

  @override
  String aboutVersionValue(String version, int build) {
    return '$version (build $build)';
  }

  @override
  String get aboutVersionUnknown => '—';

  @override
  String get aboutLicense => 'License';

  @override
  String get aboutLicenseValue => 'GPLv3';

  @override
  String get aboutLicenseTitle => 'GNU GPLv3';

  @override
  String get aboutThirdPartyLicenses => 'Third-party licenses';

  @override
  String get aboutCreditsGroup => 'Credits';

  @override
  String get aboutCreditGymManeArt =>
      'Badge art from and based on GymMane art by InlitX, CC BY-SA 4.0';

  @override
  String get aboutCreditGymManeCode => 'Code ported from GymMane, GPLv3';

  @override
  String get aboutCreditKharcha =>
      'Categories, SMS parser and senders from Kharcha, MIT';

  @override
  String get aboutCreditNunito =>
      'Nunito font by the Nunito Project Authors, SIL OFL 1.1';

  @override
  String get aboutCreditPhosphor => 'Phosphor Icons, MIT';

  @override
  String get backupTitle => 'Backup';

  @override
  String get backupYouLink => 'Backup';

  @override
  String get backupNotice =>
      'Backups aren\'t encrypted. Anyone with the file can read your spending.';

  @override
  String get backupExport => 'Export a backup';

  @override
  String get backupExportChoiceTitle => 'Export to';

  @override
  String get backupShare => 'Share';

  @override
  String get backupSave => 'Save to device';

  @override
  String backupExported(String fileName) {
    return 'Exported $fileName';
  }

  @override
  String get backupExportFailed => 'Couldn\'t export the backup. Try again.';

  @override
  String get backupRestore => 'Restore a backup';

  @override
  String get backupOnboardingTitle => 'Welcome to BudgetMane';

  @override
  String get backupOnboardingBody =>
      'Set up a few basics, or restore a backup to pick up where you left off.';

  @override
  String get backupRestoreConfirmTitle => 'Restore this backup';

  @override
  String get backupRestoreConfirmBody =>
      'Restoring replaces everything on this phone.';

  @override
  String get backupRestoreConfirmSms =>
      'SMS imported after this backup was made won\'t come back. You can paste them again.';

  @override
  String get backupRestoreConfirm => 'Restore';

  @override
  String get backupRestoreCancel => 'Cancel';

  @override
  String get backupRestoring => 'Restoring…';

  @override
  String get backupRestored => 'Backup restored';

  @override
  String get backupRestoreNewer =>
      'This backup is from a newer BudgetMane. Update the app first.';

  @override
  String get backupRestoreInvalid => 'This file isn\'t a BudgetMane backup.';

  @override
  String get backupRestoreFailed =>
      'Couldn\'t restore the backup. Nothing was changed.';

  @override
  String get backupRestoreRestart =>
      'Couldn\'t finish restoring. Close and reopen BudgetMane to get your data back.';

  @override
  String get backupRestoreFinishFailed =>
      'Backup restored, but something went wrong. Restart BudgetMane if anything looks off.';

  @override
  String get backupRestoreInterrupted =>
      'The last restore didn\'t finish. Your data is as it was before it started.';

  @override
  String backupLastAt(String date) {
    return 'Last backup: $date';
  }

  @override
  String get backupLastNever => 'No backup yet';

  @override
  String backupNudgeDaysAgo(int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: 'Last backup was $days days ago.',
      one: 'Last backup was 1 day ago.',
    );
    return '$_temp0';
  }

  @override
  String get backupNudgeNever => 'You haven\'t backed up yet.';

  @override
  String get backupNudgeBackUp => 'Back up';

  @override
  String get backupNudgeLater => 'Later';

  @override
  String get merchantRulesTitle => 'Merchant rules';

  @override
  String get merchantRulesIntro =>
      'When you change a review card\'s category, BudgetMane remembers it for that merchant\'s next messages.';

  @override
  String get merchantRulesEmpty => 'No merchant rules yet.';

  @override
  String get merchantRulesLoadFailed => 'Couldn\'t load your merchant rules.';

  @override
  String merchantRuleRowSemantics(String merchant, String category) {
    return '$merchant, $category';
  }

  @override
  String merchantRuleRemoveSemantics(String merchant) {
    return 'Remove the rule for $merchant';
  }

  @override
  String merchantRuleRemoveConfirm(String merchant, String category) {
    return 'Stop putting $merchant in $category? Transactions already imported keep their category.';
  }

  @override
  String get merchantRuleRemove => 'Remove';

  @override
  String get merchantRuleRemoveFailed =>
      'Couldn\'t remove that rule. Try again.';
}
