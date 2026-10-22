import 'package:budgetmane/domain/parsing/model/bank.dart';
import 'package:budgetmane/domain/parsing/model/banks.dart';
import 'package:budgetmane/domain/parsing/model/capture_status.dart';
import 'package:budgetmane/domain/parsing/model/sms_capture_state.dart';
import 'package:budgetmane/domain/parsing/rules/classify_sms_capture.dart';
import 'package:budgetmane/domain/parsing/rules/registry_sender_keys.dart';
import 'package:budgetmane/domain/parsing/rules/restricted_guidance.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('needsRestrictedGuidance', () {
    test('off at API 33+ after access was asked for', () {
      for (final api in [33, 34, 36]) {
        expect(
          needsRestrictedGuidance(
            SmsCaptureOff(apiLevel: api),
            notificationAccessAsked: true,
          ),
          isTrue,
          reason: '$api',
        );
      }
    });

    test('not below API 33, nor before access was asked for', () {
      expect(
        needsRestrictedGuidance(
          const SmsCaptureOff(apiLevel: 31),
          notificationAccessAsked: true,
        ),
        isFalse,
      );
      expect(
        needsRestrictedGuidance(
          const SmsCaptureOff(apiLevel: 34),
          notificationAccessAsked: false,
        ),
        isFalse,
      );
      expect(
        needsRestrictedGuidance(
          const SmsCaptureOff(),
          notificationAccessAsked: true,
        ),
        isFalse,
      );
    });

    test('never when available or unavailable', () {
      expect(
        needsRestrictedGuidance(
          const SmsCaptureAvailable(),
          notificationAccessAsked: true,
        ),
        isFalse,
      );
      for (final reason in SmsCaptureUnavailableReason.values) {
        expect(
          needsRestrictedGuidance(
            SmsCaptureUnavailable(reason),
            notificationAccessAsked: true,
          ),
          isFalse,
        );
      }
    });

    test('classifySmsCapture carries the API level into off', () {
      const status = CaptureStatus(
        listenerEnabled: false,
        listenerConnected: false,
        apiLevel: 33,
        lowRam: false,
        hasDefaultSmsApp: true,
      );
      expect(
        classifySmsCapture(true, status),
        const SmsCaptureOff(apiLevel: 33),
      );
      expect(
        const SmsCaptureOff(apiLevel: 33),
        isNot(const SmsCaptureOff(apiLevel: 34)),
      );
    });
  });

  group('registrySenderKeys', () {
    Bank bank(String id, List<String> keys) => Bank(
      bankId: id,
      name: id,
      sector: BankSector.privateSector,
      senderKeys: keys,
      coverage: BankCoverage.generic,
      formats: const [],
    );

    test('is every bank key, once', () {
      expect(
        registrySenderKeys([
          bank('a', ['AAA', 'AAB']),
          bank('e', []),
          bank('b', ['BBB', 'AAA']),
        ]),
        {'AAA', 'AAB', 'BBB'},
      );
      expect(registrySenderKeys(const []), isEmpty);
    });

    test('covers the real registry', () {
      final keys = registrySenderKeys(banks);
      expect(keys, contains('HDFCBK'));
      for (final b in banks) {
        expect(keys, containsAll(b.senderKeys));
      }
    });
  });
}
