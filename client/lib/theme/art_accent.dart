import 'dart:ui' show Color;

import 'contrast.dart';
import 'core_tokens.dart';
import 'tokens.dart';

const _black = Color(0xFF000000);
const _white = Color(0xFFFFFFFF);

List<ContrastPair> _accentChecks(List<ContrastPair> pairs) => [
  const ContrastPair(
    'Buttons',
    fg: ContrastLayer(Tk.onAccent),
    base: Tk.accent,
  ),
  for (final p in pairs)
    if (p.keys.any((k) => k == Tk.accent || k == Tk.onAccent)) p,
];

bool _passes(ThemeTokens t, List<ContrastPair> checks) =>
    checks.every((p) => p.ratio(t) >= p.min);

int _failures(ThemeTokens t, List<ContrastPair> checks) =>
    checks.where((p) => p.ratio(t) < p.min).length;

ThemeTokens? _nearestPassing(
  ThemeTokens t,
  Hsl seed,
  Set<Color> ons,
  List<ContrastPair> checks, {
  double alpha = 1,
}) {
  final onOnly = [
    for (final p in checks)
      if (!p.keys.contains(Tk.accent)) p,
  ];
  final usable = [
    for (final on in ons)
      if (_passes(t.apply(TokenPatch({Tk.onAccent: on})), onOnly)) on,
  ];
  if (usable.isEmpty) return null;
  for (var step = 0; step <= 100; step++) {
    final ls = {
      (seed.l + step / 100).clamp(0.0, 1.0),
      (seed.l - step / 100).clamp(0.0, 1.0),
    };
    for (final l in ls) {
      final accent = seed.withLightness(l).toColor(alpha);
      for (final on in usable) {
        final c = t.apply(TokenPatch({Tk.accent: accent, Tk.onAccent: on}));
        if (_passes(c, checks)) return c;
      }
    }
  }
  return null;
}

/// [t] itself when the flag is off or no lightness of the art passes every accent pair.
ThemeTokens artAccented(
  ThemeTokens t,
  List<Color> art,
  List<ContrastPair> pairs,
) {
  if (t[Tk.artAccent] != true || art.isEmpty) return t;
  final seed = art.reduce((a, b) => Hsl.from(b).s > Hsl.from(a).s ? b : a);
  return _nearestPassing(t, Hsl.from(seed), {
        t.color(Tk.onAccent),
        _black,
        _white,
      }, _accentChecks(pairs)) ??
      t;
}

ThemeTokens readableAccent(
  ThemeTokens frame,
  ThemeTokens target,
  List<ContrastPair> pairs,
) {
  final checks = [
    for (final p in _accentChecks(pairs))
      if (p.ratio(target) >= p.min) p,
  ];
  if (_passes(frame, checks)) return frame;
  final accent = frame.color(Tk.accent);
  final nearest = _nearestPassing(
    frame,
    Hsl.from(accent),
    {frame.color(Tk.onAccent), target.color(Tk.onAccent), _black, _white},
    checks,
    alpha: accent.a,
  );
  if (nearest != null) return nearest;
  final fallback = frame.apply(
    TokenPatch({
      Tk.accent: target.color(Tk.accent),
      Tk.onAccent: target.color(Tk.onAccent),
    }),
  );
  return _failures(fallback, checks) < _failures(frame, checks)
      ? fallback
      : frame;
}
