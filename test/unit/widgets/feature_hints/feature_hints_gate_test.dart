@Tags(['unit', 'widgets'])
library;

import 'dart:io';

import 'package:devocional_nuevo/models/feature_hint_models.dart';
import 'package:devocional_nuevo/services/feature_hints_config.dart';
import 'package:devocional_nuevo/services/localization_service.dart';
import 'package:devocional_nuevo/services/service_locator.dart';
import 'package:devocional_nuevo/widgets/feature_hints/feature_hints_gate.dart';
import 'package:devocional_nuevo/widgets/feature_hints/feature_hints_overlay.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/fake_feature_hints_service.dart';
import '../../../helpers/test_helpers.dart';

FeatureHintSelection _selection() => FeatureHintSelection(
      releaseId: '1.19.0',
      hints: [
        LoadedFeatureHint(
          source: File('test/fixtures/feature_hints/1.19.0/share_as_image.json')
              .readAsStringSync(),
          captions: const {'en': 'Share devotional'},
        ),
      ],
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    await registerTestServicesWithFakes();
    await getService<LocalizationService>().changeLocale(const Locale('en'));
  });

  final overlay = find.byType(FeatureHintsOverlay);

  /// Route pushes/pops need one frame to start and another to finish their
  /// fade; `pumpAndSettle` would never end because the animations loop.
  Future<void> advance(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 400));
  }

  /// The gate lives in a nested Navigator, like a tab of the app shell, with
  /// a bottom bar that belongs to the outer (root) Scaffold.
  Future<void> pumpGate(
    WidgetTester tester,
    FakeFeatureHintsService service,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        supportedLocales: const [Locale('en')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: Scaffold(
          body: Navigator(
            onGenerateRoute: (_) => MaterialPageRoute<void>(
              builder: (_) => Stack(
                children: [
                  const Center(child: Text('home page')),
                  FeatureHintsGate(
                    service: service,
                    config: const FeatureHintsConfig(),
                  ),
                ],
              ),
            ),
          ),
          bottomNavigationBar: const SizedBox(
            height: 56,
            child: Center(child: Text('bottom bar')),
          ),
        ),
      ),
    );
    await advance(tester);
  }

  testWidgets('shows nothing while there is no selection', (tester) async {
    final service = FakeFeatureHintsService(null);
    await pumpGate(tester, service);

    expect(overlay, findsNothing);
    expect(service.recordLaunchCalls, 0);
    expect(service.dismissCalls, 0);
  });

  testWidgets('covers the whole app, bottom bar included, and records launch',
      (tester) async {
    final service = FakeFeatureHintsService(_selection());
    await pumpGate(tester, service);

    expect(overlay, findsOneWidget);
    expect(find.text('bottom bar').hitTestable(), findsNothing);
    expect(service.recordLaunchCalls, 1);
    expect(service.dismissCalls, 0);
  });

  testWidgets('shows when the selection arrives after startup', (tester) async {
    final service = FakeFeatureHintsService(null);
    await pumpGate(tester, service);
    expect(overlay, findsNothing);

    service.emit(_selection());
    await advance(tester);

    expect(overlay, findsOneWidget);
    expect(service.recordLaunchCalls, 1);
  });

  testWidgets('close button dismisses the release and removes the overlay', (
    tester,
  ) async {
    final service = FakeFeatureHintsService(_selection());
    await pumpGate(tester, service);

    await tester.tap(find.byKey(FeatureHintsOverlay.skipKey));
    await advance(tester);

    expect(service.dismissCalls, 1);
    expect(overlay, findsNothing);
    expect(find.text('bottom bar').hitTestable(), findsOneWidget);
  });

  testWidgets('Got it dismisses the release', (tester) async {
    final service = FakeFeatureHintsService(_selection());
    await pumpGate(tester, service);

    await tester.tap(find.byKey(FeatureHintsOverlay.primaryKey));
    await advance(tester);

    expect(service.dismissCalls, 1);
    expect(overlay, findsNothing);
  });

  testWidgets('Android back dismisses the release too', (tester) async {
    final service = FakeFeatureHintsService(_selection());
    await pumpGate(tester, service);

    await tester.binding.handlePopRoute();
    await advance(tester);

    expect(service.dismissCalls, 1);
    expect(overlay, findsNothing);
  });

  testWidgets('never shows twice in one session', (tester) async {
    final service = FakeFeatureHintsService(_selection());
    await pumpGate(tester, service);
    await tester.tap(find.byKey(FeatureHintsOverlay.skipKey));
    await advance(tester);

    service.emit(_selection());
    await advance(tester);

    expect(overlay, findsNothing);
    expect(service.recordLaunchCalls, 1);
    expect(service.dismissCalls, 1);
  });

  testWidgets('a release with no hints closes at once without recording launch',
      (tester) async {
    final service = FakeFeatureHintsService(
      const FeatureHintSelection(releaseId: '1.19.0', hints: []),
    );
    await pumpGate(tester, service);

    expect(tester.takeException(), isNull);
    expect(overlay, findsNothing);
    expect(service.dismissCalls, 1);
    expect(service.recordLaunchCalls, 0);
    expect(find.text('home page').hitTestable(), findsOneWidget);
  });

  testWidgets('disposing the gate before a selection arrives is safe', (
    tester,
  ) async {
    final service = FakeFeatureHintsService(null);
    await pumpGate(tester, service);

    await tester.pumpWidget(const MaterialApp(home: SizedBox()));
    service.emit(_selection());
    await advance(tester);

    expect(tester.takeException(), isNull);
    expect(service.recordLaunchCalls, 0);
  });
}
