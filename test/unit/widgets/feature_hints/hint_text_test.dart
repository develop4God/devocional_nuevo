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

/// Nested i18n lookup over a decoded app locale file; echoes the key when
/// missing, like the app's LocalizationService.
String _lookup(Map<String, dynamic> json, String key) {
  Object? node = json;
  for (final part in key.split('.')) {
    if (node is! Map) return key;
    node = node[part];
  }
  return node is String ? node : key;
}

const _locales = ['es', 'en', 'ar', 'de', 'fil', 'fr', 'hi', 'ja', 'pt', 'zh'];
const _animationKeys = [
  'prayer.prayers',
  'prayer.active',
  'prayer.answered_prayers',
  'thanksgiving.thanksgivings',
  'testimony.testimonies',
  'devotionals.share_devotional',
  'tooltips.share_as_text',
  'tooltips.share_as_image',
  'prayer.search_hint',
];

/// Lets the Lottie composition load and the label track settle.
Future<void> _loaded(WidgetTester tester) async {
  await tester.runAsync(() => Future<void>.delayed(const Duration(seconds: 1)));
  await tester.pump(const Duration(milliseconds: 100));
  await tester.pump(const Duration(milliseconds: 100));
}

void main() {
  group('all 10 languages', () {
    for (final locale in _locales) {
      test('$locale resolves every animation and caption key', () {
        final strings = jsonDecode(
          File('i18n/$locale.json').readAsStringSync(),
        ) as Map<String, dynamic>;
        for (final key in _animationKeys) {
          expect(
            _lookup(strings, key),
            isNot(key),
            reason: '$locale is missing $key',
          );
        }
      });
    }
  });

  group('resolveHintText', () {
    test('returns the translation of the key', () {
      expect(resolveHintText('a.b', (k) => 'T:$k'), 'T:a.b');
    });

    test('hides the label when the key is missing (translator echoes key)', () {
      expect(resolveHintText('a.b', (k) => k), '');
    });

    test(
      'hides Arabic-script text: lottie paints per character, no shaping',
      () {
        expect(resolveHintText('k', (_) => 'صلوات'), '');
      },
    );

    test('keeps scripts that survive per-character painting', () {
      expect(resolveHintText('k', (_) => 'प्रार्थनाएँ'), 'प्रार्थनाएँ');
      expect(resolveHintText('k', (_) => '祈り'), '祈り');
    });

    test('hides the label when the translator throws', () {
      expect(resolveHintText('a.b', (_) => throw StateError('boom')), '');
    });
  });

  group('hintTextStyle', () {
    test('keeps weight but not a font family, so the app font is used', () {
      final s = hintTextStyle(
        LottieFontStyle(fontFamily: 'Roboto', style: 'Bold'),
      );
      expect(s.fontFamily, isNull);
      expect(s.fontWeight, FontWeight.w600);
    });

    test('regular style has no explicit weight', () {
      final s = hintTextStyle(
        LottieFontStyle(fontFamily: 'Roboto', style: 'Regular'),
      );
      expect(s.fontWeight, isNull);
    });
  });

  group('FeatureHintAnimation localization', () {
    final searchSource = _fixture('search_all_tabs.json');
    final shareSource = _fixture('share_as_image.json');

    for (final entry in {
      'es': {
        'prayer.prayers': 'Oraciones',
        'prayer.active': 'Activas',
        'prayer.answered_prayers': 'Respondidas',
        'thanksgiving.thanksgivings': 'Agradecimientos',
        'testimony.testimonies': 'Testimonios',
      },
      'en': {
        'prayer.prayers': 'Prayers',
        'prayer.active': 'Active',
        'prayer.answered_prayers': 'Answered',
        'thanksgiving.thanksgivings': 'Thanksgivings',
        'testimony.testimonies': 'Testimonies',
      },
    }.entries) {
      testWidgets('${entry.key}: every tab label is requested and resolved', (
        tester,
      ) async {
        final requested = <String>{};
        final shown = <String>{};
        await tester.pumpWidget(
          _host(
            FeatureHintAnimation(
              source: searchSource,
              caption: 'c',
              translate: (k) {
                requested.add(k);
                final v = entry.value[k] ?? k;
                shown.add(v);
                return v;
              },
            ),
          ),
        );
        await _loaded(tester);
        expect(requested, entry.value.keys.toSet());
        expect(shown, entry.value.values.toSet());
      });
    }

    testWidgets('share_as_image requests the share sheet keys', (tester) async {
      final requested = <String>{};
      await tester.pumpWidget(
        _host(
          FeatureHintAnimation(
            source: shareSource,
            caption: 'c',
            translate: (k) {
              requested.add(k);
              return 'T';
            },
          ),
        ),
      );
      await _loaded(tester);
      expect(requested, {
        'devotionals.share_devotional',
        'tooltips.share_as_text',
        'tooltips.share_as_image',
      });
    });

    const arabic = {
      'prayer.prayers': 'صلوات',
      'prayer.active': 'نشطة',
      'prayer.answered_prayers': 'مُستجابة',
      'thanksgiving.thanksgivings': 'الشكر',
      'testimony.testimonies': 'شهادات',
      'devotionals.share_devotional': 'مشاركة التأمل',
      'tooltips.share_as_text': 'نص فقط',
      'tooltips.share_as_image': 'مع صورة',
    };

    for (final name in ['search_all_tabs.json', 'share_as_image.json']) {
      testWidgets('$name: Arabic labels are real right-to-left Text widgets', (
        tester,
      ) async {
        await tester.pumpWidget(
          _host(
            FeatureHintAnimation(
              source: _fixture(name),
              caption: 'c',
              translate: (k) => arabic[k] ?? k,
            ),
          ),
        );
        await _loaded(tester);
        final overlays = find.byWidgetPredicate(
          (w) => w is Text && arabic.values.contains(w.data),
        );
        expect(overlays, findsWidgets);
        for (final e in overlays.evaluate()) {
          expect((e.widget as Text).textDirection, TextDirection.rtl);
        }
      });
    }

    testWidgets('Latin labels are drawn by Lottie, not as overlays', (
      tester,
    ) async {
      await tester.pumpWidget(
        _host(
          FeatureHintAnimation(
            source: searchSource,
            caption: 'c',
            translate: (k) => 'Prayers',
          ),
        ),
      );
      await _loaded(tester);
      expect(find.text('Prayers'), findsNothing);
    });

    testWidgets('overlay follows the animation (moves between frames)', (
      tester,
    ) async {
      await tester.pumpWidget(
        _host(
          FeatureHintAnimation(
            source: searchSource,
            caption: 'c',
            translate: (k) => arabic[k] ?? k,
          ),
        ),
      );
      await _loaded(tester);
      final label = find.text('صلوات').first;
      final y0 = tester.getTopLeft(label).dy;
      await tester.pump(const Duration(milliseconds: 3000)); // tabs pushed down
      expect(tester.getTopLeft(label).dy, greaterThan(y0 + 5));
    });

    testWidgets('no translate callback: text-free asset still renders', (
      tester,
    ) async {
      await tester.pumpWidget(
        _host(FeatureHintAnimation(source: shareSource, caption: 'c')),
      );
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(Lottie), findsOneWidget);
    });
  });
}
