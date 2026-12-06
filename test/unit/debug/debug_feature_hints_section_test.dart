@Tags(['unit', 'widgets'])
library;

import 'dart:io' as io;

import 'package:devocional_nuevo/debug/debug_flags.dart';
import 'package:devocional_nuevo/debug/feature_hints_preview_source.dart';
import 'package:devocional_nuevo/debug/sections/debug_feature_hints_section.dart';
import 'package:devocional_nuevo/models/feature_hint_models.dart';
import 'package:devocional_nuevo/services/feature_hints_config.dart';
import 'package:devocional_nuevo/services/i_feature_hints_store.dart';
import 'package:devocional_nuevo/widgets/feature_hints/feature_hint_animation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/test_helpers.dart';

class MockPreviewSource extends Mock implements IFeatureHintsPreviewSource {}

class MockFeatureHintsStore extends Mock implements IFeatureHintsStore {}

String _fixture(String path) =>
    io.File('test/fixtures/feature_hints/$path').readAsStringSync();

final _fixtureReleases = parseFeatureHintIndex(_fixture('index.json'));

const _multiple = [
  FeatureHintRelease(
    id: 'old',
    minVersionCode: 100,
    hints: [FeatureHint(lottie: 'old.json')],
  ),
  FeatureHintRelease(
    id: 'mid',
    minVersionCode: 167,
    hints: [
      FeatureHint(lottie: 'mid_a.json', captions: {'en': 'Mid A'}),
      FeatureHint(lottie: 'mid_b.json', captions: {'en': 'Mid B'}),
    ],
  ),
  FeatureHintRelease(
    id: 'future',
    minVersionCode: 200,
    hints: [
      FeatureHint(lottie: 'future.json', captions: {'en': 'Future'})
    ],
  ),
];

void main() {
  late MockPreviewSource source;
  late MockFeatureHintsStore store;
  final animation = _fixture('1.19.0/share_as_image.json');

  setUp(() async {
    await registerTestServices();
    store = MockFeatureHintsStore();
    when(() => store.read(any())).thenAnswer(
      (_) async => const FeatureHintRecord(dismissed: true, launchCount: 2),
    );
    when(() => store.readBaselineVersionCode()).thenAnswer((_) async => 160);
    when(() => store.clearRelease(any())).thenAnswer((_) async {});
    when(() => store.writeBaselineVersionCode(any())).thenAnswer((_) async {});
    source = MockPreviewSource();
    when(() => source.fetchReleases())
        .thenAnswer((_) async => _fixtureReleases);
    when(() => source.fetchAnimation(any(), any()))
        .thenAnswer((_) async => animation);
  });

  tearDown(() => DebugFlags.debugBranchFeatureHints = 'main');

  Future<void> pump(
    WidgetTester tester, {
    int? build = 167,
    Locale locale = const Locale('en'),
    List<String> branches = const ['main', 'feat/feature-hints-1.19.0'],
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        locale: locale,
        supportedLocales: const [Locale('en'), Locale('es')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: Scaffold(
          body: SingleChildScrollView(
            child: DebugFeatureHintsSection(
              branches: branches,
              loadingBranches: false,
              source: source,
              store: store,
              installedVersionCode: () async => build,
              config: const FeatureHintsConfig(),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
  }

  Future<void> selectFromDropdown(
    WidgetTester tester,
    Key key,
    String item,
  ) async {
    await tester.ensureVisible(find.byKey(key));
    await tester.tap(find.byKey(key));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.text(item).last);
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
  }

  String codeText(WidgetTester tester) => tester
      .widget<TextField>(find.byKey(DebugFeatureHintsSection.codeFieldKey))
      .controller!
      .text;

  testWidgets('version code defaults to installed build + 1', (tester) async {
    await pump(tester, build: 167);
    expect(codeText(tester), '168');
  });

  testWidgets('unknown build number leaves the code empty, no crash', (
    tester,
  ) async {
    await pump(tester, build: null);
    expect(codeText(tester), '');
    expect(find.text('Enter a version code'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('picks the release with the highest minVersionCode <= code', (
    tester,
  ) async {
    when(() => source.fetchReleases()).thenAnswer((_) async => _multiple);
    await pump(tester, build: 180);
    expect(find.text('Release for 181: mid'), findsOneWidget);

    await tester.enterText(
      find.byKey(DebugFeatureHintsSection.codeFieldKey),
      '250',
    );
    await tester.pump();
    await tester.pump();
    expect(find.text('Release for 250: future'), findsOneWidget);
  });

  testWidgets('no release for the code shows a clear message', (
    tester,
  ) async {
    await pump(tester, build: 50);
    expect(find.text('No release for version code 51'), findsOneWidget);
    expect(find.byType(FeatureHintAnimation), findsNothing);
  });

  testWidgets('hint dropdown lists the hints of the picked release', (
    tester,
  ) async {
    when(() => source.fetchReleases()).thenAnswer((_) async => _multiple);
    await pump(tester, build: 170);
    await tester.ensureVisible(
      find.byKey(DebugFeatureHintsSection.hintDropdownKey),
    );
    await tester.tap(find.byKey(DebugFeatureHintsSection.hintDropdownKey));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('mid_a.json'), findsWidgets);
    expect(find.text('mid_b.json'), findsWidgets);
    expect(find.text('old.json'), findsNothing);
  });

  testWidgets('selecting a hint loads that file of that release', (
    tester,
  ) async {
    when(() => source.fetchReleases()).thenAnswer((_) async => _multiple);
    await pump(tester, build: 170);
    await selectFromDropdown(
      tester,
      DebugFeatureHintsSection.hintDropdownKey,
      'mid_b.json',
    );
    verify(() => source.fetchAnimation('mid', 'mid_b.json')).called(1);
    expect(find.text('Mid B'), findsOneWidget);
  });

  testWidgets('preview renders FeatureHintAnimation with translate wired', (
    tester,
  ) async {
    await pump(tester, build: 167);
    final widget = tester.widget<FeatureHintAnimation>(
      find.byType(FeatureHintAnimation),
    );
    expect(widget.source, animation);
    expect(widget.translate, isNotNull);
    expect(widget.caption, '');
    final size = tester.view.physicalSize / tester.view.devicePixelRatio;
    expect(widget.height, const FeatureHintsConfig().animationHeightFor(size));
    expect(
      find.text(_fixtureReleases.single.hints.first.captions['en']!),
      findsOneWidget,
    );
    verify(
      () => source.fetchAnimation('1.19.0', 'share_as_image.json'),
    ).called(1);
  });

  testWidgets('caption follows the app language', (tester) async {
    await pump(tester, build: 167, locale: const Locale('es'));
    expect(
      find.text(_fixtureReleases.single.hints.first.captions['es']!),
      findsOneWidget,
    );
  });

  testWidgets('all releases toggle allows any release of the index', (
    tester,
  ) async {
    when(() => source.fetchReleases()).thenAnswer((_) async => _multiple);
    await pump(tester, build: 170);
    expect(
        find.byKey(DebugFeatureHintsSection.releaseDropdownKey), findsNothing);
    await tester.ensureVisible(
      find.byKey(DebugFeatureHintsSection.allReleasesKey),
    );
    await tester.tap(find.byKey(DebugFeatureHintsSection.allReleasesKey));
    await tester.pump();
    await selectFromDropdown(
      tester,
      DebugFeatureHintsSection.releaseDropdownKey,
      'future (minVersionCode 200)',
    );
    verify(() => source.fetchAnimation('future', 'future.json')).called(1);
    expect(find.text('Future'), findsOneWidget);
  });

  testWidgets('branch change sets the debug flag and refetches', (
    tester,
  ) async {
    await pump(tester);
    clearInteractions(source);
    await selectFromDropdown(
      tester,
      DebugFeatureHintsSection.branchDropdownKey,
      'feat/feature-hints-1.19.0',
    );
    expect(DebugFlags.debugBranchFeatureHints, 'feat/feature-hints-1.19.0');
    verify(() => source.fetchReleases()).called(1);
  });

  testWidgets('index error is shown, no crash', (tester) async {
    when(() => source.fetchReleases()).thenThrow(
      const FeatureHintsPreviewException('Not found (404): index.json'),
    );
    await pump(tester);
    expect(find.text('Not found (404): index.json'), findsOneWidget);
    expect(find.byType(FeatureHintAnimation), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('animation error is shown, no crash', (tester) async {
    when(() => source.fetchAnimation(any(), any())).thenThrow(
      const FeatureHintsPreviewException(
          'Not found (404): share_as_image.json'),
    );
    await pump(tester);
    expect(find.text('Not found (404): share_as_image.json'), findsOneWidget);
    expect(find.byType(FeatureHintAnimation), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('unexpected error is shown, no crash', (tester) async {
    when(() => source.fetchReleases()).thenThrow(StateError('boom'));
    await pump(tester);
    expect(find.textContaining('boom'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('previewing never writes the feature hints store', (
    tester,
  ) async {
    await pump(tester);
    await selectFromDropdown(
      tester,
      DebugFeatureHintsSection.hintDropdownKey,
      'search_all_tabs.json',
    );
    verifyNever(() => store.dismiss(any()));
    verifyNever(() => store.recordLaunch(any()));
    verifyNever(() => store.clearRelease(any()));
    verifyNever(() => store.writeBaselineVersionCode(any()));
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getKeys().where((k) => k.contains('feature_hint')), isEmpty);
  });

  group('feature hints state', () {
    Future<void> tapButton(WidgetTester tester, Key key) async {
      await tester.ensureVisible(find.byKey(key));
      await tester.tap(find.byKey(key));
      await tester.pump();
      await tester.pump();
    }

    testWidgets('shows baseline, dismissed and launches of the release', (
      tester,
    ) async {
      await pump(tester);
      verify(() => store.read('1.19.0')).called(greaterThanOrEqualTo(1));
      expect(find.text('Baseline versionCode: 160'), findsOneWidget);
      expect(find.text('Dismissed (1.19.0): yes'), findsOneWidget);
      expect(find.text('Launches (1.19.0): 2'), findsOneWidget);
      expect(find.textContaining('restart the app'), findsOneWidget);
    });

    testWidgets('unset baseline is shown as such', (tester) async {
      when(() => store.readBaselineVersionCode()).thenAnswer((_) async => null);
      await pump(tester);
      expect(find.text('Baseline versionCode: unset'), findsOneWidget);
    });

    testWidgets('baseline read failure is shown, no crash', (tester) async {
      when(() => store.readBaselineVersionCode())
          .thenThrow(StateError('prefs unavailable'));
      await pump(tester);
      expect(find.textContaining('prefs unavailable'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('reset clears the release and refreshes the state', (
      tester,
    ) async {
      await pump(tester);
      when(() => store.read(any())).thenAnswer(
        (_) async => const FeatureHintRecord(dismissed: false, launchCount: 0),
      );
      await tapButton(tester, DebugFeatureHintsSection.resetStateKey);
      verify(() => store.clearRelease('1.19.0')).called(1);
      expect(find.text('Dismissed (1.19.0): no'), findsOneWidget);
      expect(find.text('Launches (1.19.0): 0'), findsOneWidget);
    });

    testWidgets('baseline 0 treats the user as existing', (tester) async {
      await pump(tester);
      when(() => store.readBaselineVersionCode()).thenAnswer((_) async => 0);
      await tapButton(tester, DebugFeatureHintsSection.baselineZeroKey);
      verify(() => store.writeBaselineVersionCode(0)).called(1);
      expect(find.text('Baseline versionCode: 0'), findsOneWidget);
    });

    testWidgets('baseline 0 also clears the dismissed and launch flags', (
      tester,
    ) async {
      await pump(tester);
      await tapButton(tester, DebugFeatureHintsSection.baselineZeroKey);
      verify(() => store.clearRelease('1.19.0')).called(1);
      verify(() => store.writeBaselineVersionCode(0)).called(1);
    });

    testWidgets('baseline = installed code treats the user as fresh', (
      tester,
    ) async {
      await pump(tester, build: 167);
      await tapButton(tester, DebugFeatureHintsSection.baselineInstalledKey);
      verify(() => store.writeBaselineVersionCode(167)).called(1);
    });

    testWidgets('unknown build disables the installed-baseline button', (
      tester,
    ) async {
      await pump(tester, build: null);
      final button = tester.widget<OutlinedButton>(
        find.byKey(DebugFeatureHintsSection.baselineInstalledKey),
      );
      expect(button.onPressed, isNull);
    });
  });
}
