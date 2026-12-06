@Tags(['unit', 'widgets'])
library;

import 'dart:convert';
import 'dart:io';

import 'package:devocional_nuevo/widgets/feature_hints/feature_hint_animation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lottie/lottie.dart';

Widget _host(Widget child) => MaterialApp(
      home: Scaffold(body: Center(child: child)),
    );

String _fixture(String name) =>
    File('test/fixtures/feature_hints/1.19.0/$name').readAsStringSync();

void main() {
  const animations = ['share_as_image.json', 'search_all_tabs.json'];

  for (final name in animations) {
    testWidgets('$name loads from its JSON source and shows the caption', (
      tester,
    ) async {
      await tester.pumpWidget(
        _host(FeatureHintAnimation(source: _fixture(name), caption: 'Caption')),
      );
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(Lottie), findsOneWidget);
      expect(find.text('Caption'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  for (final name in animations) {
    test('$name parses in Flutter lottie with the expected 6 s length',
        () async {
      final composition = await LottieComposition.fromBytes(
        utf8.encode(_fixture(name)),
      );
      expect(composition.duration, const Duration(seconds: 6));
      expect(composition.bounds.width, 400);
    });
  }

  testWidgets('broken source falls back to the caption only (no crash)', (
    tester,
  ) async {
    await tester.pumpWidget(
      _host(
        const FeatureHintAnimation(source: 'not json', caption: 'Still here'),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Still here'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('empty caption renders no Text widget', (tester) async {
    await tester.pumpWidget(
      _host(
        FeatureHintAnimation(
          source: _fixture('share_as_image.json'),
          caption: '',
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(Text), findsNothing);
  });

  testWidgets('animation box takes exactly the requested height', (
    tester,
  ) async {
    await tester.pumpWidget(
      _host(
        FeatureHintAnimation(
          source: _fixture('share_as_image.json'),
          caption: '',
          height: 123,
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.getSize(find.byType(FittedBox)).height, 123);
  });
}
