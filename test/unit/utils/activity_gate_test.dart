@Tags(['unit', 'utils'])
library;

import 'dart:io';

import 'package:devocional_nuevo/utils/activity_gate.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();

  setUp(binding.resetInternalState);

  Future<bool Function()> start() async {
    var done = false;
    waitForActivity().then((_) => done = true);
    await pumpEventQueue();
    return () => done;
  }

  test('without an activity startup keeps waiting', () async {
    final done = await start();
    expect(done(), isFalse);

    binding.handleAppLifecycleStateChanged(AppLifecycleState.detached);
    await pumpEventQueue();
    expect(done(), isFalse);

    binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await pumpEventQueue();
    expect(done(), isTrue);
  });

  test('with an activity already there it goes on at once', () async {
    binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);

    expect((await start())(), isTrue);
  });

  test('main waits before any startup side effect', () {
    final source = File('lib/main.dart').readAsStringSync();
    final body = source.substring(source.indexOf('void main() async {'));
    final gate = body.indexOf('await waitForActivity();');

    expect(gate, isNonNegative);
    for (final effect in [
      'Firebase.initializeApp()',
      "triggerEvent('app_launch')",
      'setupServiceLocator()',
      'runApp(',
    ]) {
      expect(gate, lessThan(body.indexOf(effect)), reason: effect);
    }
  });
}
