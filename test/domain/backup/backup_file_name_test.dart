import 'package:budgetmane/domain/backup/rules/backup_file_name.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fixed_clock.dart';

void main() {
  test('uses the local wall clock in IST', () {
    final at = localMs(ist, 2026, 10, 25, 14, 3) + 9000;
    final clock = FixedClock(at, offsetAt: fixedZone(ist));
    expect(backupFileName(at, clock), 'budgetmane-backup-20261025-140309.zip');
  });

  test('uses UTC fields in a UTC zone', () {
    final at = DateTime.utc(2026, 10, 25, 8, 33, 9).millisecondsSinceEpoch;
    expect(
      backupFileName(at, FixedClock(at)),
      'budgetmane-backup-20261025-083309.zip',
    );
  });

  test('crosses midnight into the local date', () {
    // 2026-01-31 20:00 UTC is 2026-02-01 01:30 IST.
    final at = DateTime.utc(2026, 1, 31, 20).millisecondsSinceEpoch;
    final clock = FixedClock(at, offsetAt: fixedZone(ist));
    expect(backupFileName(at, clock), 'budgetmane-backup-20260201-013000.zip');
  });

  test('zero-pads every field', () {
    final at = DateTime.utc(2027, 1, 2, 3, 4, 5).millisecondsSinceEpoch;
    expect(
      backupFileName(at, FixedClock(at)),
      'budgetmane-backup-20270102-030405.zip',
    );
  });
}
