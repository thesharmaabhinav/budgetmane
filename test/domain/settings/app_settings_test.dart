import 'package:budgetmane/domain/errors/model/invalid_currency_error.dart';
import 'package:budgetmane/domain/errors/model/invalid_period_start_day_error.dart';
import 'package:budgetmane/domain/money/model/iso4217.dart';
import 'package:budgetmane/domain/settings/model/app_settings.dart';
import 'package:flutter_test/flutter_test.dart';

/// Every field set to a non-default value.
AppSettings nonDefaultSettings() => AppSettings(
  periodStartDay: 15,
  defaultCurrency: 'EUR',
  autoAdd: false,
  readSms: true,
  notificationAccessAsked: true,
  onboardingDone: true,
  theme: ThemeChoice.amoled,
  swipeHintSeen: true,
  awardsShelfOpenedAt: 1760000001234,
  lastBackupAt: 1760000002345,
  backupNudgeSnoozedUntil: 1760000003456,
);

void main() {
  group('defaults', () {
    test('match the spine', () {
      final s = AppSettings();
      expect(s.periodStartDay, 1);
      expect(s.defaultCurrency, 'INR');
      expect(s.autoAdd, isTrue);
      expect(s.readSms, isFalse);
      expect(s.notificationAccessAsked, isFalse);
      expect(s.onboardingDone, isFalse);
      expect(s.theme, ThemeChoice.system);
      expect(s.swipeHintSeen, isFalse);
      expect(s.awardsShelfOpenedAt, isNull);
      expect(s.lastBackupAt, isNull);
      expect(s.backupNudgeSnoozedUntil, isNull);
    });

    test('an empty map decodes to the defaults', () {
      expect(AppSettings.fromJson(const {}), AppSettings());
    });
  });

  group('validation', () {
    test('periodStartDay outside 1–31 throws', () {
      for (final day in [0, -1, 32, 40]) {
        expect(
          () => AppSettings(periodStartDay: day),
          throwsA(
            isA<InvalidPeriodStartDayError>().having((e) => e.day, 'day', day),
          ),
        );
      }
      expect(AppSettings(periodStartDay: 1).periodStartDay, 1);
      expect(AppSettings(periodStartDay: 31).periodStartDay, 31);
    });

    test('a currency outside the ISO-4217 table throws', () {
      for (final code in ['inr', 'XXX', '', 'EURO']) {
        expect(
          () => AppSettings(defaultCurrency: code),
          throwsA(isA<InvalidCurrencyError>()),
        );
      }
    });

    test('copyWith validates too', () {
      expect(
        () => AppSettings().copyWith(periodStartDay: 0),
        throwsA(isA<InvalidPeriodStartDayError>()),
      );
      expect(
        () => AppSettings().copyWith(defaultCurrency: 'inr'),
        throwsA(isA<InvalidCurrencyError>()),
      );
    });
  });

  group('JSON codec', () {
    test('round-trips every non-default field', () {
      final s = nonDefaultSettings();
      expect(AppSettings.fromJson(s.toJson()), s);
    });

    test('keys are the field names', () {
      expect(AppSettings().toJson().keys, [
        'periodStartDay',
        'defaultCurrency',
        'autoAdd',
        'readSms',
        'notificationAccessAsked',
        'onboardingDone',
        'theme',
        'swipeHintSeen',
        'awardsShelfOpenedAt',
        'lastBackupAt',
        'backupNudgeSnoozedUntil',
      ]);
      expect(AppSettings(theme: ThemeChoice.dark).toJson()['theme'], 'dark');
    });

    test('an invalid field takes its default and the others load', () {
      final s = AppSettings.fromJson({
        'periodStartDay': 'x',
        'defaultCurrency': 'EUR',
        'theme': 'neon',
        'onboardingDone': true,
      });
      expect(s.periodStartDay, 1);
      expect(s.theme, ThemeChoice.system);
      expect(s.defaultCurrency, 'EUR');
      expect(s.onboardingDone, isTrue);

      expect(AppSettings.fromJson({'periodStartDay': 40}).periodStartDay, 1);
      expect(AppSettings.fromJson({'periodStartDay': 0}).periodStartDay, 1);
      expect(AppSettings.fromJson({'periodStartDay': 7.5}).periodStartDay, 1);
      expect(
        AppSettings.fromJson({'defaultCurrency': 'inr'}).defaultCurrency,
        'INR',
      );
      expect(
        AppSettings.fromJson({'defaultCurrency': 3}).defaultCurrency,
        'INR',
      );
      expect(AppSettings.fromJson({'autoAdd': 'false'}).autoAdd, isTrue);
      expect(
        AppSettings.fromJson({'notificationAccessAsked': 1})
            .notificationAccessAsked,
        isFalse,
      );
      expect(AppSettings.fromJson({'theme': 2}).theme, ThemeChoice.system);
    });

    test('unknown keys are ignored', () {
      expect(AppSettings.fromJson({'unknown': 1}), AppSettings());
      // The inbox-scan settings retired by Story 3.8.
      expect(
        AppSettings.fromJson({
          'lastScanAt': 1760000000000,
          'rescanAfterRestore': true,
          'smsPermissionAsked': true,
          'smsRationaleSeen': true,
        }),
        AppSettings(),
      );
      expect(AppSettings().toJson().keys, isNot(contains('lastScanAt')));
    });
  });

  group('copyWith', () {
    test('replaces only the given fields', () {
      final s = AppSettings().copyWith(theme: ThemeChoice.light);
      expect(s, AppSettings(theme: ThemeChoice.light));
    });

    test('clears and keeps nullable fields', () {
      final s = nonDefaultSettings();
      expect(s.copyWith().awardsShelfOpenedAt, s.awardsShelfOpenedAt);
      expect(s.copyWith(awardsShelfOpenedAt: null).awardsShelfOpenedAt, isNull);
      expect(s.copyWith(awardsShelfOpenedAt: 5).awardsShelfOpenedAt, 5);
    });
  });

  test('equal values have equal hash codes', () {
    expect(nonDefaultSettings(), nonDefaultSettings());
    expect(nonDefaultSettings().hashCode, nonDefaultSettings().hashCode);
    expect(nonDefaultSettings(), isNot(AppSettings()));
  });

  test('Iso4217.codes is sorted and matches isValid', () {
    final codes = Iso4217.codes.toList();
    expect(codes, [...codes]..sort());
    expect(codes, contains('INR'));
    expect(codes, contains('EUR'));
    expect(codes.every(Iso4217.isValid), isTrue);
    expect(codes.toSet(), hasLength(codes.length));
  });
}
