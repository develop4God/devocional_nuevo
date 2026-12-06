@Tags(['unit', 'widgets'])
library;

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:devocional_nuevo/widgets/feature_hints/label_track.dart';

Map<String, dynamic> _prop(Object k, {bool animated = false}) => {
      'a': animated ? 1 : 0,
      'k': k,
    };

Map<String, dynamic> _ks({Object? p, Object? o, Object? s}) => {
      'p': p ?? _prop([0, 0, 0]),
      'o': o ?? _prop(100),
      's': s ?? _prop([100, 100, 100]),
    };

Map<String, dynamic> _text(
  int ind, {
  Map<String, dynamic>? ks,
  int? parent,
  String key = 'k.a',
  num bw = 60,
}) =>
    {
      'ind': ind,
      'ty': 5,
      'nm': 'txt_$ind',
      'bw': bw,
      'ks': ks ?? _ks(),
      if (parent != null) 'parent': parent,
      't': {
        'd': {
          'k': [
            {
              't': 0,
              's': {
                't': key,
                's': 10,
                'f': 'Roboto-Bold',
                'fc': [0.0, 0.5, 1.0],
              },
            },
          ],
        },
      },
    };

Map<String, dynamic> _shape(int ind, {Map<String, dynamic>? ks}) => {
      'ind': ind,
      'ty': 4,
      'nm': 'parent',
      'ks': ks ?? _ks(),
    };

LabelTrack _track(List<Map<String, dynamic>> layers, {int op = 100}) =>
    LabelTrack.parse(jsonEncode({'op': op, 'layers': layers}));

void main() {
  test('only text layers become labels, with key, size, weight and box', () {
    final t = _track([_shape(1), _text(2, key: 'prayer.prayers', bw: 68)]);
    expect(t.labels, hasLength(1));
    final l = t.labels.single;
    expect(l.key, 'prayer.prayers');
    expect(l.fontSize, 10);
    expect(l.bold, isTrue);
    expect(l.boxWidth, 68);
  });

  test('static position and opacity', () {
    final t = _track([
      _text(
        1,
        ks: _ks(p: _prop([50, 80, 0]), o: _prop(60)),
      ),
    ]);
    final s = t.labels.single.stateAt(0.5);
    expect((s.dx, s.dy), (50, 80));
    expect(s.opacity, closeTo(0.6, 1e-9));
    expect(s.scale, (1.0, 1.0));
  });

  test('hold keyframes step instead of interpolating', () {
    final t = _track([
      _text(
        1,
        ks: _ks(
          p: _prop([
            {
              't': 0,
              's': [0, 0, 0],
              'h': 1,
            },
            {
              't': 50,
              's': [100, 0, 0],
            },
          ], animated: true),
        ),
      ),
    ]);
    final l = t.labels.single;
    expect(l.stateAt(0.25).dx, 0); // frame 25, still held
    expect(l.stateAt(0.5).dx, 100);
  });

  test('eased keyframes hit their endpoints and move monotonically', () {
    final kf = [
      {
        't': 0,
        's': [0, 0, 0],
        'i': {
          'x': [0.22],
          'y': [1],
        },
        'o': {
          'x': [0.36],
          'y': [0],
        },
      },
      {
        't': 100,
        's': [100, 0, 0],
      },
    ];
    final l =
        _track([_text(1, ks: _ks(p: _prop(kf, animated: true)))]).labels.single;
    expect(l.stateAt(0).dx, closeTo(0, 1e-6));
    expect(l.stateAt(1).dx, closeTo(100, 1e-6));
    var prev = -1.0;
    for (var i = 0; i <= 20; i++) {
      final x = l.stateAt(i / 20).dx;
      expect(x, greaterThanOrEqualTo(prev));
      prev = x;
    }
    expect(l.stateAt(0.5).dx, greaterThan(50)); // ease-out is front-loaded
  });

  test('parent position and scale are applied to the child', () {
    final t = _track([
      _shape(
        1,
        ks: _ks(p: _prop([200, 355, 0]), s: _prop([50, 50, 100])),
      ),
      _text(2, parent: 1, ks: _ks(p: _prop([-75, 50, 0]))),
    ]);
    final s = t.labels.single.stateAt(0);
    expect(s.dx, 200 + -75 * 0.5);
    expect(s.dy, 355 + 50 * 0.5);
    expect(s.scale, (0.5, 0.5));
  });

  test('animated parent moves the child over time', () {
    final t = _track([
      _shape(
        1,
        ks: _ks(
          p: _prop([
            {
              't': 0,
              's': [0, 0, 0],
              'h': 1,
            },
            {
              't': 50,
              's': [0, 48, 0],
              'h': 1,
            },
          ], animated: true),
        ),
      ),
      _text(2, parent: 1, ks: _ks(p: _prop([10, 100, 0]))),
    ]);
    final l = t.labels.single;
    expect(l.stateAt(0.1).dy, 100);
    expect(l.stateAt(0.6).dy, 148);
  });

  test('opacity keyframes are read as percent', () {
    final l = _track([
      _text(
        1,
        ks: _ks(
          o: _prop([
            {
              't': 0,
              's': [0],
              'h': 1,
            },
            {
              't': 50,
              's': [100],
              'h': 1,
            },
          ], animated: true),
        ),
      ),
    ]).labels.single;
    expect(l.stateAt(0.1).opacity, 0);
    expect(l.stateAt(0.7).opacity, 1);
  });

  test('progress outside 0..1 is clamped', () {
    final l = _track([
      _text(1, ks: _ks(p: _prop([5, 6, 0]))),
    ]).labels.single;
    expect(l.stateAt(-1).dx, 5);
    expect(l.stateAt(7).dy, 6);
  });

  test('malformed input yields no labels instead of throwing', () {
    expect(LabelTrack.parse('not json').labels, isEmpty);
    expect(LabelTrack.parse('{"layers": 3}').labels, isEmpty);
  });

  test('dangling parent is ignored', () {
    final t = _track([
      _text(1, parent: 99, ks: _ks(p: _prop([1, 2, 0]))),
    ]);
    expect(t.labels.single.stateAt(0).dx, 1);
  });
}
