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

  /// You tab link that opens the Categories screen.
  ///
  /// In en, this message translates to:
  /// **'Categories'**
  String get appYouCategories;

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

  /// Title of the Categories screen.
  ///
  /// In en, this message translates to:
  /// **'Categories'**
  String get categoriesTitle;

  /// Categories row and sheet title for adding a new category.
  ///
  /// In en, this message translates to:
  /// **'Add category'**
  String get categoriesAdd;

  /// Categories group label for archived categories; shown in capitals.
  ///
  /// In en, this message translates to:
  /// **'Archived'**
  String get categoriesArchivedGroup;

  /// Label of the category name field.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get categoriesName;

  /// Label above the category icon grid; shown in capitals.
  ///
  /// In en, this message translates to:
  /// **'Icon'**
  String get categoriesIcon;

  /// Label above the category color swatches; shown in capitals.
  ///
  /// In en, this message translates to:
  /// **'Color'**
  String get categoriesColor;

  /// Button that saves the category sheet.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get categoriesSave;

  /// Button that archives a category; it leaves pickers but keeps its history.
  ///
  /// In en, this message translates to:
  /// **'Archive'**
  String get categoriesArchive;

  /// Button that brings an archived category back.
  ///
  /// In en, this message translates to:
  /// **'Restore'**
  String get categoriesRestore;

  /// Button that deletes an unused category, and the confirm action of its dialog.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get categoriesDelete;

  /// Confirm dialog text before deleting an unused category.
  ///
  /// In en, this message translates to:
  /// **'Delete {name}? This can’t be undone.'**
  String categoriesDeleteConfirm(String name);

  /// Inline error when the category name is blank.
  ///
  /// In en, this message translates to:
  /// **'Give it a name.'**
  String get categoriesNameEmpty;

  /// Inline error when another category (archived ones too) has the same name, ignoring case.
  ///
  /// In en, this message translates to:
  /// **'You already have a category with that name.'**
  String get categoriesNameDuplicate;

  /// Inline message when the user tries to archive or delete Transfers.
  ///
  /// In en, this message translates to:
  /// **'Transfers stays. Imports fall back to it.'**
  String get categoriesRefusedTransfers;

  /// Inline message when the user tries to archive or delete the last active category.
  ///
  /// In en, this message translates to:
  /// **'Keep at least one category active.'**
  String get categoriesRefusedLast;

  /// Inline message when the user tries to archive a category that has an active budget.
  ///
  /// In en, this message translates to:
  /// **'End its budget first.'**
  String get categoriesRefusedBudget;

  /// Snackbar shown when a category change fails to save; nothing changes.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t save that change. Try again.'**
  String get categoriesSaveFailed;

  /// TalkBack name of a category icon in the picker.
  ///
  /// In en, this message translates to:
  /// **'{key, select, forkKnife{Fork and knife} shoppingCart{Shopping cart} airplaneTilt{Airplane} receipt{Receipt} shoppingBag{Shopping bag} heartbeat{Heartbeat} filmSlate{Film slate} arrowsLeftRight{Arrows} house{House} car{Car} gasPump{Fuel pump} coffee{Coffee cup} gift{Gift} graduationCap{Graduation cap} pawPrint{Paw print} barbell{Barbell} wrench{Wrench} lightning{Lightning} phone{Phone} tShirt{T-shirt} bus{Bus} book{Book} gameController{Game controller} piggyBank{Piggy bank} other{Icon}}'**
  String categoriesIconName(String key);

  /// TalkBack name of a category color swatch; name is the part of the cat-* token after "cat-".
  ///
  /// In en, this message translates to:
  /// **'{name, select, food{Orange} groceries{Green} travel{Blue} bills{Purple} shopping{Pink} health{Teal} entertainment{Gold} transfers{Taupe} rose{Rose} amber{Amber} olive{Olive} emerald{Emerald} cyan{Cyan} indigo{Indigo} plum{Plum} slate{Slate} other{Color}}'**
  String categoriesColorName(String name);

  /// Opens the transaction sheet: the TalkBack label of the Home add button, and the visible label of the button under the empty-ledger message on Home.
  ///
  /// In en, this message translates to:
  /// **'Add transaction'**
  String get ledgerAdd;

  /// Title of the sheet that adds a transaction.
  ///
  /// In en, this message translates to:
  /// **'Add transaction'**
  String get ledgerSheetTitle;

  /// Direction option: money spent.
  ///
  /// In en, this message translates to:
  /// **'Debit'**
  String get ledgerDebit;

  /// Direction option: money received.
  ///
  /// In en, this message translates to:
  /// **'Credit'**
  String get ledgerCredit;

  /// Label of the amount field.
  ///
  /// In en, this message translates to:
  /// **'Amount'**
  String get ledgerAmount;

  /// Title of the transaction currency picker.
  ///
  /// In en, this message translates to:
  /// **'Currency'**
  String get ledgerCurrency;

  /// TalkBack label of the currency button in the transaction sheet.
  ///
  /// In en, this message translates to:
  /// **'Currency, {code}, {name}'**
  String ledgerCurrencySemantics(String code, String name);

  /// Label of the merchant field: who was paid or who paid.
  ///
  /// In en, this message translates to:
  /// **'Merchant'**
  String get ledgerMerchant;

  /// Label above the category choices; shown in capitals.
  ///
  /// In en, this message translates to:
  /// **'Category'**
  String get ledgerCategory;

  /// Label of the date row.
  ///
  /// In en, this message translates to:
  /// **'Date'**
  String get ledgerDate;

  /// TalkBack label of the date row, which opens the date picker.
  ///
  /// In en, this message translates to:
  /// **'Date, {date}'**
  String ledgerDateSemantics(String date);

  /// Label above the converted amount, shown when the currency is not the default.
  ///
  /// In en, this message translates to:
  /// **'Converted amount'**
  String get ledgerConverted;

  /// Converted amount option: type the exchange rate.
  ///
  /// In en, this message translates to:
  /// **'Enter rate'**
  String get ledgerEnterRate;

  /// Converted amount option: type what was charged in the default currency.
  ///
  /// In en, this message translates to:
  /// **'Enter charged amount'**
  String get ledgerEnterCharged;

  /// Label of the rate field: how many units of the default currency one unit of the entry currency is worth.
  ///
  /// In en, this message translates to:
  /// **'1 {from} = ? {to}'**
  String ledgerRateHint(String from, String to);

  /// Label of the charged amount field.
  ///
  /// In en, this message translates to:
  /// **'Charged in {currency}'**
  String ledgerChargedHint(String currency);

  /// Button that saves the transaction.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get ledgerSave;

  /// Inline error when the amount is empty, malformed or zero.
  ///
  /// In en, this message translates to:
  /// **'Enter an amount above 0.'**
  String get ledgerAmountInvalid;

  /// Inline error when the amount has more decimal places than its currency allows.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{{currency} has no decimal places.} =1{{currency} has 1 decimal place.} other{{currency} has {count} decimal places.}}'**
  String ledgerAmountTooManyDecimals(String currency, int count);

  /// Inline error when the merchant is blank.
  ///
  /// In en, this message translates to:
  /// **'Add who you paid or who paid you.'**
  String get ledgerMerchantEmpty;

  /// Inline error when no category is chosen.
  ///
  /// In en, this message translates to:
  /// **'Pick a category.'**
  String get ledgerCategoryEmpty;

  /// Inline error when the converted amount is missing, malformed or zero.
  ///
  /// In en, this message translates to:
  /// **'Enter a rate or charged amount above 0.'**
  String get ledgerConvertedInvalid;

  /// Inline message when saving the transaction fails in storage; the sheet stays open.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t save that. Try again.'**
  String get ledgerSaveFailed;

  /// Home section label above the latest transactions; shown in capitals.
  ///
  /// In en, this message translates to:
  /// **'Recent'**
  String get ledgerRecent;

  /// Home recent section when the ledger is empty.
  ///
  /// In en, this message translates to:
  /// **'Nothing logged yet. Add one.'**
  String get ledgerRecentEmpty;

  /// A debit amount in a row, with a minus sign.
  ///
  /// In en, this message translates to:
  /// **'−{amount}'**
  String ledgerAmountDebit(String amount);

  /// A credit amount in a row, with a plus sign.
  ///
  /// In en, this message translates to:
  /// **'+{amount}'**
  String ledgerAmountCredit(String amount);

  /// TalkBack label of a transaction row; direction is debit or credit.
  ///
  /// In en, this message translates to:
  /// **'{direction, select, debit{spent {amount} at {merchant}} credit{received {amount} from {merchant}} other{{amount}, {merchant}}}'**
  String ledgerRowSemantics(String direction, String amount, String merchant);

  /// Second line of a transaction row: the local date, then the category name.
  ///
  /// In en, this message translates to:
  /// **'{date} · {category}'**
  String ledgerRowMeta(String date, String category);

  /// Title of the transaction sheet when it edits an existing transaction.
  ///
  /// In en, this message translates to:
  /// **'Edit transaction'**
  String get ledgerEditTitle;

  /// Button that deletes a transaction, in the sheet and behind a swiped row; also the TalkBack custom action on a row.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get ledgerDelete;

  /// Snackbar after a transaction is deleted; it offers Undo.
  ///
  /// In en, this message translates to:
  /// **'Deleted.'**
  String get ledgerDeleted;

  /// Snackbar action that restores the transaction just deleted.
  ///
  /// In en, this message translates to:
  /// **'Undo'**
  String get ledgerUndo;

  /// Message when deleting a transaction fails in storage; the transaction stays.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t delete that. Try again.'**
  String get ledgerDeleteFailed;

  /// Snackbar when Undo fails to restore a deleted transaction; it stays deleted.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t bring that back.'**
  String get ledgerUndoFailed;

  /// One-time hint under the Recent header teaching swipe to delete.
  ///
  /// In en, this message translates to:
  /// **'Swipe a row left to delete it.'**
  String get ledgerSwipeHint;

  /// Link beside the Recent header on Home that opens All transactions.
  ///
  /// In en, this message translates to:
  /// **'See all'**
  String get ledgerSeeAll;

  /// Title of the screen listing the whole ledger.
  ///
  /// In en, this message translates to:
  /// **'All transactions'**
  String get ledgerAllTitle;

  /// Label of the merchant search field on All transactions.
  ///
  /// In en, this message translates to:
  /// **'Search merchants'**
  String get ledgerSearchHint;

  /// Status filter chip on All transactions: every transaction.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get ledgerFilterAll;

  /// Status filter chip on All transactions: transactions that count toward totals.
  ///
  /// In en, this message translates to:
  /// **'Counted'**
  String get ledgerFilterCounted;

  /// Status filter chip on All transactions: transactions waiting for review.
  ///
  /// In en, this message translates to:
  /// **'Review'**
  String get ledgerFilterReview;

  /// Status filter chip on All transactions: transactions the user ignored.
  ///
  /// In en, this message translates to:
  /// **'Ignored'**
  String get ledgerFilterIgnored;

  /// Shown on All transactions when no transaction passes the filter and search.
  ///
  /// In en, this message translates to:
  /// **'Nothing matches.'**
  String get ledgerAllEmpty;

  /// Shown on All transactions when the ledger can't be read.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t load your transactions.'**
  String get ledgerAllLoadFailed;

  /// Header of the totals section on Home, shown in capitals.
  ///
  /// In en, this message translates to:
  /// **'This period'**
  String get ledgerThisPeriod;

  /// Heading of the column of this period's debit totals on Home, one line per currency.
  ///
  /// In en, this message translates to:
  /// **'Spent'**
  String get ledgerSpent;

  /// Heading of the column of this period's credit totals on Home, one line per currency.
  ///
  /// In en, this message translates to:
  /// **'Received'**
  String get ledgerReceived;

  /// Home totals section when the ledger has rows but none counts toward this period.
  ///
  /// In en, this message translates to:
  /// **'Nothing counted this period.'**
  String get ledgerTotalsEmpty;

  /// Home totals section when the totals can't be read or computed.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t work out this period’s totals.'**
  String get ledgerTotalsLoadFailed;

  /// TalkBack label of a totals column on Home, for example 'Spent this period: ₹450, $12.99'.
  ///
  /// In en, this message translates to:
  /// **'{label} this period: {amounts}'**
  String ledgerTotalsSemantics(String label, String amounts);

  /// Nav pill label for the Budgets tab.
  ///
  /// In en, this message translates to:
  /// **'Budgets'**
  String get budgetTab;

  /// Title at the top of the Budgets tab.
  ///
  /// In en, this message translates to:
  /// **'Budgets'**
  String get budgetTitle;

  /// Shown on the Budgets tab when there are no active budgets, above the New budget button.
  ///
  /// In en, this message translates to:
  /// **'Give a category a health bar.'**
  String get budgetEmpty;

  /// Button on the Budgets tab that opens the Budget sheet, and the sheet's title.
  ///
  /// In en, this message translates to:
  /// **'New budget'**
  String get budgetNew;

  /// Shown under the disabled New budget button when no unarchived category is free for a budget.
  ///
  /// In en, this message translates to:
  /// **'Every category already has a budget.'**
  String get budgetAllBudgeted;

  /// Shown on the Budgets tab when the budgets can't be read or worked out.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t load your budgets.'**
  String get budgetLoadFailed;

  /// Label above the category choices in the Budget sheet; shown in capitals.
  ///
  /// In en, this message translates to:
  /// **'Category'**
  String get budgetCategory;

  /// Inline error in the Budget sheet when no category is chosen.
  ///
  /// In en, this message translates to:
  /// **'Pick a category.'**
  String get budgetCategoryEmpty;

  /// Label of the budget currency field, and the title of its currency picker.
  ///
  /// In en, this message translates to:
  /// **'Currency'**
  String get budgetCurrency;

  /// TalkBack label of the currency button in the Budget sheet.
  ///
  /// In en, this message translates to:
  /// **'Currency, {code}, {name}'**
  String budgetCurrencySemantics(String code, String name);

  /// Label of the field for the budget's spending limit per period.
  ///
  /// In en, this message translates to:
  /// **'Limit'**
  String get budgetLimit;

  /// Inline error when the budget limit is empty, malformed or zero.
  ///
  /// In en, this message translates to:
  /// **'Enter a limit above 0.'**
  String get budgetLimitInvalid;

  /// Inline error when the budget limit has more decimal places than its currency allows.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{{currency} has no decimal places.} =1{{currency} has 1 decimal place.} other{{currency} has {count} decimal places.}}'**
  String budgetLimitTooManyDecimals(String currency, int count);

  /// Label of the toggle that turns on penalty carry for a budget.
  ///
  /// In en, this message translates to:
  /// **'Carry overspending'**
  String get budgetCarry;

  /// Explanation under the carry toggle: debt at the end of a period lowers the next period's max HP.
  ///
  /// In en, this message translates to:
  /// **'Overspending shrinks next month’s bar.'**
  String get budgetCarryHint;

  /// Button that saves the Budget sheet and creates the budget.
  ///
  /// In en, this message translates to:
  /// **'Create budget'**
  String get budgetSave;

  /// Inline message when creating the budget is refused or fails in storage; the sheet stays open.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t create that budget. Try again.'**
  String get budgetSaveFailed;

  /// Health bar label: HP left, then max HP.
  ///
  /// In en, this message translates to:
  /// **'{hp} / {maxHp}'**
  String budgetHpLabel(String hp, String maxHp);

  /// Health bar label when HP is below zero, with a minus sign.
  ///
  /// In en, this message translates to:
  /// **'−{amount} debt'**
  String budgetDebtLabel(String amount);

  /// Shown under a health bar whose whole limit is taken by debt carried from the period before.
  ///
  /// In en, this message translates to:
  /// **'Carried debt covers this whole month.'**
  String get budgetCarryCoversAll;

  /// Band word TalkBack reads for a health bar; band is healthy, low or debt.
  ///
  /// In en, this message translates to:
  /// **'{band, select, healthy{healthy} low{low} other{in debt}}'**
  String budgetBand(String band);

  /// TalkBack label of a health bar that is not in debt.
  ///
  /// In en, this message translates to:
  /// **'{category} budget, {hp} of {maxHp} left, {percent} percent, {band}'**
  String budgetBarSemantics(
    String category,
    String hp,
    String maxHp,
    int percent,
    String band,
  );

  /// TalkBack label of a health bar whose HP is below zero.
  ///
  /// In en, this message translates to:
  /// **'{category} budget, {amount} in debt'**
  String budgetDebtSemantics(String category, String amount);

  /// Budget card period label: local days left in the period, today included.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 day left} other{{count} days left}}'**
  String budgetDaysLeft(int count);

  /// Budget card period label on the period's last local day.
  ///
  /// In en, this message translates to:
  /// **'Last day'**
  String get budgetLastDay;

  /// TalkBack label of the flame and count on a budget card.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 period survived in a row} other{{count} periods survived in a row}}'**
  String budgetStreakSemantics(int count);

  /// TalkBack label of the carry icon on a budget card whose penalty carry is on.
  ///
  /// In en, this message translates to:
  /// **'Overspending carries into next month'**
  String get budgetCarryOnSemantics;

  /// TalkBack note added to a health bar's label when debt carried from the period before shrinks the bar.
  ///
  /// In en, this message translates to:
  /// **'{amount} carried from last period'**
  String budgetCarriedSemantics(String amount);

  /// Joins a health bar's TalkBack label and an extra note about carried debt.
  ///
  /// In en, this message translates to:
  /// **'{sentence}. {note}'**
  String budgetSemanticsWithNote(String sentence, String note);

  /// Value shown in the Budget sheet's currency field: the ISO code, then the currency name.
  ///
  /// In en, this message translates to:
  /// **'{code}  {name}'**
  String budgetCurrencyValue(String code, String name);

  /// Section label of Home's health card, shown in capitals.
  ///
  /// In en, this message translates to:
  /// **'Overall health'**
  String get budgetOverallTitle;

  /// Overall health figure on Home's health card, a whole percent from 0 to 100.
  ///
  /// In en, this message translates to:
  /// **'{percent}%'**
  String budgetOverallPercent(int percent);

  /// Band label shown next to the overall health figure on Home; band is healthy, low or debt.
  ///
  /// In en, this message translates to:
  /// **'{band, select, healthy{Healthy} low{Low} other{Debt}}'**
  String budgetBandLabel(String band);

  /// TalkBack label of the overall health header on Home and Insights; band is the budgetBand word.
  ///
  /// In en, this message translates to:
  /// **'Overall health, {percent} percent, {band}'**
  String budgetOverallSemantics(int percent, String band);

  /// Budget detail header: the current period's first and last local dates.
  ///
  /// In en, this message translates to:
  /// **'HP · {start} – {end}'**
  String budgetDetailPeriod(String start, String end);

  /// Budget detail hero figure when HP is below zero; amount is unsigned.
  ///
  /// In en, this message translates to:
  /// **'−{amount}'**
  String budgetDetailDebtHp(String amount);

  /// Line under the Budget detail HP figure when HP is 0 or more; days is budgetDaysLeft or budgetLastDay.
  ///
  /// In en, this message translates to:
  /// **'left of {maxHp} · {days}'**
  String budgetDetailSummary(String maxHp, String days);

  /// Line under the Budget detail HP figure when HP is below zero; days is budgetDaysLeft or budgetLastDay.
  ///
  /// In en, this message translates to:
  /// **'in debt · max HP {maxHp} · {days}'**
  String budgetDetailDebtSummary(String maxHp, String days);

  /// Budget detail header: the period streak (consecutive survived periods ending at the latest final one) beside a flame icon.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{No streak yet} =1{1 period survived in a row} other{{count} periods survived in a row}}'**
  String budgetDetailStreak(int count);

  /// Budget detail carry section: debt carried in from the previous period, with its first and last local dates.
  ///
  /// In en, this message translates to:
  /// **'{amount} carried from {start} – {end}.'**
  String budgetCarriedFrom(String amount, String start, String end);

  /// Shown under the carry switch on Budget detail when saving it fails.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t change carry. Try again.'**
  String get budgetCarrySaveFailed;

  /// Section label on Budget detail, shown in capitals.
  ///
  /// In en, this message translates to:
  /// **'Past periods'**
  String get budgetPastPeriods;

  /// Title of a past-period row: its first and last local dates.
  ///
  /// In en, this message translates to:
  /// **'{start} – {end}'**
  String budgetPeriodRange(String start, String end);

  /// Meta line of a past-period row: its limit and net spend.
  ///
  /// In en, this message translates to:
  /// **'Limit {limit} · {spent} spent'**
  String budgetPastPeriodMeta(String limit, String spent);

  /// Shown on Budget detail when the budget has no closed period.
  ///
  /// In en, this message translates to:
  /// **'No past periods yet.'**
  String get budgetPastPeriodsEmpty;

  /// Section label on Budget detail for transactions that need a rate, shown in capitals.
  ///
  /// In en, this message translates to:
  /// **'Not counted yet'**
  String get budgetNotCounted;

  /// Shown on Budget detail when the budget is gone, ended or has no current period.
  ///
  /// In en, this message translates to:
  /// **'This budget isn’t available any more.'**
  String get budgetDetailUnavailable;

  /// Status chip of a past period that was survived.
  ///
  /// In en, this message translates to:
  /// **'Survived'**
  String get budgetStatusSurvived;

  /// Status chip of a past period that closed overspent.
  ///
  /// In en, this message translates to:
  /// **'Debt'**
  String get budgetStatusDebt;

  /// Status chip of a past period that was not a full calendar period, so it can't count as survived.
  ///
  /// In en, this message translates to:
  /// **'Partial'**
  String get budgetStatusPartial;

  /// Status chip of a past period whose 3-day grace window is still open.
  ///
  /// In en, this message translates to:
  /// **'In grace'**
  String get budgetStatusInGrace;

  /// Chip on a transaction row that needs an exchange rate to count toward its category's budget.
  ///
  /// In en, this message translates to:
  /// **'Needs rate'**
  String get budgetNeedsRate;

  /// TalkBack note on a transaction row that needs an exchange rate; currency is the budget's ISO code.
  ///
  /// In en, this message translates to:
  /// **'Needs a rate to count toward your {currency} budget.'**
  String budgetNeedsRateHint(String currency);

  /// Header action on Budget detail that opens the Budget sheet to change the limit, and that sheet's title.
  ///
  /// In en, this message translates to:
  /// **'Edit limit'**
  String get budgetEditLimit;

  /// Save button of the Budget sheet when editing a limit.
  ///
  /// In en, this message translates to:
  /// **'Save limit'**
  String get budgetLimitSave;

  /// Confirmation dialog text before a budget's limit changes.
  ///
  /// In en, this message translates to:
  /// **'Applies from now on. Past months keep their old limit.'**
  String get budgetLimitConfirm;

  /// Confirm button of the limit-change dialog.
  ///
  /// In en, this message translates to:
  /// **'Change limit'**
  String get budgetLimitApply;

  /// Shown above the Save limit button when saving the new limit fails.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t change the limit. Try again.'**
  String get budgetLimitSaveFailed;

  /// Bottom button on Budget detail that starts a fresh bar now, and its dialog's confirm button.
  ///
  /// In en, this message translates to:
  /// **'Reset'**
  String get budgetReset;

  /// Confirmation dialog text before a budget is reset.
  ///
  /// In en, this message translates to:
  /// **'Starts a fresh bar now. Earns no XP and breaks this budget’s streak.'**
  String get budgetResetConfirm;

  /// Bottom button on Budget detail that ends the budget, and its dialog's confirm button.
  ///
  /// In en, this message translates to:
  /// **'End budget'**
  String get budgetEnd;

  /// Confirmation dialog text before a budget is ended.
  ///
  /// In en, this message translates to:
  /// **'Removes the bar. History and XP stay.'**
  String get budgetEndConfirm;

  /// Shown under the Reset and End budget buttons when the action fails.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t save that. Try again.'**
  String get budgetActionFailed;

  /// Section label on the Budgets tab above the ended budgets, shown in capitals.
  ///
  /// In en, this message translates to:
  /// **'Ended budgets'**
  String get budgetEndedTitle;

  /// Line on an ended budget's detail: the last local date of its life.
  ///
  /// In en, this message translates to:
  /// **'Ended {date}'**
  String budgetEndedOn(String date);

  /// The damage number that floats off a health bar when spending lowers its HP, with a minus sign.
  ///
  /// In en, this message translates to:
  /// **'−{amount}'**
  String budgetDamage(String amount);

  /// Progress label at the top of first-run onboarding.
  ///
  /// In en, this message translates to:
  /// **'Step {current} of {total}'**
  String onboardingProgress(int current, int total);

  /// Onboarding button that moves to the next step.
  ///
  /// In en, this message translates to:
  /// **'Next'**
  String get onboardingNext;

  /// Onboarding button that returns to the previous step.
  ///
  /// In en, this message translates to:
  /// **'Back'**
  String get onboardingBack;

  /// Onboarding button on the last step; saves the choices and opens Home.
  ///
  /// In en, this message translates to:
  /// **'Finish'**
  String get onboardingFinish;

  /// Inline error above the onboarding buttons when saving the choices fails.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t finish setup. Try again.'**
  String get onboardingFinishFailed;

  /// Title of the onboarding step that picks the period start day.
  ///
  /// In en, this message translates to:
  /// **'When does your month start?'**
  String get onboardingPeriodTitle;

  /// One-line explanation under the period start day step title.
  ///
  /// In en, this message translates to:
  /// **'Totals and budgets reset on this day.'**
  String get onboardingPeriodBody;

  /// Title of the onboarding step that picks the default currency.
  ///
  /// In en, this message translates to:
  /// **'What currency do you spend in?'**
  String get onboardingCurrencyTitle;

  /// One-line explanation under the default currency step title.
  ///
  /// In en, this message translates to:
  /// **'New entries start in this currency. You can log others too.'**
  String get onboardingCurrencyBody;

  /// Title of the onboarding step that picks the theme.
  ///
  /// In en, this message translates to:
  /// **'Pick a look'**
  String get onboardingThemeTitle;

  /// One-line explanation under the theme step title.
  ///
  /// In en, this message translates to:
  /// **'You can change this later in Settings.'**
  String get onboardingThemeBody;

  /// Debug builds only (Story 3.8): You tab row that opens the notification-access settings. Story 3.10 replaces it with the real SMS capture UI.
  ///
  /// In en, this message translates to:
  /// **'Debug: open SMS capture settings'**
  String get smsDebugOpenCaptureSettings;

  /// Nav pill label for the Inbox tab, where imported SMS wait for review.
  ///
  /// In en, this message translates to:
  /// **'Inbox'**
  String get smsTab;

  /// Title of the Inbox tab, which lists imported SMS transactions waiting for review.
  ///
  /// In en, this message translates to:
  /// **'Inbox'**
  String get smsInboxTitle;

  /// Inbox empty state: no imported SMS is waiting for review.
  ///
  /// In en, this message translates to:
  /// **'All clear.'**
  String get smsInboxEmpty;

  /// Shown on the Inbox tab when its transactions can't be read from storage.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t load your Inbox.'**
  String get smsInboxLoadFailed;

  /// Inbox button that opens the sheet for pasting a bank SMS.
  ///
  /// In en, this message translates to:
  /// **'Paste SMS'**
  String get smsPaste;

  /// Title of the sheet where the user pastes a bank SMS to import it.
  ///
  /// In en, this message translates to:
  /// **'Paste an SMS'**
  String get smsPasteTitle;

  /// Label of the Paste SMS sheet's sender field: the SMS header the message came from.
  ///
  /// In en, this message translates to:
  /// **'Sender (optional)'**
  String get smsPasteSender;

  /// Hint inside the Paste SMS sheet's empty sender field, showing an example SMS header. Keep the example header untranslated.
  ///
  /// In en, this message translates to:
  /// **'e.g. VM-HDFCBK-T'**
  String get smsPasteSenderHint;

  /// Label of the Paste SMS sheet's multiline field holding the SMS text.
  ///
  /// In en, this message translates to:
  /// **'Message'**
  String get smsPasteMessage;

  /// Primary button of the Paste SMS sheet: reads the message and adds it to the Inbox for review.
  ///
  /// In en, this message translates to:
  /// **'Add to Inbox'**
  String get smsPasteSubmit;

  /// Inline error under the Paste SMS message field when it is empty on submit.
  ///
  /// In en, this message translates to:
  /// **'Paste or type the message.'**
  String get smsPasteMessageEmpty;

  /// Shown in the Paste SMS sheet when the pasted text can't be read as a bank transaction. Nothing is saved.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t find a transaction in this message.'**
  String get smsPasteUnreadable;

  /// Shown in the Paste SMS sheet when the same message is already waiting for review.
  ///
  /// In en, this message translates to:
  /// **'Already in your Inbox.'**
  String get smsPasteAlreadyInInbox;

  /// Shown in the Paste SMS sheet when the same message was already imported and reviewed, added or ignored.
  ///
  /// In en, this message translates to:
  /// **'Already imported.'**
  String get smsPasteAlreadyImported;

  /// Shown in the Paste SMS sheet when storage fails while importing.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t save the message. Try again.'**
  String get smsPasteFailed;

  /// Snackbar after a pasted SMS was added to the Inbox for review.
  ///
  /// In en, this message translates to:
  /// **'Added to your Inbox.'**
  String get smsPasteAdded;

  /// Chip on an Inbox review card: this imported SMS transaction is not counted until the user approves it.
  ///
  /// In en, this message translates to:
  /// **'Needs review'**
  String get smsReviewChip;

  /// TalkBack summary of an Inbox review card: the review state, then the row sentence (for example 'spent ₹450 at Swiggy').
  ///
  /// In en, this message translates to:
  /// **'Needs review, {row}'**
  String smsReviewSemantics(String row);

  /// Review card hint: the SMS was read with high confidence.
  ///
  /// In en, this message translates to:
  /// **'Confident match'**
  String get smsReviewConfidenceHigh;

  /// Review card hint: the SMS was read with low confidence, so the user should check the amount, merchant and category.
  ///
  /// In en, this message translates to:
  /// **'Check the details'**
  String get smsReviewConfidenceLow;

  /// Review card button (and swipe action) that accepts the imported transaction, so it counts.
  ///
  /// In en, this message translates to:
  /// **'Approve'**
  String get smsReviewApprove;

  /// Review card button that opens the imported transaction for editing; saving it approves it.
  ///
  /// In en, this message translates to:
  /// **'Edit'**
  String get smsReviewEdit;

  /// Review card button (and swipe action) that ignores the imported transaction: it never counts and is kept under All transactions, Ignored.
  ///
  /// In en, this message translates to:
  /// **'Ignore'**
  String get smsReviewIgnore;

  /// Snackbar after a review card was ignored; it offers Undo.
  ///
  /// In en, this message translates to:
  /// **'Ignored.'**
  String get smsReviewIgnored;

  /// Snackbar when approving a review card fails in storage.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t approve that. Try again.'**
  String get smsReviewApproveFailed;

  /// Snackbar when ignoring a review card fails in storage.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t ignore that. Try again.'**
  String get smsReviewIgnoreFailed;

  /// TalkBack hint of a review card's category chip, which reads the category name as its label and opens the category picker.
  ///
  /// In en, this message translates to:
  /// **'Change category'**
  String get smsReviewCategoryHint;

  /// Title of the category picker sheet opened from a review card's category chip.
  ///
  /// In en, this message translates to:
  /// **'Change category'**
  String get smsReviewCategoryTitle;

  /// Category picker group label: categories that have an active budget, listed first.
  ///
  /// In en, this message translates to:
  /// **'With a budget'**
  String get smsReviewCategoryBudgeted;

  /// Category picker group label: categories with no active budget, listed after the budgeted ones.
  ///
  /// In en, this message translates to:
  /// **'Other categories'**
  String get smsReviewCategoryOthers;

  /// Shown in the category picker sheet when the categories or budgets can't be read.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t load your categories.'**
  String get smsReviewCategoryLoadFailed;

  /// Snackbar when changing a review card's category fails in storage; nothing changed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t change the category. Try again.'**
  String get smsReviewCategoryFailed;

  /// Label above the original SMS text in the transaction sheet of an imported transaction.
  ///
  /// In en, this message translates to:
  /// **'Original SMS'**
  String get smsRawLabel;

  /// Snackbar after deleting an imported SMS transaction: it is kept as ignored so the same SMS is never imported again. No Undo.
  ///
  /// In en, this message translates to:
  /// **'Ignored. It won\'t come back.'**
  String get smsDeletedImported;

  /// Home card when imported SMS wait in the Inbox for review.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 message needs a look.} other{{count} messages need a look.}}'**
  String smsReviewPrompt(int count);

  /// Link text on Home's review card that opens the Inbox tab.
  ///
  /// In en, this message translates to:
  /// **'Review ›'**
  String get smsReviewPromptAction;

  /// TalkBack label of Home's review card, read as one button: the prompt, then the action.
  ///
  /// In en, this message translates to:
  /// **'{prompt} Review'**
  String smsReviewPromptSemantics(String prompt);

  /// You tab row and screen title for the list of SMS senders BudgetMane reads bank messages from.
  ///
  /// In en, this message translates to:
  /// **'Senders'**
  String get smsSendersTitle;

  /// Row on the Senders screen that opens the Add sender sheet.
  ///
  /// In en, this message translates to:
  /// **'Add sender'**
  String get smsSendersAdd;

  /// Senders screen group header: sender IDs that came with BudgetMane's bank list.
  ///
  /// In en, this message translates to:
  /// **'Bank senders'**
  String get smsSendersSeededGroup;

  /// Senders screen group header: sender IDs the user added.
  ///
  /// In en, this message translates to:
  /// **'Added by you'**
  String get smsSendersUserGroup;

  /// Senders screen when no sender is active.
  ///
  /// In en, this message translates to:
  /// **'No senders yet. Add one, or paste a message from your Inbox.'**
  String get smsSendersEmpty;

  /// Senders screen when the sender list can't be read from storage.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t load your senders.'**
  String get smsSendersLoadFailed;

  /// TalkBack label of a Senders row with a known bank: the sender ID, then the bank's name.
  ///
  /// In en, this message translates to:
  /// **'{key}, {bank}'**
  String smsSenderRowSemantics(String key, String bank);

  /// TalkBack label of the remove button on a Senders row.
  ///
  /// In en, this message translates to:
  /// **'Remove {key}'**
  String smsSenderRemoveSemantics(String key);

  /// Dialog asking the user to confirm removing a sender; imported transactions are not changed.
  ///
  /// In en, this message translates to:
  /// **'Stop reading messages from {key}? Messages already imported stay as they are.'**
  String smsSenderRemoveConfirm(String key);

  /// Confirm button of the remove sender dialog.
  ///
  /// In en, this message translates to:
  /// **'Remove'**
  String get smsSenderRemove;

  /// Snackbar when removing a sender fails in storage.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t remove that sender. Try again.'**
  String get smsSenderRemoveFailed;

  /// Title of the Add sender sheet.
  ///
  /// In en, this message translates to:
  /// **'Add a sender'**
  String get smsSenderAddTitle;

  /// Label of the Add sender sheet's field: the ID bank messages come from.
  ///
  /// In en, this message translates to:
  /// **'Sender ID'**
  String get smsSenderAddField;

  /// Hint in the Add sender sheet's field: an example SMS sender ID. Keep the ID itself as is.
  ///
  /// In en, this message translates to:
  /// **'e.g. VM-HDFCBK-T'**
  String get smsSenderAddHint;

  /// Button that adds the typed sender.
  ///
  /// In en, this message translates to:
  /// **'Add'**
  String get smsSenderAddSubmit;

  /// Inline error in the Add sender sheet when the text is not a valid sender ID (for example a phone number).
  ///
  /// In en, this message translates to:
  /// **'That isn\'t a bank sender ID. Use the letters your bank\'s messages come from, like HDFCBK.'**
  String get smsSenderAddInvalid;

  /// Inline message in the Add sender sheet when the sender is already active.
  ///
  /// In en, this message translates to:
  /// **'{key} is already added.'**
  String smsSenderAddAlready(String key);

  /// Inline error in the Add sender sheet when saving fails in storage.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t add that sender. Try again.'**
  String get smsSenderAddFailed;

  /// Snackbar after a sender was added or re-enabled: only new messages are captured, older ones can be pasted.
  ///
  /// In en, this message translates to:
  /// **'New messages from {key} will be captured from now on. Older ones can be pasted from your Inbox.'**
  String smsSenderAdded(String key);

  /// Snackbar after captured bank SMS were imported: how many were added to the ledger and how many wait in the Inbox for review.
  ///
  /// In en, this message translates to:
  /// **'{added, plural, other{{added} added}} · {toReview, plural, other{{toReview} to review}}'**
  String smsImportAddedAndReview(int added, int toReview);

  /// Snackbar after captured bank SMS were imported and all were added to the ledger.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, other{{count} added}}'**
  String smsImportAdded(int count);

  /// Snackbar after captured bank SMS were imported and all wait in the Inbox for review.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, other{{count} to review}}'**
  String smsImportToReview(int count);

  /// TalkBack sentence read once for the import result snackbar: how many captured bank SMS were added and how many wait for review. At least one count is above zero.
  ///
  /// In en, this message translates to:
  /// **'{added, plural, =0{{toReview, plural, =1{1 transaction waiting for review.} other{{toReview} transactions waiting for review.}}} =1{{toReview, plural, =0{1 transaction added.} =1{1 transaction added and 1 waiting for review.} other{1 transaction added and {toReview} waiting for review.}}} other{{toReview, plural, =0{{added} transactions added.} =1{{added} transactions added and 1 waiting for review.} other{{added} transactions added and {toReview} waiting for review.}}}}'**
  String smsImportResultSemantics(int added, int toReview);

  /// Snackbar after pull-to-refresh on Home or the Inbox found no new bank SMS to import.
  ///
  /// In en, this message translates to:
  /// **'Nothing new'**
  String get smsImportNothingNew;

  /// One-time snackbar when captured bank SMS were dropped because the app stayed closed too long; the user can paste them from the Inbox.
  ///
  /// In en, this message translates to:
  /// **'Some messages were missed while BudgetMane was closed for a long time. Paste them from your Inbox.'**
  String get smsImportDropped;

  /// Snackbar as Home opens after onboarding, when SMS capture is on and no bank SMS were waiting to import.
  ///
  /// In en, this message translates to:
  /// **'New bank SMS will land here as they arrive.'**
  String get smsImportReady;

  /// Title of the SMS onboarding step.
  ///
  /// In en, this message translates to:
  /// **'Bank SMS'**
  String get smsOnboardingTitle;

  /// The one short paragraph explaining SMS capture on the SMS onboarding step.
  ///
  /// In en, this message translates to:
  /// **'BudgetMane reads only bank SMS notifications from known bank senders, to add your spending for you. Nothing leaves your phone.'**
  String get smsOnboardingBody;

  /// On the SMS onboarding step: explains that pasting an SMS is the alternative to SMS capture.
  ///
  /// In en, this message translates to:
  /// **'Rather not? You can paste a bank SMS from your Inbox any time.'**
  String get smsOnboardingPaste;

  /// Button that turns on SMS capture and opens Android's notification-access settings.
  ///
  /// In en, this message translates to:
  /// **'Turn on SMS capture'**
  String get smsCaptureTurnOn;

  /// Status line on the SMS onboarding step once notification access is granted.
  ///
  /// In en, this message translates to:
  /// **'SMS capture is on'**
  String get smsCaptureIsOn;

  /// SMS capture card text when notification access is not enabled.
  ///
  /// In en, this message translates to:
  /// **'SMS capture is off.'**
  String get smsCaptureIsOff;

  /// SMS capture card text on a build without SMS capture; the user can still paste an SMS.
  ///
  /// In en, this message translates to:
  /// **'This build imports by paste only.'**
  String get smsCapturePasteOnly;

  /// One sentence explaining that SMS capture is unavailable on a low-memory phone running Android 10 or older.
  ///
  /// In en, this message translates to:
  /// **'This phone can\'t run SMS capture, so paste your bank SMS instead.'**
  String get smsCaptureLowRam;

  /// One sentence explaining that SMS capture is unavailable because the phone has no default SMS app.
  ///
  /// In en, this message translates to:
  /// **'This phone has no default SMS app, so SMS capture can\'t run; paste your bank SMS instead.'**
  String get smsCaptureNoSmsApp;

  /// Switch label: add confidently parsed bank SMS without review.
  ///
  /// In en, this message translates to:
  /// **'Auto-add confident matches'**
  String get smsAutoAdd;

  /// Hint under the auto-add switch.
  ///
  /// In en, this message translates to:
  /// **'Other matches wait in your Inbox for review.'**
  String get smsAutoAddHint;

  /// Settings group header for the SMS settings.
  ///
  /// In en, this message translates to:
  /// **'SMS'**
  String get smsSettingsGroup;

  /// Settings switch label that turns importing captured bank SMS on or off.
  ///
  /// In en, this message translates to:
  /// **'SMS capture'**
  String get smsSettingsCapture;

  /// Hint under the SMS capture switch explaining how to revoke notification access.
  ///
  /// In en, this message translates to:
  /// **'To fully stop it, turn off BudgetMane\'s notification access in Android Settings.'**
  String get smsSettingsRevokeHint;

  /// Heading of the steps for allowing restricted settings on Android 13 and newer.
  ///
  /// In en, this message translates to:
  /// **'If Android said this setting is restricted'**
  String get smsRestrictedTitle;

  /// First restricted-settings step.
  ///
  /// In en, this message translates to:
  /// **'1. Open app settings for BudgetMane.'**
  String get smsRestrictedStep1;

  /// Second restricted-settings step. "Allow restricted settings" is Android's menu item name.
  ///
  /// In en, this message translates to:
  /// **'2. Open the ⋮ menu and tap \"Allow restricted settings\".'**
  String get smsRestrictedStep2;

  /// Third restricted-settings step.
  ///
  /// In en, this message translates to:
  /// **'3. Come back and turn on SMS capture.'**
  String get smsRestrictedStep3;

  /// Button that opens BudgetMane's Android app info page.
  ///
  /// In en, this message translates to:
  /// **'Open app settings'**
  String get smsRestrictedOpenAppSettings;

  /// XP progress under the bar on Home's XP header: XP earned into the current level, then XP needed for the next level.
  ///
  /// In en, this message translates to:
  /// **'{into} / {next} XP'**
  String gameXpProgress(int into, int next);

  /// TalkBack label of Home's XP header: the level, then XP earned into it of the XP needed to reach the next level.
  ///
  /// In en, this message translates to:
  /// **'Level {level}, {into} of {next} XP to level {nextLevel}'**
  String gameXpSemantics(int level, int into, int next, int nextLevel);

  /// TalkBack clause for the logging streak on Home's XP header: consecutive days with a logged transaction.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1-day logging streak} other{{count}-day logging streak}}'**
  String gameLogStreakSemantics(int count);

  /// Joins the XP header's TalkBack label and its logging streak clause.
  ///
  /// In en, this message translates to:
  /// **'{xp}, {streak}'**
  String gameXpSemanticsWithStreak(String xp, String streak);

  /// Name of the first-log award.
  ///
  /// In en, this message translates to:
  /// **'First log'**
  String get gameAwardFirstLogTitle;

  /// Unlock condition of the first-log award, shown under its name.
  ///
  /// In en, this message translates to:
  /// **'Logged your first transaction'**
  String get gameAwardFirstLogCondition;

  /// Name of the first-budget award.
  ///
  /// In en, this message translates to:
  /// **'First budget'**
  String get gameAwardFirstBudgetTitle;

  /// Unlock condition of the first-budget award, shown under its name.
  ///
  /// In en, this message translates to:
  /// **'Created your first budget'**
  String get gameAwardFirstBudgetCondition;

  /// Name of the first-sms award.
  ///
  /// In en, this message translates to:
  /// **'First import'**
  String get gameAwardFirstSmsTitle;

  /// Unlock condition of the first-sms award, shown under its name.
  ///
  /// In en, this message translates to:
  /// **'Imported a transaction from a bank SMS'**
  String get gameAwardFirstSmsCondition;

  /// Name of a log-streak award: the number of consecutive days with a logged transaction it needs.
  ///
  /// In en, this message translates to:
  /// **'{count}-day streak'**
  String gameAwardLogStreakTitle(int count);

  /// Unlock condition of a log-streak award, shown under its name.
  ///
  /// In en, this message translates to:
  /// **'Logged something {count} days in a row'**
  String gameAwardLogStreakCondition(int count);

  /// Name of the survivor award.
  ///
  /// In en, this message translates to:
  /// **'Survivor'**
  String get gameAwardSurvivorTitle;

  /// Unlock condition of the survivor award, shown under its name.
  ///
  /// In en, this message translates to:
  /// **'Survived a full budget period'**
  String get gameAwardSurvivorCondition;

  /// Name of a period-streak award: the number of consecutive survived periods it needs.
  ///
  /// In en, this message translates to:
  /// **'{count}-period streak'**
  String gameAwardPeriodStreakTitle(int count);

  /// Unlock condition of a period-streak award, shown under its name.
  ///
  /// In en, this message translates to:
  /// **'One budget survived {count} periods in a row'**
  String gameAwardPeriodStreakCondition(int count);

  /// Name of the untouched award.
  ///
  /// In en, this message translates to:
  /// **'Untouched'**
  String get gameAwardUntouchedTitle;

  /// Unlock condition of the untouched award, shown under its name.
  ///
  /// In en, this message translates to:
  /// **'Survived a period with at least half its HP left'**
  String get gameAwardUntouchedCondition;

  /// Name of the comeback award.
  ///
  /// In en, this message translates to:
  /// **'Comeback'**
  String get gameAwardComebackTitle;

  /// Unlock condition of the comeback award, shown under its name.
  ///
  /// In en, this message translates to:
  /// **'Survived a period right after one that ended in debt'**
  String get gameAwardComebackCondition;

  /// Name of the full-house award.
  ///
  /// In en, this message translates to:
  /// **'Full house'**
  String get gameAwardFullHouseTitle;

  /// Unlock condition of the full-house award, shown under its name.
  ///
  /// In en, this message translates to:
  /// **'3 or more budgets all survived the same period'**
  String get gameAwardFullHouseCondition;

  /// Name of a level award: the level it needs.
  ///
  /// In en, this message translates to:
  /// **'Level {level}'**
  String gameAwardLevelTitle(int level);

  /// Unlock condition of a level award, shown under its name.
  ///
  /// In en, this message translates to:
  /// **'Reached level {level}'**
  String gameAwardLevelCondition(int level);

  /// Heading over the award name on the award celebration.
  ///
  /// In en, this message translates to:
  /// **'Award unlocked'**
  String get gameAwardUnlocked;

  /// TalkBack announcement when an award celebration shows.
  ///
  /// In en, this message translates to:
  /// **'Award unlocked: {name}'**
  String gameAwardUnlockedSemantics(String name);

  /// Heading of the celebration that shows several new awards at once; also its TalkBack announcement.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 award unlocked} other{{count} awards unlocked}}'**
  String gameAwardsUnlockedSummary(int count);

  /// Button that closes the award celebration.
  ///
  /// In en, this message translates to:
  /// **'Nice'**
  String get gameAwardDismiss;

  /// TalkBack label of a medal for an award not yet unlocked.
  ///
  /// In en, this message translates to:
  /// **'{name}, locked'**
  String gameAwardLockedSemantics(String name);

  /// The total XP earned, in the You tab's Progress section.
  ///
  /// In en, this message translates to:
  /// **'{total} XP total'**
  String gameTotalXp(int total);

  /// TalkBack label of the You tab's Progress section: the XP header sentence, then the total XP.
  ///
  /// In en, this message translates to:
  /// **'{xp}, {total} XP total'**
  String gameYouProgressSemantics(String xp, int total);

  /// Title of the Awards screen and heading of the awards preview on the You tab.
  ///
  /// In en, this message translates to:
  /// **'Awards'**
  String get gameAwardsTitle;

  /// How many awards are unlocked, in the awards preview on the You tab.
  ///
  /// In en, this message translates to:
  /// **'{unlocked} of {total} unlocked'**
  String gameAwardsCount(int unlocked, int total);

  /// TalkBack clause: how many awards unlocked since the Awards screen last opened.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 new} other{{count} new}}'**
  String gameAwardsNewCount(int count);

  /// TalkBack label of the copper dot that marks an award unlocked since the Awards screen last opened.
  ///
  /// In en, this message translates to:
  /// **'new'**
  String get gameAwardNew;

  /// When an award unlocked, under its title on the Awards screen.
  ///
  /// In en, this message translates to:
  /// **'Unlocked {date}'**
  String gameAwardUnlockedOn(String date);

  /// TalkBack label of the awards preview card on the You tab, which opens the Awards screen.
  ///
  /// In en, this message translates to:
  /// **'Awards, {unlocked} of {total} unlocked'**
  String gameAwardsPreviewSemantics(int unlocked, int total);

  /// TalkBack label of the awards preview card when some awards are new: the preview label, then the new count.
  ///
  /// In en, this message translates to:
  /// **'{preview}, {newCount}'**
  String gameAwardsPreviewNewSemantics(String preview, String newCount);

  /// TalkBack label of an award on the Awards screen that unlocked since the screen last opened.
  ///
  /// In en, this message translates to:
  /// **'{tile}, new'**
  String gameAwardTileNewSemantics(String tile);

  /// TalkBack label of an unlocked award on the Awards screen.
  ///
  /// In en, this message translates to:
  /// **'{title}, unlocked {date}'**
  String gameAwardTileUnlockedSemantics(String title, String date);

  /// TalkBack label of an award not yet unlocked on the Awards screen: its title, then how to unlock it.
  ///
  /// In en, this message translates to:
  /// **'{title}, locked, {condition}'**
  String gameAwardTileLockedSemantics(String title, String condition);

  /// Label of the Insights tab in the nav pill.
  ///
  /// In en, this message translates to:
  /// **'Insights'**
  String get insightsTab;

  /// Title at the top of the Insights tab.
  ///
  /// In en, this message translates to:
  /// **'Insights'**
  String get insightsTitle;

  /// Range switch option on Insights: the current week, Monday to Sunday.
  ///
  /// In en, this message translates to:
  /// **'Week'**
  String get insightsWeek;

  /// Range switch option on Insights: the current budget period, which starts on the user's period start day.
  ///
  /// In en, this message translates to:
  /// **'Month'**
  String get insightsMonth;

  /// Range switch option on Insights: the current calendar year.
  ///
  /// In en, this message translates to:
  /// **'Year'**
  String get insightsYear;

  /// Subtitle on Insights: the first and last local dates of the selected range.
  ///
  /// In en, this message translates to:
  /// **'{start} – {end}'**
  String insightsRange(String start, String end);

  /// Heading of the debit totals on Insights, one line per currency.
  ///
  /// In en, this message translates to:
  /// **'Spent'**
  String get insightsSpent;

  /// Heading of the credit totals on Insights, one line per currency.
  ///
  /// In en, this message translates to:
  /// **'Received'**
  String get insightsReceived;

  /// TalkBack label of a totals section on Insights, for example 'Spent: ₹450, $12.99'.
  ///
  /// In en, this message translates to:
  /// **'{label}: {amounts}'**
  String insightsTotalsSemantics(String label, String amounts);

  /// Shown on Insights when nothing is counted in the selected range.
  ///
  /// In en, this message translates to:
  /// **'Nothing logged yet. Add one, or let your bank SMS land here.'**
  String get insightsEmpty;

  /// Shown on Insights instead of the totals when the ledger could not be read.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t work out these totals.'**
  String get insightsLoadFailed;

  /// Heading of a category breakdown chart of debits on Insights.
  ///
  /// In en, this message translates to:
  /// **'Spent by category'**
  String get insightsChartSpent;

  /// Heading of a category breakdown chart of credits on Insights.
  ///
  /// In en, this message translates to:
  /// **'Received by category'**
  String get insightsChartReceived;

  /// A chart heading on Insights with its ISO currency code appended, used only when one direction has amounts in more than one currency.
  ///
  /// In en, this message translates to:
  /// **'{heading} · {currency}'**
  String insightsChartCurrency(String heading, String currency);

  /// One-line summary above a debit category chart on Insights: the category with the largest total in the selected range (week, month = the budget period, or year) and that total.
  ///
  /// In en, this message translates to:
  /// **'{category} is your biggest spend {range, select, week{this week} month{this month} year{this year} other{this period}}, {amount}'**
  String insightsSummarySpent(String category, String range, String amount);

  /// One-line summary above a credit category chart on Insights: the category with the largest total in the selected range (week, month = the budget period, or year) and that total.
  ///
  /// In en, this message translates to:
  /// **'{category} is your biggest income {range, select, week{this week} month{this month} year{this year} other{this period}}, {amount}'**
  String insightsSummaryReceived(String category, String range, String amount);

  /// TalkBack label of one bar in an Insights category chart: the category name and its total. Tapping it opens that category's transactions.
  ///
  /// In en, this message translates to:
  /// **'{category}, {amount}'**
  String insightsBarSemantics(String category, String amount);

  /// Line under the category title on All transactions opened from an Insights chart bar: the range's dates, the direction (Spent or Received) and the ISO currency code the list is limited to.
  ///
  /// In en, this message translates to:
  /// **'{dates} · {direction} · {currency}'**
  String insightsDrillDownLabel(
    String dates,
    String direction,
    String currency,
  );

  /// Title of the About screen.
  ///
  /// In en, this message translates to:
  /// **'About'**
  String get aboutTitle;

  /// You tab link that opens the About screen.
  ///
  /// In en, this message translates to:
  /// **'About'**
  String get aboutYouLink;

  /// About row label for the app version and build number.
  ///
  /// In en, this message translates to:
  /// **'Version'**
  String get aboutVersion;

  /// About version row value: the version name and the build number.
  ///
  /// In en, this message translates to:
  /// **'{version} (build {build})'**
  String aboutVersionValue(String version, int build);

  /// About version row value while the version is loading or could not be read.
  ///
  /// In en, this message translates to:
  /// **'—'**
  String get aboutVersionUnknown;

  /// About row that opens the app's license text.
  ///
  /// In en, this message translates to:
  /// **'License'**
  String get aboutLicense;

  /// About license row value: the app's license, the GNU GPL version 3.
  ///
  /// In en, this message translates to:
  /// **'GPLv3'**
  String get aboutLicenseValue;

  /// Title of the screen showing the full GNU General Public License v3 text.
  ///
  /// In en, this message translates to:
  /// **'GNU GPLv3'**
  String get aboutLicenseTitle;

  /// About row that opens the licenses of the bundled libraries.
  ///
  /// In en, this message translates to:
  /// **'Third-party licenses'**
  String get aboutThirdPartyLicenses;

  /// Header of the About credits group.
  ///
  /// In en, this message translates to:
  /// **'Credits'**
  String get aboutCreditsGroup;

  /// About credit line for the badge artwork reused from GymMane.
  ///
  /// In en, this message translates to:
  /// **'Badge art from and based on GymMane art by InlitX, CC BY-SA 4.0'**
  String get aboutCreditGymManeArt;

  /// About credit line for the code ported from GymMane.
  ///
  /// In en, this message translates to:
  /// **'Code ported from GymMane, GPLv3'**
  String get aboutCreditGymManeCode;

  /// About credit line for the code ported from Kharcha.
  ///
  /// In en, this message translates to:
  /// **'Categories, SMS parser and senders from Kharcha, MIT'**
  String get aboutCreditKharcha;

  /// About credit line for the bundled Nunito font.
  ///
  /// In en, this message translates to:
  /// **'Nunito font by the Nunito Project Authors, SIL OFL 1.1'**
  String get aboutCreditNunito;

  /// About credit line for the Phosphor icon set.
  ///
  /// In en, this message translates to:
  /// **'Phosphor Icons, MIT'**
  String get aboutCreditPhosphor;

  /// Title of the Backup screen.
  ///
  /// In en, this message translates to:
  /// **'Backup'**
  String get backupTitle;

  /// You tab row that opens the Backup screen.
  ///
  /// In en, this message translates to:
  /// **'Backup'**
  String get backupYouLink;

  /// Always-visible notice on the Backup screen, above Export.
  ///
  /// In en, this message translates to:
  /// **'Backups aren\'t encrypted. Anyone with the file can read your spending.'**
  String get backupNotice;

  /// Backup screen row that exports all data to one zip file.
  ///
  /// In en, this message translates to:
  /// **'Export a backup'**
  String get backupExport;

  /// Title of the sheet that asks where the backup goes.
  ///
  /// In en, this message translates to:
  /// **'Export to'**
  String get backupExportChoiceTitle;

  /// Export sheet option that opens the Android share sheet.
  ///
  /// In en, this message translates to:
  /// **'Share'**
  String get backupShare;

  /// Export sheet option that opens the system save dialog.
  ///
  /// In en, this message translates to:
  /// **'Save to device'**
  String get backupSave;

  /// Snackbar after a backup was shared or saved.
  ///
  /// In en, this message translates to:
  /// **'Exported {fileName}'**
  String backupExported(String fileName);

  /// Snackbar when writing or delivering the backup failed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t export the backup. Try again.'**
  String get backupExportFailed;

  /// Backup screen row that picks a backup zip to restore.
  ///
  /// In en, this message translates to:
  /// **'Restore a backup'**
  String get backupRestore;

  /// Title of onboarding's first step, which offers restoring a backup before setup.
  ///
  /// In en, this message translates to:
  /// **'Welcome to BudgetMane'**
  String get backupOnboardingTitle;

  /// Body of onboarding's first step: Next starts setup, the row below restores a backup.
  ///
  /// In en, this message translates to:
  /// **'Set up a few basics, or restore a backup to pick up where you left off.'**
  String get backupOnboardingBody;

  /// Title of the blocking dialog shown before a restore replaces all data.
  ///
  /// In en, this message translates to:
  /// **'Restore this backup'**
  String get backupRestoreConfirmTitle;

  /// First paragraph of the restore confirmation: restore is replace-all, never a merge.
  ///
  /// In en, this message translates to:
  /// **'Restoring replaces everything on this phone.'**
  String get backupRestoreConfirmBody;

  /// Second paragraph of the restore confirmation, about SMS imported after the backup.
  ///
  /// In en, this message translates to:
  /// **'SMS imported after this backup was made won\'t come back. You can paste them again.'**
  String get backupRestoreConfirmSms;

  /// Restore confirmation button that starts the restore.
  ///
  /// In en, this message translates to:
  /// **'Restore'**
  String get backupRestoreConfirm;

  /// Restore confirmation button that closes the dialog without changing anything.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get backupRestoreCancel;

  /// Full-screen message while a backup is being restored.
  ///
  /// In en, this message translates to:
  /// **'Restoring…'**
  String get backupRestoring;

  /// Snackbar on Home after a backup was restored.
  ///
  /// In en, this message translates to:
  /// **'Backup restored'**
  String get backupRestored;

  /// Snackbar when the picked backup comes from a newer schema; nothing changed.
  ///
  /// In en, this message translates to:
  /// **'This backup is from a newer BudgetMane. Update the app first.'**
  String get backupRestoreNewer;

  /// Snackbar when the picked file is not a readable BudgetMane backup; nothing changed.
  ///
  /// In en, this message translates to:
  /// **'This file isn\'t a BudgetMane backup.'**
  String get backupRestoreInvalid;

  /// Snackbar when the restore failed and was rolled back.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t restore the backup. Nothing was changed.'**
  String get backupRestoreFailed;

  /// Full-screen message when the pre-restore data could not be put back until the app restarts.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t finish restoring. Close and reopen BudgetMane to get your data back.'**
  String get backupRestoreRestart;

  /// Snackbar on Home when the backup was restored but a final step failed.
  ///
  /// In en, this message translates to:
  /// **'Backup restored, but something went wrong. Restart BudgetMane if anything looks off.'**
  String get backupRestoreFinishFailed;

  /// Snackbar on the first screen after startup recovery put back the data of an interrupted restore.
  ///
  /// In en, this message translates to:
  /// **'The last restore didn\'t finish. Your data is as it was before it started.'**
  String get backupRestoreInterrupted;

  /// Backup screen line under the notice: the local date the last backup was exported.
  ///
  /// In en, this message translates to:
  /// **'Last backup: {date}'**
  String backupLastAt(String date);

  /// Backup screen line under the notice before the first backup is exported.
  ///
  /// In en, this message translates to:
  /// **'No backup yet'**
  String get backupLastNever;

  /// Home card reminding the user to back up: how many whole days ago the last backup was exported.
  ///
  /// In en, this message translates to:
  /// **'{days, plural, =1{Last backup was 1 day ago.} other{Last backup was {days} days ago.}}'**
  String backupNudgeDaysAgo(int days);

  /// Home card reminding the user to back up, before the first backup.
  ///
  /// In en, this message translates to:
  /// **'You haven\'t backed up yet.'**
  String get backupNudgeNever;

  /// Button on Home's backup reminder that exports a backup (Share or Save to device).
  ///
  /// In en, this message translates to:
  /// **'Back up'**
  String get backupNudgeBackUp;

  /// Button on Home's backup reminder that hides it for 3 days.
  ///
  /// In en, this message translates to:
  /// **'Later'**
  String get backupNudgeLater;

  /// You tab link and title of the screen listing the categories remembered per merchant.
  ///
  /// In en, this message translates to:
  /// **'Merchant rules'**
  String get merchantRulesTitle;

  /// Explanation at the top of the Merchant rules screen.
  ///
  /// In en, this message translates to:
  /// **'When you change a review card\'s category, BudgetMane remembers it for that merchant\'s next messages.'**
  String get merchantRulesIntro;

  /// Merchant rules screen with no rules.
  ///
  /// In en, this message translates to:
  /// **'No merchant rules yet.'**
  String get merchantRulesEmpty;

  /// Merchant rules screen when the rules can't be read.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t load your merchant rules.'**
  String get merchantRulesLoadFailed;

  /// TalkBack label of one merchant rule: the merchant, then the category its messages land in.
  ///
  /// In en, this message translates to:
  /// **'{merchant}, {category}'**
  String merchantRuleRowSemantics(String merchant, String category);

  /// TalkBack label of a merchant rule's Remove button.
  ///
  /// In en, this message translates to:
  /// **'Remove the rule for {merchant}'**
  String merchantRuleRemoveSemantics(String merchant);

  /// Dialog asking the user to confirm removing a merchant rule; existing transactions are not changed.
  ///
  /// In en, this message translates to:
  /// **'Stop putting {merchant} in {category}? Transactions already imported keep their category.'**
  String merchantRuleRemoveConfirm(String merchant, String category);

  /// Confirm button of the remove merchant rule dialog.
  ///
  /// In en, this message translates to:
  /// **'Remove'**
  String get merchantRuleRemove;

  /// Snackbar when removing a merchant rule fails in storage.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t remove that rule. Try again.'**
  String get merchantRuleRemoveFailed;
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
