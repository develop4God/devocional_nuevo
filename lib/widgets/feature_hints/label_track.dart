import 'dart:convert';
import 'dart:ui' show Color;

/// Where a label is, at one moment of the animation, in canvas units.
class LabelState {
  const LabelState(this.dx, this.dy, this.opacity, this.scale);

  final double dx;
  final double dy;
  final double opacity;
  final (double, double) scale;
}

/// A Lottie text layer, read straight from the animation JSON so an overlay
/// `Text` can follow exactly the same keyframes (position, scale, opacity and
/// the parent chain) as the layer Lottie would have drawn itself.
class HintLabel {
  HintLabel._({
    required this.key,
    required this.fontSize,
    required this.bold,
    required this.boxWidth,
    required this.color,
    required this.op,
    required Map<String, dynamic> layer,
    required Map<int, Map<String, dynamic>> byIndex,
  })  : _layer = layer,
        _byIndex = byIndex;

  /// i18n key held by the layer (e.g. `prayer.prayers`).
  final String key;
  final double fontSize;
  final bool bold;

  /// Width in canvas units the label must fit in.
  final double boxWidth;
  final Color color;
  final double op;
  final Map<String, dynamic> _layer;
  final Map<int, Map<String, dynamic>> _byIndex;

  /// State at [progress] (0..1 of the whole loop).
  LabelState stateAt(double progress) {
    final frame = progress.clamp(0.0, 1.0) * op;
    var (x, y) = _position(_layer, frame);
    var (sx, sy) = _scale(_layer, frame);
    var parent = _layer['parent'];
    for (var depth = 0; parent is int && depth < 10; depth++) {
      final p = _byIndex[parent];
      if (p == null) break;
      final (px, py) = _position(p, frame);
      final (psx, psy) = _scale(p, frame);
      x = px + x * psx;
      y = py + y * psy;
      sx *= psx;
      sy *= psy;
      parent = p['parent'];
    }
    final opacity = _value(_ks(_layer)['o'], frame).first / 100;
    return LabelState(x, y, opacity.clamp(0.0, 1.0), (sx, sy));
  }

  static Map<String, dynamic> _ks(Map<String, dynamic> layer) =>
      (layer['ks'] as Map).cast<String, dynamic>();

  static (double, double) _position(Map<String, dynamic> l, double frame) {
    final v = _value(_ks(l)['p'], frame);
    return (v[0], v.length > 1 ? v[1] : 0);
  }

  static (double, double) _scale(Map<String, dynamic> l, double frame) {
    final v = _value(_ks(l)['s'], frame);
    return (v[0] / 100, (v.length > 1 ? v[1] : v[0]) / 100);
  }

  static List<double> _toList(Object? v) => v is List
      ? [for (final n in v) (n as num).toDouble()]
      : [(v as num).toDouble()];

  /// Evaluates a Lottie property (static value or keyframes) at [frame].
  static List<double> _value(Object? prop, double frame) {
    final k = (prop as Map)['k'];
    final animated = k is List && k.isNotEmpty && k.first is Map;
    if (!animated) return _toList(k);
    final kfs = [for (final e in k) (e as Map).cast<String, dynamic>()];
    final first = kfs.first;
    if (frame <= (first['t'] as num)) return _toList(first['s']);
    for (var i = 0; i < kfs.length - 1; i++) {
      final a = kfs[i];
      final b = kfs[i + 1];
      final t0 = (a['t'] as num).toDouble();
      final t1 = (b['t'] as num).toDouble();
      if (frame >= t1) continue;
      final from = _toList(a['s']);
      if (a['h'] == 1) return from;
      final to = _toList(b['s']);
      final eased = _ease(
        (frame - t0) / (t1 - t0),
        a['o'] as Map?,
        a['i'] as Map?,
      );
      return [
        for (var d = 0; d < from.length; d++)
          from[d] + (to[d] - from[d]) * eased,
      ];
    }
    return _toList(kfs.last['s']);
  }

  static double _handle(Map? h, String axis, double fallback) {
    final v = h?[axis];
    return v is List && v.isNotEmpty ? (v.first as num).toDouble() : fallback;
  }

  /// Cubic-bezier easing through (0,0) (o) (i) (1,1), solved by bisection.
  static double _ease(double t, Map? out, Map? inn) {
    final x1 = _handle(out, 'x', 0.0), y1 = _handle(out, 'y', 0.0);
    final x2 = _handle(inn, 'x', 1.0), y2 = _handle(inn, 'y', 1.0);
    double bez(double u, double a, double b) =>
        3 * (1 - u) * (1 - u) * u * a + 3 * (1 - u) * u * u * b + u * u * u;
    var lo = 0.0, hi = 1.0;
    for (var n = 0; n < 40; n++) {
      final mid = (lo + hi) / 2;
      if (bez(mid, x1, x2) < t) {
        lo = mid;
      } else {
        hi = mid;
      }
    }
    return bez((lo + hi) / 2, y1, y2);
  }
}

/// All text layers of one animation plus its canvas size.
class LabelTrack {
  const LabelTrack._(this.labels, this.width, this.height);

  static const empty = LabelTrack._([], 400, 500);

  final List<HintLabel> labels;
  final double width;
  final double height;

  /// Parses an animation JSON. Anything malformed yields no labels: a hint
  /// animation must never break the screen.
  factory LabelTrack.parse(String source) {
    try {
      final doc = (jsonDecode(source) as Map).cast<String, dynamic>();
      final layers = [
        for (final l in doc['layers'] as List)
          (l as Map).cast<String, dynamic>(),
      ];
      final byIndex = {
        for (final l in layers)
          if (l['ind'] is int) l['ind'] as int: l,
      };
      final op = (doc['op'] as num).toDouble();
      final labels = <HintLabel>[];
      for (final l in layers.where((l) => l['ty'] == 5)) {
        final d = ((((l['t'] as Map)['d'] as Map)['k'] as List).first
            as Map)['s'] as Map;
        final fc =
            (d['fc'] as List?)?.map((n) => (n as num).toDouble()).toList();
        labels.add(
          HintLabel._(
            key: d['t'] as String,
            fontSize: (d['s'] as num).toDouble(),
            bold: '${d['f']}'.toLowerCase().contains('bold'),
            boxWidth: ((l['bw'] ?? 80) as num).toDouble(),
            color: fc == null || fc.length < 3
                ? const Color(0xFF000000)
                : Color.from(alpha: 1, red: fc[0], green: fc[1], blue: fc[2]),
            op: op,
            layer: l,
            byIndex: byIndex,
          ),
        );
      }
      return LabelTrack._(
        labels,
        ((doc['w'] ?? 400) as num).toDouble(),
        ((doc['h'] ?? 500) as num).toDouble(),
      );
    } catch (_) {
      return empty;
    }
  }
}
