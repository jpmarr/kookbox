import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../motion/fx_level.dart';
import '../../motion/motion_scope.dart';
import '../../theme/art_palette.dart';
import '../../theme/core_tokens.dart';
import '../../theme/tokens.dart';
import '../skin_scope.dart';
import 'materials.dart';

/// The album's colours when [NgTk.artTint] is on and the art has loaded,
/// else the theme's; the theme's alphas either way.
List<Color> blobColours(ThemeTokens t, List<Color> art) {
  final theme = [t.color(NgTk.blob1), t.color(NgTk.blob2), t.color(NgTk.blob3)];
  if (!t.flag(NgTk.artTint) || art.isEmpty) return theme;
  return [
    for (final (i, c) in theme.indexed)
      art[i % art.length].withValues(alpha: c.a),
  ];
}

class NeoGelBackground extends ConsumerStatefulWidget {
  const NeoGelBackground({super.key, required this.tokens});

  final ThemeTokens tokens;

  @override
  ConsumerState<NeoGelBackground> createState() => _NeoGelBackgroundState();
}

class _NeoGelBackgroundState extends ConsumerState<NeoGelBackground>
    with SingleTickerProviderStateMixin {
  final _time = ClockTime();
  late final _blend = AnimationController(vsync: this);
  List<Color> _from = const [], _to = const [];
  List<Color> _art = const [];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final motion = MotionScope.of(context);
    _blend.duration = motion.profile.themeTween;
    _time.follow(context.fxLevel == FxLevel.off ? null : motion.clock);
  }

  @override
  void dispose() {
    _time.dispose();
    _blend.dispose();
    super.dispose();
  }

  List<Color> get _current => [
    for (var i = 0; i < _to.length; i++)
      i < _from.length ? Color.lerp(_from[i], _to[i], _blend.value)! : _to[i],
  ];

  void _retarget(List<Color> next) {
    if (listEquals(next, _to)) return;
    if (_to.isEmpty) {
      _to = next;
      _blend.value = 1;
      return;
    }
    _from = _current;
    _to = next;
    _blend.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    final palette = ref.watch(ambientPaletteProvider);
    if (palette != null) _art = palette;
    _retarget(blobColours(widget.tokens, _art));
    final level = context.fxLevel;
    return RepaintBoundary(
      child: ValueListenableBuilder(
        valueListenable: NeoGelShaders.bg,
        builder: (context, program, _) => CustomPaint(
          key: const Key('neo-gel-background'),
          size: Size.infinite,
          painter: level == FxLevel.off || program == null
              ? _StaticBackground(widget.tokens, _blend, () => _current)
              : _ShaderBackground(
                  program,
                  widget.tokens,
                  Listenable.merge([_time, _blend]),
                  _time,
                  () => _current,
                  level == FxLevel.full,
                ),
        ),
      ),
    );
  }
}

class _ShaderBackground extends CustomPainter {
  _ShaderBackground(
    this.program,
    this.t,
    Listenable repaint,
    this.time,
    this.blobs,
    this.full,
  ) : super(repaint: repaint);

  final ui.FragmentProgram program;
  final ThemeTokens t;
  final ValueListenable<double> time;
  final List<Color> Function() blobs;
  final bool full;

  @override
  void paint(Canvas canvas, Size size) {
    final s = program.fragmentShader()
      ..setFloat(0, size.width)
      ..setFloat(1, size.height)
      ..setFloat(2, time.value);
    var i = 3;
    for (final c in [t.color(Tk.background), ...blobs()]) {
      s
        ..setFloat(i++, c.r)
        ..setFloat(i++, c.g)
        ..setFloat(i++, c.b)
        ..setFloat(i++, c.a);
    }
    s
      ..setFloat(i++, t.number(NgTk.grain))
      ..setFloat(i++, t.number(NgTk.scanline))
      ..setFloat(i, full ? 1 : 0);
    canvas.drawRect(Offset.zero & size, Paint()..shader = s);
    s.dispose();
  }

  @override
  bool shouldRepaint(_ShaderBackground old) =>
      old.program != program || old.t != t || old.full != full;
}

class _StaticBackground extends CustomPainter {
  _StaticBackground(this.t, Listenable repaint, this.blobs)
    : super(repaint: repaint);

  final ThemeTokens t;
  final List<Color> Function() blobs;

  static const _centres = [
    Alignment(-.85, -.95),
    Alignment(1.05, -.2),
    Alignment(-.3, 1.1),
  ];
  static const _radii = [.95, .8, 1.0];

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRect(rect, Paint()..color = t.color(Tk.background));
    for (final (i, c) in blobs().indexed) {
      final centre = _centres[i].alongSize(size);
      final r = size.shortestSide * _radii[i];
      canvas.drawCircle(
        centre,
        r,
        Paint()
          ..shader = RadialGradient(colors: [c, c.withValues(alpha: 0)])
              .createShader(Rect.fromCircle(center: centre, radius: r)),
      );
    }
    canvas.drawRect(
      rect,
      Paint()
        ..shader = RadialGradient(
          radius: .9,
          colors: [
            t.color(Tk.background).withValues(alpha: 0),
            t.color(Tk.background).withValues(alpha: .35),
          ],
        ).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(_StaticBackground old) => old.t != t;
}
