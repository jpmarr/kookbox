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
import 'blob_motion.dart';
import 'materials.dart';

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
  final _shader = OwnedShader();
  final _motion = BlobMotion();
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
    _shader.dispose();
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
          painter: program == null
              ? _StaticBackground(widget.tokens, _blend, () => _current)
              : _ShaderBackground(
                  _shader.of(program),
                  widget.tokens,
                  Listenable.merge([_time, _blend]),
                  _time,
                  _motion,
                  () => _current,
                  level == FxLevel.full,
                  level != FxLevel.off,
                ),
        ),
      ),
    );
  }
}

class _ShaderBackground extends CustomPainter {
  _ShaderBackground(
    this.shader,
    this.t,
    Listenable repaint,
    this.time,
    this.motion,
    this.blobs,
    this.full,
    this.animate,
  ) : super(repaint: repaint);

  final ui.FragmentShader shader;
  final ThemeTokens t;
  final ValueListenable<double> time;
  final BlobMotion motion;
  final List<Color> Function() blobs;
  final bool full;
  final bool animate;

  BlobFrame _frame(double aspect) {
    if (animate) return motion.sample(time.value, aspect);
    motion.reset();
    return (centres: BlobMotion.home(aspect), radii: BlobMotion.radii);
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    shader
      ..setFloat(0, size.width)
      ..setFloat(1, size.height)
      ..setFloat(2, time.value);
    var i = 3;
    for (final c in [t.color(Tk.background), ...blobs()]) {
      shader
        ..setFloat(i++, c.r)
        ..setFloat(i++, c.g)
        ..setFloat(i++, c.b)
        ..setFloat(i++, c.a);
    }
    shader
      ..setFloat(i++, t.number(NgTk.grain))
      ..setFloat(i++, t.number(NgTk.scanline))
      ..setFloat(i++, full ? 1 : 0);
    final frame = _frame(size.aspectRatio);
    for (final c in frame.centres) {
      shader
        ..setFloat(i++, c.dx)
        ..setFloat(i++, c.dy);
    }
    for (final r in frame.radii) {
      shader.setFloat(i++, r);
    }
    canvas.drawRect(Offset.zero & size, Paint()..shader = shader);
  }

  @override
  bool shouldRepaint(_ShaderBackground old) =>
      old.shader != shader ||
      old.t != t ||
      old.full != full ||
      old.animate != animate;
}

class _StaticBackground extends CustomPainter {
  _StaticBackground(this.t, Listenable repaint, this.blobs)
    : super(repaint: repaint);

  final ThemeTokens t;
  final List<Color> Function() blobs;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRect(rect, Paint()..color = t.color(Tk.background));
    final home = BlobMotion.home(size.aspectRatio);
    for (final (i, c) in blobs().indexed) {
      final centre = home[i] * size.height;
      final r = BlobMotion.radii[i] * 2.6 * size.height;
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
