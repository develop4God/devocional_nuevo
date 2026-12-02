@Tags(['unit', 'widgets'])
library;

import 'package:devocional_nuevo/models/devocional_model.dart';
import 'package:devocional_nuevo/models/share_card_content.dart';
import 'package:devocional_nuevo/services/i_share_image_service.dart';
import 'package:devocional_nuevo/services/service_locator.dart';
import 'package:devocional_nuevo/utils/devotional_share_helper.dart';
import 'package:devocional_nuevo/widgets/devotional_share_flow.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

import '../../helpers/test_helpers.dart';

class FakeShareService implements IShareImageService {
  final List<String> texts = [];
  final List<ShareCardContent> cards = [];
  final List<String> captions = [];
  final List<String> fallbackTexts = [];

  @override
  Future<void> shareText(String text) async => texts.add(text);

  @override
  Future<void> shareCard(
    BuildContext context,
    ShareCardContent content, {
    required String caption,
    required String fallbackText,
  }) async {
    cards.add(content);
    captions.add(caption);
    fallbackTexts.add(fallbackText);
  }
}

void main() {
  late FakeShareService fake;
  final devocional = Devocional(
    id: 'd1',
    versiculo: 'John 3:16',
    reflexion: 'A reflection',
    paraMeditar: [],
    oracion: 'A prayer',
    date: DateTime(2026, 1, 1),
    imageUrl: 'https://x/devotional.jpg',
  );

  setUpAll(() => initializeDateFormatting('en'));

  setUp(() async {
    await registerTestServices();
    fake = FakeShareService();
    ServiceLocator().unregister<IShareImageService>();
    ServiceLocator().registerSingleton<IShareImageService>(fake);
  });

  Future<void> openFlow(
    WidgetTester tester, {
    String? imageUrl,
    ThemeData? theme,
    DateTime? today,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: theme,
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => DevotionalShareFlow.show(
                context,
                devocional,
                imageUrl: imageUrl,
                today: today,
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  testWidgets('text option shares the full caption without a card', (
    tester,
  ) async {
    await openFlow(tester);
    await tester.tap(find.text('📝'));
    await tester.pumpAndSettle();

    expect(fake.texts,
        [DevotionalShareHelper.generarTextoParaCompartir(devocional)]);
    expect(fake.cards, isEmpty);
  });

  testWidgets('image option shares a mapped card with the full text as caption',
      (
    tester,
  ) async {
    await openFlow(tester, imageUrl: 'https://x/hero.jpg');
    await tester.tap(find.text('🖼️'));
    await tester.pumpAndSettle();

    expect(fake.cards.single.primaryText, 'John 3:16');
    expect(fake.cards.single.imageUrl, 'https://x/hero.jpg');
    expect(
      fake.captions.single,
      DevotionalShareHelper.generarTextoParaCompartir(
        devocional,
        includeVerse: false,
      ),
    );
    expect(fake.captions.single, isNot(contains('John 3:16')));
    // When the card cannot be made, the user still gets the verse.
    expect(
      fake.fallbackTexts.single,
      DevotionalShareHelper.generarTextoParaCompartir(devocional),
    );
    expect(fake.fallbackTexts.single, contains('John 3:16'));
    expect(fake.texts, isEmpty);
  });

  testWidgets('image card takes its accent from the app theme', (
    tester,
  ) async {
    final theme = ThemeData(
      colorScheme: const ColorScheme.light(
        primary: Color(0xFF00838F),
        secondary: Color(0xFF18FFFF),
      ),
    );
    await openFlow(tester, theme: theme);
    await tester.tap(find.text('🖼️'));
    await tester.pumpAndSettle();

    expect(fake.cards.single.accentColor, const Color(0xFF00838F));
  });

  testWidgets('card header shows the user date, not the devotional date', (
    tester,
  ) async {
    await openFlow(tester, today: DateTime(2026, 12, 2));
    await tester.tap(find.text('🖼️'));
    await tester.pumpAndSettle();

    final date = fake.cards.single.headerSubLabel;
    expect(date, contains('December'));
    expect(date, isNot(contains('January')));
  });

  testWidgets('card advertises Google Play on Android', (tester) async {
    await openFlow(tester, theme: ThemeData(platform: TargetPlatform.android));
    await tester.tap(find.text('🖼️'));
    await tester.pumpAndSettle();

    expect(fake.cards.single.footerRightStore, ShareStore.googlePlay);
    expect(fake.cards.single.footerRight, 'Google Play');
  });

  testWidgets('card advertises the App Store on iOS', (tester) async {
    await openFlow(tester, theme: ThemeData(platform: TargetPlatform.iOS));
    await tester.tap(find.text('🖼️'));
    await tester.pumpAndSettle();

    expect(fake.cards.single.footerRightStore, ShareStore.appStore);
    expect(fake.cards.single.footerRight, 'App Store');
  });

  testWidgets('dismissing the sheet shares nothing', (tester) async {
    await openFlow(tester);
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();

    expect(fake.texts, isEmpty);
    expect(fake.cards, isEmpty);
  });
}
