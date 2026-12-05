@Tags(['unit', 'pages', 'widgets'])
library;

import 'package:bloc_test/bloc_test.dart';
import 'package:devocional_nuevo/blocs/prayer_bloc.dart';
import 'package:devocional_nuevo/blocs/prayer_event.dart';
import 'package:devocional_nuevo/blocs/prayer_state.dart';
import 'package:devocional_nuevo/blocs/testimony_bloc.dart';
import 'package:devocional_nuevo/blocs/testimony_event.dart';
import 'package:devocional_nuevo/blocs/testimony_state.dart';
import 'package:devocional_nuevo/blocs/thanksgiving_bloc.dart';
import 'package:devocional_nuevo/blocs/thanksgiving_event.dart';
import 'package:devocional_nuevo/blocs/thanksgiving_state.dart';
import 'package:devocional_nuevo/blocs/theme/theme_bloc.dart';
import 'package:devocional_nuevo/blocs/theme/theme_event.dart';
import 'package:devocional_nuevo/blocs/theme/theme_state.dart';
import 'package:devocional_nuevo/models/prayer_model.dart';
import 'package:devocional_nuevo/models/testimony_model.dart';
import 'package:devocional_nuevo/models/thanksgiving_model.dart';
import 'package:devocional_nuevo/pages/prayers_page.dart';
import 'package:devocional_nuevo/services/localization_service.dart';
import 'package:devocional_nuevo/services/service_locator.dart';
import 'package:devocional_nuevo/widgets/collapsible_search_bar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../../helpers/test_helpers.dart';

class MockLocalizationService extends Mock implements LocalizationService {}

class MockPrayerBloc extends MockBloc<PrayerEvent, PrayerState>
    implements PrayerBloc {}

class MockThanksgivingBloc
    extends MockBloc<ThanksgivingEvent, ThanksgivingState>
    implements ThanksgivingBloc {}

class MockTestimonyBloc extends MockBloc<TestimonyEvent, TestimonyState>
    implements TestimonyBloc {}

class MockThemeBloc extends MockBloc<ThemeEvent, ThemeState>
    implements ThemeBloc {}

void main() {
  late MockPrayerBloc prayerBloc;
  late MockThanksgivingBloc thanksgivingBloc;
  late MockTestimonyBloc testimonyBloc;
  late MockThemeBloc themeBloc;

  final now = DateTime(2025, 1, 1);

  setUpAll(() {
    registerFallbackValue(LoadPrayers());
    registerFallbackValue(LoadThanksgivings());
    registerFallbackValue(LoadTestimonies());
    registerFallbackValue(InitializeThemeDefaults());
  });

  setUp(() async {
    await registerTestServicesWithFakes();

    // Translation keys are returned verbatim so tests can find them.
    final localization = MockLocalizationService();
    when(() => localization.translate(any(), any()))
        .thenAnswer((i) => i.positionalArguments[0] as String);
    when(() => localization.translate(any()))
        .thenAnswer((i) => i.positionalArguments[0] as String);
    final locator = ServiceLocator();
    locator.unregister<LocalizationService>();
    locator.registerSingleton<LocalizationService>(localization);

    prayerBloc = MockPrayerBloc();
    thanksgivingBloc = MockThanksgivingBloc();
    testimonyBloc = MockTestimonyBloc();
    themeBloc = MockThemeBloc();

    when(() => prayerBloc.state).thenReturn(
      PrayerLoaded(
        prayers: [
          Prayer(
            id: 'a1',
            text: 'Alpha healing request',
            createdDate: now,
            status: PrayerStatus.active,
          ),
          Prayer(
            id: 'a2',
            text: 'Beta family request',
            createdDate: now,
            status: PrayerStatus.active,
          ),
          Prayer(
            id: 'r1',
            text: 'Gamma answered job',
            createdDate: now,
            status: PrayerStatus.answered,
          ),
          Prayer(
            id: 'r2',
            text: 'Delta answered house',
            createdDate: now,
            status: PrayerStatus.answered,
          ),
        ],
      ),
    );
    when(() => thanksgivingBloc.state).thenReturn(
      ThanksgivingLoaded(
        thanksgivings: [
          Thanksgiving(
            id: 't1',
            text: 'Thankful for sunshine',
            createdDate: now,
          ),
          Thanksgiving(id: 't2', text: 'Thankful for rain', createdDate: now),
        ],
      ),
    );
    when(() => testimonyBloc.state).thenReturn(
      TestimonyLoaded(
        testimonies: [
          Testimony(id: 'm1', text: 'God provided bread', createdDate: now),
          Testimony(id: 'm2', text: 'God opened doors', createdDate: now),
        ],
      ),
    );
    when(() => themeBloc.state).thenReturn(
      ThemeLoaded.withThemeData(
        themeFamily: 'default',
        brightness: Brightness.light,
      ),
    );
  });

  Future<void> pumpPage(
    WidgetTester tester, {
    Size size = const Size(1200, 2400),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    await tester.pumpWidget(
      MultiBlocProvider(
        providers: [
          BlocProvider<PrayerBloc>.value(value: prayerBloc),
          BlocProvider<ThanksgivingBloc>.value(value: thanksgivingBloc),
          BlocProvider<TestimonyBloc>.value(value: testimonyBloc),
          BlocProvider<ThemeBloc>.value(value: themeBloc),
        ],
        child: MaterialApp(theme: ThemeData.light(), home: const PrayersPage()),
      ),
    );
    await tester.pump();
  }

  Future<void> openSearch(WidgetTester tester) async {
    await tester.tap(find.byIcon(Icons.search));
    await tester.pump();
  }

  Future<void> goToTab(WidgetTester tester, int index) async {
    final tabBar = tester.widget<TabBar>(find.byType(TabBar));
    tabBar.controller!.animateTo(index, duration: Duration.zero);
    await tester.pumpAndSettle();
  }

  group('PrayersPage search', () {
    List<String> highlightedWords(WidgetTester tester) {
      final words = <String>[];
      for (final text in tester.widgetList<Text>(find.byType(Text))) {
        final root = text.textSpan;
        if (root is! TextSpan) continue;
        root.visitChildren((span) {
          if (span is TextSpan && span.style?.fontWeight == FontWeight.bold) {
            words.add(span.text!);
          }
          return true;
        });
      }
      return words;
    }

    testWidgets('highlights the matched word on prayer cards', (tester) async {
      await pumpPage(tester);
      await openSearch(tester);
      await tester.enterText(find.byType(TextField), 'HEALING');
      await tester.pump();

      expect(highlightedWords(tester), ['healing']);
    });

    testWidgets('highlights on the answered, thanksgiving and testimony tabs', (
      tester,
    ) async {
      await pumpPage(tester);
      final expected = {
        1: ('answered', 'answered'),
        2: ('sun', 'sun'),
        3: ('bread', 'bread')
      };
      for (final entry in expected.entries) {
        await goToTab(tester, entry.key);
        await openSearch(tester);
        await tester.enterText(find.byType(TextField), entry.value.$1);
        await tester.pump();
        expect(highlightedWords(tester).where((w) => w == entry.value.$2),
            isNotEmpty,
            reason: 'tab ${entry.key}');
      }
    });

    testWidgets('no highlight when the query is empty or cleared', (
      tester,
    ) async {
      await pumpPage(tester);
      expect(highlightedWords(tester), isEmpty);

      await openSearch(tester);
      await tester.enterText(find.byType(TextField), 'healing');
      await tester.pump();
      await tester.tap(find.byIcon(Icons.close));
      await tester.pump();

      expect(highlightedWords(tester), isEmpty);
    });

    testWidgets('search bar is hidden by default, icon is visible', (
      tester,
    ) async {
      await pumpPage(tester);
      expect(find.byIcon(Icons.search), findsOneWidget);
      expect(find.byType(TextField), findsNothing);
    });

    testWidgets('tapping the icon shows a focused search field', (
      tester,
    ) async {
      await pumpPage(tester);
      await openSearch(tester);

      expect(find.byType(TextField), findsOneWidget);
      final editable = tester.state<EditableTextState>(
        find.byType(EditableText),
      );
      expect(editable.widget.focusNode.hasFocus, isTrue);
    });

    testWidgets('close button hides the bar, clears query, restores list', (
      tester,
    ) async {
      await pumpPage(tester);
      await openSearch(tester);
      await tester.enterText(find.byType(TextField), 'healing');
      await tester.pump();
      expect(find.textContaining('Beta family'), findsNothing);

      await tester.tap(find.byIcon(Icons.close));
      await tester.pump();

      expect(find.byType(TextField), findsNothing);
      expect(find.textContaining('Alpha healing'), findsOneWidget);
      expect(find.textContaining('Beta family'), findsOneWidget);
    });

    testWidgets('tapping outside the bar closes it and restores the list', (
      tester,
    ) async {
      await pumpPage(tester);
      await openSearch(tester);
      await tester.enterText(find.byType(TextField), 'healing');
      await tester.pump();

      await tester.tapAt(const Offset(600, 2000));
      await tester.pump();

      expect(find.byType(TextField), findsNothing);
      expect(find.textContaining('Beta family'), findsOneWidget);
    });

    testWidgets('dragging the list does not close the bar or clear the query', (
      tester,
    ) async {
      await pumpPage(tester);
      await openSearch(tester);
      await tester.enterText(find.byType(TextField), 'request');
      await tester.pump();

      await tester.drag(find.byType(ListView).first, const Offset(0, -150));
      await tester.pump();

      expect(find.byType(TextField), findsOneWidget);
      expect(find.textContaining('Beta family'), findsOneWidget);
      expect(find.textContaining('Gamma answered'), findsNothing);
    });

    testWidgets('tapping the search icon while open keeps the query', (
      tester,
    ) async {
      await pumpPage(tester);
      await openSearch(tester);
      await tester.enterText(find.byType(TextField), 'healing');
      await tester.pump();

      await tester.tap(find.byIcon(Icons.search).first);
      await tester.pump();

      expect(find.byType(TextField), findsOneWidget);
      expect(find.textContaining('Beta family'), findsNothing);
    });

    testWidgets('query filters the active prayers list', (tester) async {
      await pumpPage(tester);
      await openSearch(tester);
      await tester.enterText(find.byType(TextField), 'ALPHA request');
      await tester.pump();

      expect(find.textContaining('Alpha healing'), findsOneWidget);
      expect(find.textContaining('Beta family'), findsNothing);
    });

    testWidgets('query filters the answered tab', (tester) async {
      await pumpPage(tester);
      await goToTab(tester, 1);
      await openSearch(tester);
      await tester.enterText(find.byType(TextField), 'house');
      await tester.pump();

      expect(find.textContaining('Delta answered'), findsOneWidget);
      expect(find.textContaining('Gamma answered'), findsNothing);
    });

    testWidgets('query filters the thanksgivings tab', (tester) async {
      await pumpPage(tester);
      await goToTab(tester, 2);
      await openSearch(tester);
      await tester.enterText(find.byType(TextField), 'rain');
      await tester.pump();

      expect(find.textContaining('for rain'), findsOneWidget);
      expect(find.textContaining('sunshine'), findsNothing);
    });

    testWidgets('query filters the testimonies tab', (tester) async {
      await pumpPage(tester);
      await goToTab(tester, 3);
      await openSearch(tester);
      await tester.enterText(find.byType(TextField), 'bread');
      await tester.pump();

      expect(find.textContaining('provided bread'), findsOneWidget);
      expect(find.textContaining('opened doors'), findsNothing);
    });

    testWidgets('shows no-results message instead of empty state', (
      tester,
    ) async {
      await pumpPage(tester);
      await openSearch(tester);
      await tester.enterText(find.byType(TextField), 'zzzz');
      await tester.pump();

      expect(find.text('prayer.no_search_results'), findsOneWidget);
      expect(find.text('prayer.no_active_prayers_title'), findsNothing);
    });

    testWidgets('no-results message also appears on the testimonies tab', (
      tester,
    ) async {
      await pumpPage(tester);
      await goToTab(tester, 3);
      await openSearch(tester);
      await tester.enterText(find.byType(TextField), 'zzzz');
      await tester.pump();

      expect(find.text('prayer.no_search_results'), findsOneWidget);
      expect(find.text('testimony.no_testimonies_title'), findsNothing);
    });

    testWidgets('empty tab without a query keeps the original empty state', (
      tester,
    ) async {
      when(() => prayerBloc.state).thenReturn(PrayerLoaded(prayers: []));
      await pumpPage(tester);

      expect(find.text('prayer.no_active_prayers_title'), findsOneWidget);
      expect(find.text('prayer.no_search_results'), findsNothing);
    });

    testWidgets('switching tabs closes the bar and clears the query', (
      tester,
    ) async {
      await pumpPage(tester);
      await openSearch(tester);
      await tester.enterText(find.byType(TextField), 'healing');
      await tester.pump();

      await goToTab(tester, 2);

      expect(find.byType(TextField), findsNothing);
      expect(find.textContaining('sunshine'), findsOneWidget);
      expect(find.textContaining('for rain'), findsOneWidget);

      await goToTab(tester, 0);
      expect(find.textContaining('Beta family'), findsOneWidget);
    });
  });

  group('PrayersPage search field decoration', () {
    testWidgets('uses the shared search decoration', (tester) async {
      await pumpPage(tester);
      await openSearch(tester);

      final field = find.byType(TextField);
      final actual = tester.widget<TextField>(field).decoration!;
      final shared = buildSearchInputDecoration(
        tester.element(field),
        hintText: actual.hintText!,
      );

      expect(actual.filled, shared.filled);
      expect(actual.fillColor, shared.fillColor);
      expect(actual.enabledBorder, shared.enabledBorder);
      expect(actual.focusedBorder, shared.focusedBorder);
    });
  });

  group('PrayersPage search in a short viewport', () {
    // App bar (kToolbarHeight) + a 100px body, below the compact threshold.
    const shortLandscape = Size(872, 100 + kToolbarHeight);

    void closeSearchBar(WidgetTester tester) => tester
        .widget<CollapsibleSearchBar>(find.byType(CollapsibleSearchBar))
        .onClose();

    testWidgets('opening search does not overflow and hides the tab strip', (
      tester,
    ) async {
      await pumpPage(tester, size: shortLandscape);
      await openSearch(tester);

      expect(tester.takeException(), isNull);
      expect(find.byType(TextField), findsOneWidget);
      expect(find.byType(TabBar), findsNothing);
    });

    testWidgets('closing search restores the tab strip', (tester) async {
      await pumpPage(tester, size: shortLandscape);
      await openSearch(tester);
      closeSearchBar(tester);
      await tester.pump();

      expect(tester.takeException(), isNull);
      expect(find.byType(TabBar), findsOneWidget);
    });

    testWidgets('normal height keeps the tab strip while searching', (
      tester,
    ) async {
      await pumpPage(tester);
      await openSearch(tester);

      expect(tester.takeException(), isNull);
      expect(find.byType(TextField), findsOneWidget);
      expect(find.byType(TabBar), findsOneWidget);
    });

    testWidgets('selected tab survives hiding the tab strip', (tester) async {
      await pumpPage(tester, size: shortLandscape);
      await goToTab(tester, 2);
      final controller = tester.widget<TabBar>(find.byType(TabBar)).controller!;
      await openSearch(tester);
      expect(find.byType(TabBar), findsNothing);
      closeSearchBar(tester);
      await tester.pump();

      expect(controller.index, 2);
      expect(find.byType(TabBar), findsOneWidget);
    });

    testWidgets('keyboard inset alone shrinks the body and hides the strip', (
      tester,
    ) async {
      // Tall enough on its own; only the keyboard leaves a 100px body.
      const size = Size(872, 400);
      await pumpPage(tester, size: size);
      tester.view.viewInsets = FakeViewPadding(
        bottom: size.height - kToolbarHeight - 100,
      );
      addTearDown(tester.view.resetViewInsets);
      await openSearch(tester);
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.byType(TabBar), findsNothing);
    });
  });
}
