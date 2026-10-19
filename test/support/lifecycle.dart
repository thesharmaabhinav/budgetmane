import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// Walks the app from resumed to paused, runs [whilePaused], and walks it
/// back to resumed, one valid lifecycle step at a time, as Android does.
void pauseAndResume(
  TestWidgetsFlutterBinding binding,
  void Function() whilePaused,
) {
  for (final state in const [
    AppLifecycleState.inactive,
    AppLifecycleState.hidden,
    AppLifecycleState.paused,
  ]) {
    binding.handleAppLifecycleStateChanged(state);
  }
  whilePaused();
  for (final state in const [
    AppLifecycleState.hidden,
    AppLifecycleState.inactive,
    AppLifecycleState.resumed,
  ]) {
    binding.handleAppLifecycleStateChanged(state);
  }
}
