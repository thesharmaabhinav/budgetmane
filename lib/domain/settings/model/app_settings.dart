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
/// means a new field here. Keys that are no longer fields (such as the
/// retired inbox-scan settings) are ignored when read.
final class AppSettings {
  /// Throws [InvalidPeriodStartDayError] when [periodStartDay] is outside
  /// 1–31 and [InvalidCurrencyError] when [defaultCurrency] is not an
  /// ISO-4217 code.
  AppSettings({
    this.periodStartDay = defaultPeriodStartDay,
    this.defaultCurrency = defaultCurrencyCode,
    this.autoAdd = true,
    this.readSms = false,
    this.notificationAccessAsked = false,
    this.onboardingDone = false,
    this.theme = ThemeChoice.system,
    this.swipeHintSeen = false,
    this.awardsShelfOpenedAt,
    this.lastBackupAt,
    this.backupNudgeSnoozedUntil,
  }) {
    if (!isValidPeriodStartDay(periodStartDay)) {
      throw InvalidPeriodStartDayError(periodStartDay);
    }
    if (!Iso4217.isValid(defaultCurrency)) {
      throw InvalidCurrencyError(defaultCurrency);
    }
  }

  /// Decodes [json], keyed by field name. A missing, mistyped or invalid
  /// value takes that field's default; the other fields still load. Unknown
  /// keys are ignored.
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
      notificationAccessAsked: flag(
        _kNotificationAccessAsked,
        defaults.notificationAccessAsked,
      ),
      onboardingDone: flag(_kOnboardingDone, defaults.onboardingDone),
      theme: switch (json[_kTheme]) {
        final String name =>
          ThemeChoice.values.asNameMap()[name] ?? defaults.theme,
        _ => defaults.theme,
      },
      swipeHintSeen: flag(_kSwipeHintSeen, defaults.swipeHintSeen),
      awardsShelfOpenedAt: epochMs(_kAwardsShelfOpenedAt),
      lastBackupAt: epochMs(_kLastBackupAt),
      backupNudgeSnoozedUntil: epochMs(_kBackupNudgeSnoozedUntil),
    );
  }

  static const int defaultPeriodStartDay = 1;
  static const String defaultCurrencyCode = 'INR';

  static const String _kPeriodStartDay = 'periodStartDay';
  static const String _kDefaultCurrency = 'defaultCurrency';
  static const String _kAutoAdd = 'autoAdd';
  static const String _kReadSms = 'readSms';
  static const String _kNotificationAccessAsked = 'notificationAccessAsked';
  static const String _kOnboardingDone = 'onboardingDone';
  static const String _kTheme = 'theme';
  static const String _kSwipeHintSeen = 'swipeHintSeen';
  static const String _kAwardsShelfOpenedAt = 'awardsShelfOpenedAt';
  static const String _kLastBackupAt = 'lastBackupAt';
  static const String _kBackupNudgeSnoozedUntil = 'backupNudgeSnoozedUntil';

  /// Whether [day] is a valid [periodStartDay] (1–31).
  static bool isValidPeriodStartDay(int day) => day >= 1 && day <= 31;

  /// Day of the month each period starts, 1–31. Short months use their last
  /// day.
  final int periodStartDay;

  /// ISO-4217 code that new entries default to.
  final String defaultCurrency;

  /// Add confidently parsed SMS without review.
  final bool autoAdd;

  /// Import captured bank SMS.
  final bool readSms;

  /// The user was ever sent to the notification-access settings. With API
  /// 33+ and capture still off, the UI shows the restricted-settings steps.
  final bool notificationAccessAsked;

  /// First-run onboarding finished.
  final bool onboardingDone;

  final ThemeChoice theme;

  /// The one-time swipe-to-delete hint was shown.
  final bool swipeHintSeen;

  /// When the awards shelf last opened, UTC epoch milliseconds.
  final int? awardsShelfOpenedAt;

  /// When the last backup was exported (its manifest's `exportedAt`), UTC
  /// epoch milliseconds; null before the first one.
  final int? lastBackupAt;

  /// Until when Home's backup reminder stays hidden after "Later", UTC
  /// epoch milliseconds; null while it is not snoozed.
  final int? backupNudgeSnoozedUntil;

  /// A copy with the given fields replaced, validated like the constructor.
  /// Pass `null` to clear [awardsShelfOpenedAt], [lastBackupAt] or
  /// [backupNudgeSnoozedUntil].
  AppSettings copyWith({
    int? periodStartDay,
    String? defaultCurrency,
    bool? autoAdd,
    bool? readSms,
    bool? notificationAccessAsked,
    bool? onboardingDone,
    ThemeChoice? theme,
    bool? swipeHintSeen,
    Object? awardsShelfOpenedAt = _unset,
    Object? lastBackupAt = _unset,
    Object? backupNudgeSnoozedUntil = _unset,
  }) => AppSettings(
    periodStartDay: periodStartDay ?? this.periodStartDay,
    defaultCurrency: defaultCurrency ?? this.defaultCurrency,
    autoAdd: autoAdd ?? this.autoAdd,
    readSms: readSms ?? this.readSms,
    notificationAccessAsked:
        notificationAccessAsked ?? this.notificationAccessAsked,
    onboardingDone: onboardingDone ?? this.onboardingDone,
    theme: theme ?? this.theme,
    swipeHintSeen: swipeHintSeen ?? this.swipeHintSeen,
    awardsShelfOpenedAt: identical(awardsShelfOpenedAt, _unset)
        ? this.awardsShelfOpenedAt
        : awardsShelfOpenedAt as int?,
    lastBackupAt: identical(lastBackupAt, _unset)
        ? this.lastBackupAt
        : lastBackupAt as int?,
    backupNudgeSnoozedUntil: identical(backupNudgeSnoozedUntil, _unset)
        ? this.backupNudgeSnoozedUntil
        : backupNudgeSnoozedUntil as int?,
  );

  /// Every field as a JSON-encodable value, keyed by field name.
  Map<String, Object?> toJson() => {
    _kPeriodStartDay: periodStartDay,
    _kDefaultCurrency: defaultCurrency,
    _kAutoAdd: autoAdd,
    _kReadSms: readSms,
    _kNotificationAccessAsked: notificationAccessAsked,
    _kOnboardingDone: onboardingDone,
    _kTheme: theme.name,
    _kSwipeHintSeen: swipeHintSeen,
    _kAwardsShelfOpenedAt: awardsShelfOpenedAt,
    _kLastBackupAt: lastBackupAt,
    _kBackupNudgeSnoozedUntil: backupNudgeSnoozedUntil,
  };

  @override
  bool operator ==(Object other) =>
      other is AppSettings &&
      other.periodStartDay == periodStartDay &&
      other.defaultCurrency == defaultCurrency &&
      other.autoAdd == autoAdd &&
      other.readSms == readSms &&
      other.notificationAccessAsked == notificationAccessAsked &&
      other.onboardingDone == onboardingDone &&
      other.theme == theme &&
      other.swipeHintSeen == swipeHintSeen &&
      other.awardsShelfOpenedAt == awardsShelfOpenedAt &&
      other.lastBackupAt == lastBackupAt &&
      other.backupNudgeSnoozedUntil == backupNudgeSnoozedUntil;

  @override
  int get hashCode => Object.hash(
    periodStartDay,
    defaultCurrency,
    autoAdd,
    readSms,
    notificationAccessAsked,
    onboardingDone,
    theme,
    swipeHintSeen,
    awardsShelfOpenedAt,
    lastBackupAt,
    backupNudgeSnoozedUntil,
  );

  @override
  String toString() => 'AppSettings(${toJson()})';
}
