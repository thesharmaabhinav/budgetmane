import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[Locale('en')];

  /// The application name, shown as the window and task-switcher title.
  ///
  /// In en, this message translates to:
  /// **'BudgetMane'**
  String get appTitle;

  /// Nav pill label for the Home tab.
  ///
  /// In en, this message translates to:
  /// **'Home'**
  String get appTabHome;

  /// Nav pill label for the You tab (settings, awards, backup).
  ///
  /// In en, this message translates to:
  /// **'You'**
  String get appTabYou;

  /// Nav badge text when more than 99 items are waiting.
  ///
  /// In en, this message translates to:
  /// **'99+'**
  String get appNavBadgeOverflow;

  /// TalkBack label for a nav tab that carries a review badge.
  ///
  /// In en, this message translates to:
  /// **'{tab}, {count, plural, =1{1 message needs review} other{{count} messages need review}}'**
  String appNavBadgeSemantics(String tab, int count);

  /// You tab link that opens the Settings screen.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get appYouSettings;

  /// Title of the Settings screen.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get settingsTitle;

  /// Settings group label for the core preferences; shown in capitals.
  ///
  /// In en, this message translates to:
  /// **'General'**
  String get settingsGroupGeneral;

  /// Settings row and sheet title: the day of the month each budget period starts.
  ///
  /// In en, this message translates to:
  /// **'Period start day'**
  String get settingsPeriodStartDay;

  /// Hint under the period start day grid, for days like 31 that some months lack.
  ///
  /// In en, this message translates to:
  /// **'Short months use their last day.'**
  String get settingsPeriodStartDayHint;

  /// Settings row and sheet title: the currency new entries start in.
  ///
  /// In en, this message translates to:
  /// **'Default currency'**
  String get settingsDefaultCurrency;

  /// Placeholder of the search field in the currency picker.
  ///
  /// In en, this message translates to:
  /// **'Search code or name'**
  String get settingsCurrencySearch;

  /// Notice at the top of the currency picker: changing the default never converts stored amounts.
  ///
  /// In en, this message translates to:
  /// **'Existing budgets and transactions keep their currency.'**
  String get settingsCurrencyKeepNotice;

  /// Settings row and sheet title for the app theme.
  ///
  /// In en, this message translates to:
  /// **'Theme'**
  String get settingsTheme;

  /// Theme option that follows the device setting.
  ///
  /// In en, this message translates to:
  /// **'System'**
  String get settingsThemeSystem;

  /// Theme option: always light.
  ///
  /// In en, this message translates to:
  /// **'Light'**
  String get settingsThemeLight;

  /// Theme option: always dark.
  ///
  /// In en, this message translates to:
  /// **'Dark'**
  String get settingsThemeDark;

  /// Theme option: dark with pure-black surfaces.
  ///
  /// In en, this message translates to:
  /// **'AMOLED'**
  String get settingsThemeAmoled;

  /// Snackbar shown when a setting fails to save; the old value stays.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t save that setting. Try again.'**
  String get settingsSaveFailed;

  /// English name of an ISO-4217 currency code; falls back to the code itself.
  ///
  /// In en, this message translates to:
  /// **'{code, select, AED{UAE Dirham} AFN{Afghani} ALL{Lek} AMD{Armenian Dram} AOA{Kwanza} ARS{Argentine Peso} AUD{Australian Dollar} AWG{Aruban Florin} AZN{Azerbaijan Manat} BAM{Convertible Mark} BBD{Barbados Dollar} BDT{Taka} BHD{Bahraini Dinar} BIF{Burundi Franc} BMD{Bermudian Dollar} BND{Brunei Dollar} BOB{Boliviano} BOV{Mvdol} BRL{Brazilian Real} BSD{Bahamian Dollar} BTN{Ngultrum} BWP{Pula} BYN{Belarusian Ruble} BZD{Belize Dollar} CAD{Canadian Dollar} CDF{Congolese Franc} CHE{WIR Euro} CHF{Swiss Franc} CHW{WIR Franc} CLF{Unidad de Fomento} CLP{Chilean Peso} CNY{Yuan Renminbi} COP{Colombian Peso} COU{Unidad de Valor Real} CRC{Costa Rican Colon} CUP{Cuban Peso} CVE{Cabo Verde Escudo} CZK{Czech Koruna} DJF{Djibouti Franc} DKK{Danish Krone} DOP{Dominican Peso} DZD{Algerian Dinar} EGP{Egyptian Pound} ERN{Nakfa} ETB{Ethiopian Birr} EUR{Euro} FJD{Fiji Dollar} FKP{Falkland Islands Pound} GBP{Pound Sterling} GEL{Lari} GHS{Ghana Cedi} GIP{Gibraltar Pound} GMD{Dalasi} GNF{Guinean Franc} GTQ{Quetzal} GYD{Guyana Dollar} HKD{Hong Kong Dollar} HNL{Lempira} HTG{Gourde} HUF{Forint} IDR{Rupiah} ILS{New Israeli Sheqel} INR{Indian Rupee} IQD{Iraqi Dinar} IRR{Iranian Rial} ISK{Iceland Krona} JMD{Jamaican Dollar} JOD{Jordanian Dinar} JPY{Yen} KES{Kenyan Shilling} KGS{Som} KHR{Riel} KMF{Comorian Franc} KPW{North Korean Won} KRW{Won} KWD{Kuwaiti Dinar} KYD{Cayman Islands Dollar} KZT{Tenge} LAK{Lao Kip} LBP{Lebanese Pound} LKR{Sri Lanka Rupee} LRD{Liberian Dollar} LSL{Loti} LYD{Libyan Dinar} MAD{Moroccan Dirham} MDL{Moldovan Leu} MGA{Malagasy Ariary} MKD{Denar} MMK{Kyat} MNT{Tugrik} MOP{Pataca} MRU{Ouguiya} MUR{Mauritius Rupee} MVR{Rufiyaa} MWK{Malawi Kwacha} MXN{Mexican Peso} MXV{Mexican Unidad de Inversion (UDI)} MYR{Malaysian Ringgit} MZN{Mozambique Metical} NAD{Namibia Dollar} NGN{Naira} NIO{Cordoba Oro} NOK{Norwegian Krone} NPR{Nepalese Rupee} NZD{New Zealand Dollar} OMR{Rial Omani} PAB{Balboa} PEN{Sol} PGK{Kina} PHP{Philippine Peso} PKR{Pakistan Rupee} PLN{Zloty} PYG{Guarani} QAR{Qatari Rial} RON{Romanian Leu} RSD{Serbian Dinar} RUB{Russian Ruble} RWF{Rwanda Franc} SAR{Saudi Riyal} SBD{Solomon Islands Dollar} SCR{Seychelles Rupee} SDG{Sudanese Pound} SEK{Swedish Krona} SGD{Singapore Dollar} SHP{Saint Helena Pound} SLE{Leone} SOS{Somali Shilling} SRD{Surinam Dollar} SSP{South Sudanese Pound} STN{Dobra} SVC{El Salvador Colon} SYP{Syrian Pound} SZL{Lilangeni} THB{Baht} TJS{Somoni} TMT{Turkmenistan New Manat} TND{Tunisian Dinar} TOP{Pa’anga} TRY{Turkish Lira} TTD{Trinidad and Tobago Dollar} TWD{New Taiwan Dollar} TZS{Tanzanian Shilling} UAH{Hryvnia} UGX{Uganda Shilling} USD{US Dollar} USN{US Dollar (Next day)} UYI{Uruguay Peso en Unidades Indexadas (UI)} UYU{Peso Uruguayo} UYW{Unidad Previsional} UZS{Uzbekistan Sum} VED{Bolívar Soberano (VED)} VES{Bolívar Soberano} VND{Dong} VUV{Vatu} WST{Tala} XAF{CFA Franc BEAC} XCD{East Caribbean Dollar} XCG{Caribbean Guilder} XOF{CFA Franc BCEAO} XPF{CFP Franc} YER{Yemeni Rial} ZAR{Rand} ZMW{Zambian Kwacha} ZWG{Zimbabwe Gold} other{{code}}}'**
  String settingsCurrencyName(String code);
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
