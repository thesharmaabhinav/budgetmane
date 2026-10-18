import '../../errors/model/invalid_currency_error.dart';
import '../../errors/model/invalid_period_start_day_error.dart';
import '../../money/model/iso4217.dart';
import 'theme_choice.dart';

export 'theme_choice.dart';

/// Marks a nullable [AppSettings.copyWith] argument that was not passed.
const Object _unset = Object();

/// Every user setting, as one value object (the spine's Settings row).
///
/// Each field has a default and a JSON codec ([toJson] and
/// [AppSettings.fromJson]). Storage keys are the field names. A new setting
/// means a new field here.
final class AppSettings {
  /// Throws [InvalidPeriodStartDayError] when [periodStartDay] is outside
  /// 1–31 and [InvalidCurrencyError] when [defaultCurrency] is not an
  /// ISO-4217 code.
  AppSettings({
    this.periodStartDay = defaultPeriodStartDay,
    this.defaultCurrency = defaultCurrencyCode,
    this.autoAdd = true,
    this.readSms = false,
    this.lastScanAt,
    this.rescanAfterRestore = false,
    this.smsPermissionAsked = false,
    this.smsRationaleSeen = false,
    this.onboardingDone = false,
    this.theme = ThemeChoice.system,
    this.swipeHintSeen = false,
    this.awardsShelfOpenedAt,
  }) {
    if (!isValidPeriodStartDay(periodStartDay)) {
      throw InvalidPeriodStartDayError(periodStartDay);
    }
    if (!Iso4217.isValid(defaultCurrency)) {
      throw InvalidCurrencyError(defaultCurrency);
    }
  }

  /// Decodes [json], keyed by field name. A missing, mistyped or invalid
  /// value takes that field's default; the other fields still load.
  factory AppSettings.fromJson(Map<String, Object?> json) {
    final defaults = AppSettings();
    bool flag(String key, bool fallback) => switch (json[key]) {
      final bool value => value,
      _ => fallback,
    };
    int? epochMs(String key) => switch (json[key]) {
      final int value => value,
      _ => null,
    };
    return AppSettings(
      periodStartDay: switch (json[_kPeriodStartDay]) {
        final int day when isValidPeriodStartDay(day) => day,
        _ => defaults.periodStartDay,
      },
      defaultCurrency: switch (json[_kDefaultCurrency]) {
        final String code when Iso4217.isValid(code) => code,
        _ => defaults.defaultCurrency,
      },
      autoAdd: flag(_kAutoAdd, defaults.autoAdd),
      readSms: flag(_kReadSms, defaults.readSms),
      lastScanAt: epochMs(_kLastScanAt),
      rescanAfterRestore: flag(
        _kRescanAfterRestore,
        defaults.rescanAfterRestore,
      ),
      smsPermissionAsked: flag(
        _kSmsPermissionAsked,
        defaults.smsPermissionAsked,
      ),
      smsRationaleSeen: flag(_kSmsRationaleSeen, defaults.smsRationaleSeen),
      onboardingDone: flag(_kOnboardingDone, defaults.onboardingDone),
      theme: switch (json[_kTheme]) {
        final String name =>
          ThemeChoice.values.asNameMap()[name] ?? defaults.theme,
        _ => defaults.theme,
      },
      swipeHintSeen: flag(_kSwipeHintSeen, defaults.swipeHintSeen),
      awardsShelfOpenedAt: epochMs(_kAwardsShelfOpenedAt),
    );
  }

  static const int defaultPeriodStartDay = 1;
  static const String defaultCurrencyCode = 'INR';

  static const String _kPeriodStartDay = 'periodStartDay';
  static const String _kDefaultCurrency = 'defaultCurrency';
  static const String _kAutoAdd = 'autoAdd';
  static const String _kReadSms = 'readSms';
  static const String _kLastScanAt = 'lastScanAt';
  static const String _kRescanAfterRestore = 'rescanAfterRestore';
  static const String _kSmsPermissionAsked = 'smsPermissionAsked';
  static const String _kSmsRationaleSeen = 'smsRationaleSeen';
  static const String _kOnboardingDone = 'onboardingDone';
  static const String _kTheme = 'theme';
  static const String _kSwipeHintSeen = 'swipeHintSeen';
  static const String _kAwardsShelfOpenedAt = 'awardsShelfOpenedAt';

  /// Whether [day] is a valid [periodStartDay] (1–31).
  static bool isValidPeriodStartDay(int day) => day >= 1 && day <= 31;

  /// Day of the month each period starts, 1–31. Short months use their last
  /// day.
  final int periodStartDay;

  /// ISO-4217 code that new entries default to.
  final String defaultCurrency;

  /// Add confidently parsed SMS without review.
  final bool autoAdd;

  /// Read the SMS inbox.
  final bool readSms;

  /// Last inbox scan, UTC epoch milliseconds.
  final int? lastScanAt;

  /// Rescan the inbox after a backup restore.
  final bool rescanAfterRestore;

  /// The SMS permission was ever requested.
  final bool smsPermissionAsked;

  /// The Android permission rationale was ever true.
  final bool smsRationaleSeen;

  /// First-run onboarding finished.
  final bool onboardingDone;

  final ThemeChoice theme;

  /// The one-time swipe-to-delete hint was shown.
  final bool swipeHintSeen;

  /// When the awards shelf last opened, UTC epoch milliseconds.
  final int? awardsShelfOpenedAt;

  /// A copy with the given fields replaced, validated like the constructor.
  /// Pass `null` to clear [lastScanAt] or [awardsShelfOpenedAt].
  AppSettings copyWith({
    int? periodStartDay,
    String? defaultCurrency,
    bool? autoAdd,
    bool? readSms,
    Object? lastScanAt = _unset,
    bool? rescanAfterRestore,
    bool? smsPermissionAsked,
    bool? smsRationaleSeen,
    bool? onboardingDone,
    ThemeChoice? theme,
    bool? swipeHintSeen,
    Object? awardsShelfOpenedAt = _unset,
  }) => AppSettings(
    periodStartDay: periodStartDay ?? this.periodStartDay,
    defaultCurrency: defaultCurrency ?? this.defaultCurrency,
    autoAdd: autoAdd ?? this.autoAdd,
    readSms: readSms ?? this.readSms,
    lastScanAt: identical(lastScanAt, _unset)
        ? this.lastScanAt
        : lastScanAt as int?,
    rescanAfterRestore: rescanAfterRestore ?? this.rescanAfterRestore,
    smsPermissionAsked: smsPermissionAsked ?? this.smsPermissionAsked,
    smsRationaleSeen: smsRationaleSeen ?? this.smsRationaleSeen,
    onboardingDone: onboardingDone ?? this.onboardingDone,
    theme: theme ?? this.theme,
    swipeHintSeen: swipeHintSeen ?? this.swipeHintSeen,
    awardsShelfOpenedAt: identical(awardsShelfOpenedAt, _unset)
        ? this.awardsShelfOpenedAt
        : awardsShelfOpenedAt as int?,
  );

  /// Every field as a JSON-encodable value, keyed by field name.
  Map<String, Object?> toJson() => {
    _kPeriodStartDay: periodStartDay,
    _kDefaultCurrency: defaultCurrency,
    _kAutoAdd: autoAdd,
    _kReadSms: readSms,
    _kLastScanAt: lastScanAt,
    _kRescanAfterRestore: rescanAfterRestore,
    _kSmsPermissionAsked: smsPermissionAsked,
    _kSmsRationaleSeen: smsRationaleSeen,
    _kOnboardingDone: onboardingDone,
    _kTheme: theme.name,
    _kSwipeHintSeen: swipeHintSeen,
    _kAwardsShelfOpenedAt: awardsShelfOpenedAt,
  };

  @override
  bool operator ==(Object other) =>
      other is AppSettings &&
      other.periodStartDay == periodStartDay &&
      other.defaultCurrency == defaultCurrency &&
      other.autoAdd == autoAdd &&
      other.readSms == readSms &&
      other.lastScanAt == lastScanAt &&
      other.rescanAfterRestore == rescanAfterRestore &&
      other.smsPermissionAsked == smsPermissionAsked &&
      other.smsRationaleSeen == smsRationaleSeen &&
      other.onboardingDone == onboardingDone &&
      other.theme == theme &&
      other.swipeHintSeen == swipeHintSeen &&
      other.awardsShelfOpenedAt == awardsShelfOpenedAt;

  @override
  int get hashCode => Object.hash(
    periodStartDay,
    defaultCurrency,
    autoAdd,
    readSms,
    lastScanAt,
    rescanAfterRestore,
    smsPermissionAsked,
    smsRationaleSeen,
    onboardingDone,
    theme,
    swipeHintSeen,
    awardsShelfOpenedAt,
  );

  @override
  String toString() => 'AppSettings(${toJson()})';
}
