@Tags(['unit', 'utils'])
library;

import 'package:devocional_nuevo/models/devocional_model.dart';
import 'package:devocional_nuevo/utils/devotional_share_card_mapper.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/test_helpers.dart';

void main() {
  setUp(registerTestServices);

  Devocional build({String reflexion = 'Reflection', String? imageUrl}) =>
      Devocional(
        id: 'd',
        versiculo: 'John 3:16',
        reflexion: reflexion,
        paraMeditar: [],
        oracion: 'p',
        date: DateTime(2026, 1, 1),
        imageUrl: imageUrl,
      );

  test('maps verse, reflection, date and image', () {
    final c = DevotionalShareCardMapper.map(
      build(imageUrl: 'https://x/y.jpg'),
      dateLabel: 'Jan 1',
      imageUrl: 'https://x/y.jpg',
    );
    expect(c.primaryText, 'John 3:16');
    expect(c.secondaryText, 'Reflection');
    expect(c.secondaryLabel, isNotNull);
    expect(c.headerLabel, contains('Jan 1'));
    expect(c.imageUrl, 'https://x/y.jpg');
    expect(c.footerLeft, isNotEmpty);
    expect(c.footerRight, isNotEmpty);
  });

  test('null imageUrl stays null', () {
    final c = DevotionalShareCardMapper.map(build(), dateLabel: 'Jan 1');
    expect(c.imageUrl, isNull);
  });

  test('empty reflection drops the secondary section', () {
    final c = DevotionalShareCardMapper.map(
      build(reflexion: '  '),
      dateLabel: 'Jan 1',
    );
    expect(c.secondaryText, isNull);
    expect(c.secondaryLabel, isNull);
  });

  test('explicit imageUrl wins over the devotional imageUrl', () {
    final c = DevotionalShareCardMapper.map(
      build(imageUrl: 'https://x/devotional.jpg'),
      dateLabel: 'Jan 1',
      imageUrl: 'https://x/hero.jpg',
    );
    expect(c.imageUrl, 'https://x/hero.jpg');
  });

  test('falls back to the devotional imageUrl when none is given', () {
    final c = DevotionalShareCardMapper.map(
      build(imageUrl: 'https://x/devotional.jpg'),
      dateLabel: 'Jan 1',
    );
    expect(c.imageUrl, 'https://x/devotional.jpg');
  });

  test('secondary label has no trailing colon', () {
    final c = DevotionalShareCardMapper.map(build(), dateLabel: 'Jan 1');
    expect(c.secondaryLabel, isNot(endsWith(':')));
    expect(c.secondaryLabel, isNot(endsWith('\uFF1A')));
  });

  test('text direction defaults to ltr and can be set to rtl', () {
    final ltr = DevotionalShareCardMapper.map(build(), dateLabel: 'd');
    final rtl = DevotionalShareCardMapper.map(
      build(),
      dateLabel: 'd',
      textDirection: TextDirection.rtl,
    );
    expect(ltr.textDirection, TextDirection.ltr);
    expect(rtl.textDirection, TextDirection.rtl);
  });

  test('empty verse is passed through without throwing', () {
    final c = DevotionalShareCardMapper.map(
      Devocional(
        id: 'd',
        versiculo: '',
        reflexion: 'r',
        paraMeditar: [],
        oracion: 'p',
        date: DateTime(2026, 1, 1),
      ),
      dateLabel: 'd',
    );
    expect(c.primaryText, isEmpty);
  });
}
