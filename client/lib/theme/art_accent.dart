import 'dart:ui' show Color;

import 'contrast.dart';
import 'core_tokens.dart';
import 'tokens.dart';

const _black = Color(0xFF000000);
const _white = Color(0xFFFFFFFF);

const _buttons = ContrastPair(
  'Buttons',
  fg: ContrastLayer(Tk.onAccent),
  base: Tk.accent,
);

/// [t] with the most saturated [art] colour as its accent, at the nearest lightness that passes
/// every pair in [pairs] touching the accent; [t] itself when the flag is off or none passes.
ThemeTokens artAccented(
  ThemeTokens t,
  List<Color> art,
  List<ContrastPair> pairs,
) {
  if (t[Tk.artAccent] != true || art.isEmpty) return t;
  final seed = Hsl.from(
    art.reduce((a, b) => Hsl.from(b).s > Hsl.from(a).s ? b : a),
  );
  final checks = [
    _buttons,
    for (final p in pairs)
      if (p.keys.any((k) => k == Tk.accent || k == Tk.onAccent))
        p.fg.key == Tk.accent && p.min < textContrast
            ? ContrastPair(
                p.label,
                fg: p.fg,
                base: p.base,
                layers: p.layers,
                min: textContrast,
              )
            : p,
  ];
  final ons = {t.color(Tk.onAccent), _black, _white};
  for (var step = 0; step <= 100; step++) {
    for (final l in {seed.l + step / 100, seed.l - step / 100}) {
      if (l < 0 || l > 1) continue;
      final accent = seed.withLightness(l).toColor(1);
      for (final on in ons) {
        final c = t.apply(TokenPatch({Tk.accent: accent, Tk.onAccent: on}));
        if (checks.every((p) => p.ratio(c) >= p.min)) return c;
      }
    }
  }
  return t;
}

/// [frame] with its accent shifted in lightness until onAccent on it reads at 4.5:1.
ThemeTokens readableAccent(ThemeTokens frame) {
  if (_buttons.ratio(frame) >= textContrast) return frame;
  final fixed = suggestPassing(_buttons, frame, Tk.accent);
  return fixed == null ? frame : frame.apply(TokenPatch({Tk.accent: fixed}));
}
