import 'package:budgetmane/domain/backup/rules/backup_nudge.dart';
import 'package:budgetmane/domain/backup/rules/check_manifest.dart';
import 'package:flutter_test/flutter_test.dart';

const int _day = Duration.millisecondsPerDay;

void main() {
  // 2026-11-12 09:00 UTC.
  final now = DateTime.utc(2026, 11, 12, 9).millisecondsSinceEpoch;

  bool due({int? last, int? snoozed, int? oldest}) => isBackupNudgeDue(
    lastBackupAt: last,
    snoozedUntil: snoozed,
    oldestEntryAt: oldest,
    nowUtcMs: now,
  );

  group('isBackupNudgeDue', () {
    test('the interval is 7 days and the snooze 3', () {
      expect(backupNudgeInterval, const Duration(days: 7));
      expect(backupNudgeSnooze, const Duration(days: 3));
    });

    test('fresh install: no backup and an empty ledger is never due', () {
      expect(due(), isFalse);
    });

    test('new user: due once the oldest entry is 7 days old', () {
      expect(due(oldest: now - 6 * _day), isFalse);
      expect(due(oldest: now - 7 * _day + 1), isFalse);
      expect(due(oldest: now - 7 * _day), isTrue);
      expect(due(oldest: now - 30 * _day), isTrue);
    });

    test('stale backup: 9 days ago is due', () {
      expect(due(last: now - 9 * _day), isTrue);
      expect(due(last: now - 7 * _day), isTrue);
    });

    test('recent backup: 2 days ago is not due, even with an old ledger', () {
      expect(due(last: now - 2 * _day), isFalse);
      expect(due(last: now - 2 * _day, oldest: now - 90 * _day), isFalse);
      expect(due(last: now - 7 * _day + 1), isFalse);
    });

    test('a snooze hides it until it ends, then it is due again', () {
      final last = now - 9 * _day;
      expect(due(last: last, snoozed: now + 1), isFalse);
      expect(due(last: last, snoozed: now), isTrue);
      expect(due(last: last, snoozed: now - 1), isTrue);
      expect(due(oldest: now - 9 * _day, snoozed: now + 3 * _day), isFalse);
      // An ended snooze never makes a recent backup due.
      expect(due(last: now - 2 * _day, snoozed: now - _day), isFalse);
    });

    test('clock moved back: a backup or entry after now is not due', () {
      expect(due(last: now + 5 * _day), isFalse);
      expect(due(oldest: now + _day), isFalse);
    });

    test('a custom interval', () {
      expect(
        isBackupNudgeDue(
          lastBackupAt: now - 2 * _day,
          snoozedUntil: null,
          oldestEntryAt: null,
          nowUtcMs: now,
          interval: const Duration(days: 1),
        ),
        isTrue,
      );
    });
  });

  test('backupNudgeSnoozeEnd: 3 days for Later, 7 after a restore', () {
    expect(backupNudgeSnoozeEnd(now), now + 3 * _day);
    expect(
      backupNudgeSnoozeEnd(now, snooze: backupNudgeInterval),
      now + 7 * _day,
    );
  });

  group('backupAgeDays', () {
    test('whole days, rounded down', () {
      expect(backupAgeDays(now - 9 * _day, now), 9);
      expect(backupAgeDays(now - 9 * _day - _day ~/ 2, now), 9);
      expect(backupAgeDays(now - _day + 1, now), 0);
      expect(backupAgeDays(now, now), 0);
    });

    test('a backup after now is 0 days old', () {
      expect(backupAgeDays(now + 3 * _day, now), 0);
    });
  });

  group('lastBackupAfterRestore', () {
    final yesterday = now - _day;
    final monthAgo = now - 30 * _day;

    test('the later value wins', () {
      expect(lastBackupAfterRestore(monthAgo, yesterday), yesterday);
      expect(lastBackupAfterRestore(yesterday, monthAgo), yesterday);
    });

    test('no restored value takes the manifest time', () {
      expect(lastBackupAfterRestore(null, yesterday), yesterday);
    });

    test('a missing or unparsable exportedAt keeps the restored value', () {
      expect(lastBackupAfterRestore(monthAgo, null), monthAgo);
      expect(lastBackupAfterRestore(null, null), isNull);
    });
  });

  group('manifestExportedAtUtcMs', () {
    test('parses the UTC ISO-8601 exportedAt', () {
      expect(
        manifestExportedAtUtcMs({'exportedAt': '2026-10-25T08:33:09.000Z'}),
        DateTime.utc(2026, 10, 25, 8, 33, 9).millisecondsSinceEpoch,
      );
      expect(
        manifestExportedAtUtcMs({'exportedAt': '2026-10-25T14:03:09+05:30'}),
        DateTime.utc(2026, 10, 25, 8, 33, 9).millisecondsSinceEpoch,
      );
    });

    test('missing, mistyped, unparsable or zoneless is null', () {
      expect(manifestExportedAtUtcMs(const {}), isNull);
      expect(manifestExportedAtUtcMs({'exportedAt': 1761381189000}), isNull);
      expect(manifestExportedAtUtcMs({'exportedAt': 'yesterday'}), isNull);
      expect(manifestExportedAtUtcMs({'exportedAt': ''}), isNull);
      expect(
        manifestExportedAtUtcMs({'exportedAt': '2026-10-25T08:33:09'}),
        isNull,
      );
      expect(manifestExportedAtUtcMs([1, 2]), isNull);
      expect(manifestExportedAtUtcMs(null), isNull);
    });
  });
}
