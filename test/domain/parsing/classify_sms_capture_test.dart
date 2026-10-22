import 'package:budgetmane/domain/parsing/model/capture_status.dart';
import 'package:budgetmane/domain/parsing/model/sms_capture_state.dart';
import 'package:budgetmane/domain/parsing/rules/classify_sms_capture.dart';
import 'package:flutter_test/flutter_test.dart';

CaptureStatus status({
  bool listenerEnabled = true,
  bool listenerConnected = true,
  int apiLevel = 34,
  bool lowRam = false,
  bool hasDefaultSmsApp = true,
}) => CaptureStatus(
  listenerEnabled: listenerEnabled,
  listenerConnected: listenerConnected,
  apiLevel: apiLevel,
  lowRam: lowRam,
  hasDefaultSmsApp: hasDefaultSmsApp,
);

void main() {
  const noFlavor = SmsCaptureUnavailable(
    SmsCaptureUnavailableReason.noNotifyFlavor,
  );
  const lowRam = SmsCaptureUnavailable(
    SmsCaptureUnavailableReason.lowRamLegacy,
  );
  const noSmsApp = SmsCaptureUnavailable(
    SmsCaptureUnavailableReason.noDefaultSmsApp,
  );

  test('a flavor without notify is unavailable whatever the status', () {
    expect(classifySmsCapture(false, null), noFlavor);
    expect(classifySmsCapture(false, status()), noFlavor);
    expect(classifySmsCapture(true, null), noFlavor);
  });

  test('a low-RAM device at API 29 or lower is unavailable', () {
    expect(
      classifySmsCapture(true, status(lowRam: true, apiLevel: 29)),
      lowRam,
    );
    expect(
      classifySmsCapture(true, status(lowRam: true, apiLevel: 24)),
      lowRam,
    );
    expect(
      classifySmsCapture(
        true,
        status(lowRam: true, apiLevel: 29, hasDefaultSmsApp: false),
      ),
      lowRam,
    );
  });

  test('a low-RAM device at API 30+ is classified normally', () {
    expect(
      classifySmsCapture(true, status(lowRam: true, apiLevel: 30)),
      const SmsCaptureAvailable(),
    );
    expect(
      classifySmsCapture(
        true,
        status(lowRam: true, apiLevel: 30, listenerEnabled: false),
      ),
      const SmsCaptureOff(apiLevel: 30),
    );
  });

  test('no default SMS app is unavailable', () {
    expect(classifySmsCapture(true, status(hasDefaultSmsApp: false)), noSmsApp);
    expect(
      classifySmsCapture(
        true,
        status(hasDefaultSmsApp: false, listenerEnabled: false),
      ),
      noSmsApp,
    );
  });

  test('enabled access is available, whether or not it is connected', () {
    expect(classifySmsCapture(true, status()), const SmsCaptureAvailable());
    expect(
      classifySmsCapture(true, status(listenerConnected: false)),
      const SmsCaptureAvailable(),
    );
  });

  test('access not enabled is off', () {
    expect(
      classifySmsCapture(true, status(listenerEnabled: false)),
      const SmsCaptureOff(apiLevel: 34),
    );
  });

  test('states compare by value', () {
    expect(const SmsCaptureAvailable(), isNot(const SmsCaptureOff()));
    expect(noFlavor, isNot(lowRam));
    expect(
      noFlavor.hashCode,
      const SmsCaptureUnavailable(SmsCaptureUnavailableReason.noNotifyFlavor)
          .hashCode,
    );
    expect(status(), status());
    expect(status(), isNot(status(apiLevel: 33)));
  });
}
