import 'dart:math' as math;
import 'dart:ui' show Color;

import 'package:flutter/foundation.dart';

import 'tokens.dart';

@immutable
class ContrastLayer {
  const ContrastLayer(this.key, [this.alpha = 1, this.mix]);

  final String key;
  final double alpha;

  /// Tints [key] toward another token by a fraction before painting, as `Color.lerp` does.
  final (String, double)? mix;

  Color color(ThemeTokens t) => switch (mix) {
    (final k, final f) => Color.lerp(t.color(key), t.color(k), f)!,
    null => t.color(key),
  };

  Map<String, Object> toJson() => {
    'key': key,
    'alpha': alpha,
    if (mix case (final k, final f)) 'mix': {'key': k, 't': f},
  };
}

/// Text or a UI part ([fg]) over [layers] painted back to front on the opaque [base].
@immutable
class ContrastPair {
  const ContrastPair(
    this.label, {
    required this.fg,
    required this.base,
    this.layers = const [],
    this.min = textContrast,
  });

  final String label;
  final ContrastLayer fg;
  final String base;
  final List<ContrastLayer> layers;
  final double min;

  Iterable<String> get keys => [
    fg.key,
    ?fg.mix?.$1,
    base,
    for (final l in layers) ...[l.key, ?l.mix?.$1],
  ];

  (Color, Color) painted(ThemeTokens t) {
    var under = _over(t.color(base).withValues(alpha: 1), 1, (0, 0, 0));
    for (final l in layers) {
      under = _over(l.color(t), l.alpha, under);
    }
    final fgc = _over(fg.color(t), fg.alpha, under);
    Color c(_Rgb v) => Color.from(alpha: 1, red: v.$1, green: v.$2, blue: v.$3);
    return (c(fgc), c(under));
  }

  double ratio(ThemeTokens t) => compositeRatio(
    t.color(base),
    [for (final l in layers) (l.color(t), l.alpha)],
    (fg.color(t), fg.alpha),
  );

  Map<String, Object> toJson() => {
    'label': label,
    'fg': fg.toJson(),
    if (layers.isNotEmpty) 'layers': [for (final l in layers) l.toJson()],
    'base': base,
    'min': min,
  };
}

const textContrast = 4.5;
const uiContrast = 3.0;

typedef _Rgb = (double, double, double);

_Rgb _over(Color c, double alpha, _Rgb under) {
  final a = c.a * alpha;
  return (
    c.r * a + under.$1 * (1 - a),
    c.g * a + under.$2 * (1 - a),
    c.b * a + under.$3 * (1 - a),
  );
}

double _luminance(_Rgb c) {
  double lin(double v) =>
      v <= .04045 ? v / 12.92 : math.pow((v + .055) / 1.055, 2.4).toDouble();
  return .2126 * lin(c.$1) + .7152 * lin(c.$2) + .0722 * lin(c.$3);
}

/// WCAG 2 contrast of [fg] over [layers] painted on [base]. A translucent base may be shown opaque or over
/// anything, so it is judged at the worst of opaque, over black and over white.
double compositeRatio(
  Color base,
  List<(Color, double)> layers,
  (Color, double) fg,
) {
  var worst = double.infinity;
  for (final under0 in [
    _over(base.withValues(alpha: 1), 1, (0, 0, 0)),
    if (base.a < 1) ...[_over(base, 1, (0, 0, 0)), _over(base, 1, (1, 1, 1))],
  ]) {
    var under = under0;
    for (final (c, a) in layers) {
      under = _over(c, a, under);
    }
    final a = _luminance(_over(fg.$1, fg.$2, under));
    final b = _luminance(under);
    worst = math.min(worst, (math.max(a, b) + .05) / (math.min(a, b) + .05));
  }
  return worst;
}

/// Truncated so a failing ratio never displays as passing.
String formatRatio(double r) => ((r * 100).floor() / 100).toStringAsFixed(2);

@immutable
class ContrastResult {
  const ContrastResult(this.pair, this.ratio, this.tokens);

  final ContrastPair pair;
  final double ratio;

  final ThemeTokens tokens;

  bool get passes => ratio >= pair.min;

  @override
  String toString() =>
      '${pair.label} is ${formatRatio(ratio)}:1, needs ${_min(pair.min)}';
}

String _min(double m) =>
    m == m.truncateToDouble() ? m.toInt().toString() : m.toString();

List<ContrastResult> checkContrast(List<ContrastPair> pairs, ThemeTokens t) => [
  for (final p in pairs) ContrastResult(p, p.ratio(t), t),
];

/// The nearest lightness of [fg] that passes [pair] under [t], or null when none does.
Color? suggestPassing(ContrastPair pair, ThemeTokens t, String key) {
  final current = t.color(key);
  final hsl = Hsl.from(current);
  Color? best;
  var bestDistance = double.infinity;
  for (var i = 0; i <= 100; i++) {
    final l = i / 100;
    final candidate = hsl.withLightness(l).toColor(current.a);
    final patched = t.apply(TokenPatch({key: candidate}));
    if (pair.ratio(patched) >= pair.min + .05) {
      final d = (l - hsl.l).abs();
      if (d < bestDistance) {
        bestDistance = d;
        best = candidate;
      }
    }
  }
  return best;
}

class Hsl {
  const Hsl(this.h, this.s, this.l);

  factory Hsl.from(Color c) {
    final r = c.r, g = c.g, b = c.b;
    final mx = math.max(r, math.max(g, b)), mn = math.min(r, math.min(g, b));
    final l = (mx + mn) / 2;
    if (mx == mn) return Hsl(0, 0, l);
    final d = mx - mn;
    final s = l > .5 ? d / (2 - mx - mn) : d / (mx + mn);
    final h = mx == r
        ? ((g - b) / d + (g < b ? 6 : 0))
        : mx == g
        ? (b - r) / d + 2
        : (r - g) / d + 4;
    return Hsl(h / 6, s, l);
  }

  final double h, s, l;

  Hsl withLightness(double v) => Hsl(h, s, v);

  Color toColor(double alpha) {
    if (s == 0) return Color.from(alpha: alpha, red: l, green: l, blue: l);
    double hue(double p, double q, double t) {
      if (t < 0) t += 1;
      if (t > 1) t -= 1;
      if (t < 1 / 6) return p + (q - p) * 6 * t;
      if (t < 1 / 2) return q;
      if (t < 2 / 3) return p + (q - p) * (2 / 3 - t) * 6;
      return p;
    }

    final q = l < .5 ? l * (1 + s) : l + s - l * s;
    final p = 2 * l - q;
    return Color.from(
      alpha: alpha,
      red: hue(p, q, h + 1 / 3),
      green: hue(p, q, h),
      blue: hue(p, q, h - 1 / 3),
    );
  }
}
