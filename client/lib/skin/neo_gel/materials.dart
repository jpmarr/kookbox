import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../../motion/frame_clock.dart';
import '../../motion/fx_level.dart';
import '../../motion/motion_scope.dart';
import '../../protocol/protocol.dart';
import '../../theme/art_palette.dart';
import '../../theme/contrast.dart';
import '../../theme/core_tokens.dart';
import '../../theme/tokens.dart';
import '../skin_scope.dart';

abstract final class NgTk {
  static const gloss = 'gel.gloss';
  static const glow = 'gel.glow';
  static const frost = 'gel.frost';
  static const keep = 'color.keep';
  static const accentAlt = 'color.accentAlt';
  static const blob1 = 'bg.blob1';
  static const blob2 = 'bg.blob2';
  static const blob3 = 'bg.blob3';
  static const grain = 'bg.grain';
  static const scanline = 'bg.scanline';
  static const artTint = 'bg.artTint';
}

ContrastLayer pillLabel(String key) =>
    ContrastLayer(key, 1, (Tk.onSurface, .3));

const fontFamily = 'Figtree';

TextStyle _weighted(TextStyle s, double weight) => s.copyWith(
  fontFamily: fontFamily,
  fontWeight: FontWeight.values[((weight / 100).round() - 1).clamp(0, 8)],
  fontVariations: [ui.FontVariation('wght', weight)],
);

TextStyle figtree(double size, double weight, Color color, {double? height}) =>
    _weighted(TextStyle(fontSize: size, color: color, height: height), weight);

TextTheme figtreeTheme(TextTheme base) {
  TextStyle? w(TextStyle? s, double weight) =>
      s == null ? null : _weighted(s, weight);
  return base.copyWith(
    displayLarge: w(base.displayLarge, 800),
    displayMedium: w(base.displayMedium, 800),
    displaySmall: w(base.displaySmall, 700),
    headlineLarge: w(base.headlineLarge, 700),
    headlineMedium: w(base.headlineMedium, 700),
    headlineSmall: w(base.headlineSmall, 700),
    titleLarge: w(base.titleLarge, 700),
    titleMedium: w(base.titleMedium, 600),
    titleSmall: w(base.titleSmall, 600),
    bodyLarge: w(base.bodyLarge, 450),
    bodyMedium: w(base.bodyMedium, 450),
    bodySmall: w(base.bodySmall, 450),
    labelLarge: w(base.labelLarge, 700),
    labelMedium: w(base.labelMedium, 600),
    labelSmall: w(base.labelSmall, 700),
  );
}

Color glassWhite(ThemeTokens t, double alpha) =>
    t.color(Tk.onSurface).withValues(alpha: alpha);

class NeoGelShaders {
  static final bg = _program('shaders/neo_gel_bg.frag');
  static final gel = _program('shaders/gel.frag');

  static ValueNotifier<ui.FragmentProgram?> _program(String asset) {
    final v = ValueNotifier<ui.FragmentProgram?>(null);
    ui.FragmentProgram.fromAsset(asset)
        .then<void>((p) => v.value = p, onError: (Object _) {});
    return v;
  }
}

/// CanvasKit reads a shader's uniforms at raster time, so it must outlive paint().
class OwnedShader {
  ui.FragmentProgram? _program;
  ui.FragmentShader? _shader;

  ui.FragmentShader of(ui.FragmentProgram program) {
    if (!identical(program, _program)) {
      _shader?.dispose();
      _program = program;
      _shader = program.fragmentShader();
    }
    return _shader!;
  }

  void dispose() {
    _shader?.dispose();
    _shader = null;
    _program = null;
  }
}

class ClockTime extends ValueNotifier<double> {
  ClockTime() : super(0);

  FrameClock? _clock;

  void _tick(Duration now) => value = now.inMicroseconds / 1e6;

  void follow(FrameClock? clock) {
    if (identical(clock, _clock)) return;
    _clock?.removeListener(_tick);
    _clock = clock?..addListener(_tick);
  }

  @override
  void dispose() {
    _clock?.removeListener(_tick);
    super.dispose();
  }
}

enum GelKind { glass, candy }

class GelSurface extends StatefulWidget {
  const GelSurface({
    super.key,
    required this.kind,
    required this.radius,
    required this.child,
    this.tint,
    this.glow = 0,
    this.blur = false,
    this.halo = true,
  });

  final GelKind kind;
  final double radius;
  final Widget child;
  final Color? tint;
  final double glow;
  final bool blur, halo;

  @override
  State<GelSurface> createState() => _GelSurfaceState();
}

class _GelSurfaceState extends State<GelSurface> {
  final _time = ClockTime();
  final _shader = OwnedShader();

  void _follow() {
    final animate =
        context.fxLevel == FxLevel.full &&
        (widget.kind == GelKind.candy || context.tokens.number(NgTk.frost) > 0);
    _time.follow(animate ? MotionScope.of(context).clock : null);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _follow();
  }

  @override
  void didUpdateWidget(GelSurface old) {
    super.didUpdateWidget(old);
    _follow();
  }

  @override
  void dispose() {
    _time.dispose();
    _shader.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final level = context.fxLevel;
    final tint = widget.tint ?? t.color(Tk.accent);
    final r = BorderRadius.circular(widget.radius);
    final shadows = [
      if (widget.glow > 0) ...[
        BoxShadow(
          color: tint.withValues(alpha: .35 * widget.glow),
          spreadRadius: 1,
        ),
        BoxShadow(
          color: tint.withValues(alpha: t.number(NgTk.glow) * widget.glow),
          blurRadius: 34,
        ),
      ],
      if (widget.kind == GelKind.glass)
        BoxShadow(
          color: t.color(Tk.background).withValues(alpha: .45),
          blurRadius: 40,
          offset: const Offset(0, 18),
        )
      else if (widget.halo)
        BoxShadow(color: tint.withValues(alpha: .5), blurRadius: 18),
    ];
    Widget face = ValueListenableBuilder(
      valueListenable: NeoGelShaders.gel,
      builder: (context, program, child) => CustomPaint(
        painter: level == FxLevel.off || program == null
            ? _GelFallbackPainter(widget.kind, tint, widget.radius, t)
            : _GelShaderPainter(
                _shader.of(program),
                _time,
                widget.kind,
                tint,
                widget.radius,
                t.number(NgTk.gloss),
                t.number(NgTk.frost),
              ),
        child: child,
      ),
      child: widget.child,
    );
    if (widget.blur && level == FxLevel.full) {
      face = ClipRRect(
        borderRadius: r,
        child: BackdropFilter(
          filter: ui.ImageFilter.blur(sigmaX: 18, sigmaY: 18),
          child: face,
        ),
      );
    }
    return DecoratedBox(
      decoration: BoxDecoration(borderRadius: r, boxShadow: shadows),
      child: face,
    );
  }
}

class _GelShaderPainter extends CustomPainter {
  _GelShaderPainter(
    this.shader,
    this.time,
    this.kind,
    this.tint,
    this.radius,
    this.gloss,
    this.frost,
  ) : super(repaint: time);

  final ui.FragmentShader shader;
  final ValueListenable<double> time;
  final GelKind kind;
  final Color tint;
  final double radius, gloss, frost;

  @override
  void paint(Canvas canvas, Size size) {
    shader
      ..setFloat(0, size.width)
      ..setFloat(1, size.height)
      ..setFloat(2, radius)
      ..setFloat(3, time.value)
      ..setFloat(4, tint.r)
      ..setFloat(5, tint.g)
      ..setFloat(6, tint.b)
      ..setFloat(7, tint.a)
      ..setFloat(8, kind == GelKind.candy ? 1 : 0)
      ..setFloat(9, gloss)
      ..setFloat(10, kind == GelKind.candy && time.value > 0 ? 1 : 0)
      ..setFloat(11, frost);
    canvas.drawRect(Offset.zero & size, Paint()..shader = shader);
  }

  @override
  bool shouldRepaint(_GelShaderPainter old) =>
      old.shader != shader ||
      old.kind != kind ||
      old.tint != tint ||
      old.radius != radius ||
      old.gloss != gloss ||
      old.frost != frost;
}

class _GelFallbackPainter extends CustomPainter {
  _GelFallbackPainter(this.kind, this.tint, this.radius, this.t);

  final GelKind kind;
  final Color tint;
  final double radius;
  final ThemeTokens t;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final r = radius.clamp(0, size.shortestSide / 2).toDouble();
    final rr = RRect.fromRectAndRadius(rect, Radius.circular(r));
    final white = t.color(Tk.onSurface);
    final gloss = t.number(NgTk.gloss);
    final Gradient body = kind == GelKind.candy
        ? LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Color.lerp(tint, white, .45)!,
              tint,
              Color.lerp(tint, t.color(Tk.background), .1)!,
              Color.lerp(tint, white, .12)!,
            ],
            stops: const [0, .5, .51, 1],
          )
        : LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              white.withValues(alpha: .14),
              white.withValues(alpha: .05),
            ],
          );
    canvas.drawRRect(rr, Paint()..shader = body.createShader(rect));
    final band = Rect.fromLTWH(1, 1, size.width - 2, size.height * .42);
    canvas.drawRRect(
      RRect.fromRectAndCorners(
        band,
        topLeft: Radius.circular(math.max(0, r - 1)),
        topRight: Radius.circular(math.max(0, r - 1)),
        bottomLeft: Radius.elliptical(size.width / 2, size.height * .1),
        bottomRight: Radius.elliptical(size.width / 2, size.height * .1),
      ),
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            white.withValues(alpha: (kind == GelKind.candy ? .3 : .22) * gloss),
            white.withValues(alpha: 0),
          ],
        ).createShader(band),
    );
    canvas.drawRRect(
      rr.deflate(.5),
      Paint()
        ..style = PaintingStyle.stroke
        ..color = white.withValues(alpha: kind == GelKind.candy ? .35 : .18),
    );
    final frost = t.number(NgTk.frost);
    if (frost <= 0) return;
    const ice = Color(0xFFEDF7FF);
    canvas.save();
    canvas.clipRRect(rr);
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            ice.withValues(alpha: .75 * frost),
            ice.withValues(alpha: .12 * frost),
            ice.withValues(alpha: .08 * frost),
          ],
          stops: [0, math.min(.5, 10 / size.height), 1],
        ).createShader(rect),
    );
    canvas.restore();
    canvas.drawRRect(
      rr.deflate(1),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = ice.withValues(alpha: .6 * frost),
    );
  }

  @override
  bool shouldRepaint(_GelFallbackPainter old) =>
      old.kind != kind ||
      old.tint != tint ||
      old.radius != radius ||
      old.t != t;
}

class GlassPanel extends StatelessWidget {
  const GlassPanel({
    super.key,
    required this.radius,
    required this.child,
    this.fill = .06,
    this.rim = .08,
    this.blur = false,
    this.clipChild = true,
    this.padding,
    this.rimColor,
    this.base,
  });

  final double radius, fill, rim;
  final bool blur, clipChild;
  final EdgeInsetsGeometry? padding;
  final Color? rimColor;
  final Color? base;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final r = BorderRadius.circular(radius);
    Widget panel = Container(
      padding: padding,
      decoration: BoxDecoration(
        borderRadius: r,
        color: base ?? glassWhite(t, fill),
        border: Border.all(color: rimColor ?? glassWhite(t, rim)),
      ),
      child: child,
    );
    if (!blur || context.fxLevel != FxLevel.full) return panel;
    Widget frosted(Widget child) => ClipRRect(
      borderRadius: r,
      child: BackdropFilter(
        filter: ui.ImageFilter.blur(sigmaX: 16, sigmaY: 16),
        child: child,
      ),
    );
    if (clipChild) return frosted(panel);
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned.fill(child: frosted(const SizedBox.expand())),
        panel,
      ],
    );
  }
}

class GelButton extends StatelessWidget {
  const GelButton({
    super.key,
    required this.onPressed,
    required this.child,
    this.tint,
    this.circle = false,
    this.semanticLabel,
  });

  final VoidCallback? onPressed;
  final Widget child;
  final Color? tint;
  final bool circle;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final fg = t.color(Tk.onAccent);
    final content = DefaultTextStyle.merge(
      style: figtree(13, 700, fg),
      child: IconTheme.merge(
        data: IconThemeData(color: fg, size: circle ? 26 : 18),
        child: child,
      ),
    );
    final ShapeBorder shape = circle
        ? const CircleBorder()
        : const StadiumBorder();
    return Semantics(
      button: true,
      label: semanticLabel,
      child: Opacity(
        opacity: onPressed == null ? .5 : 1,
        child: GelSurface(
          kind: GelKind.candy,
          radius: circle ? 24 : 999,
          tint: tint ?? t.color(Tk.accent),
          child: Material(
            type: MaterialType.transparency,
            shape: shape,
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onPressed,
              customBorder: shape,
              focusColor: glassWhite(t, .25),
              hoverColor: glassWhite(t, .08),
              child: circle
                  ? SizedBox.square(
                      dimension: 48,
                      child: Center(child: content),
                    )
                  : Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 8,
                      ),
                      child: content,
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

class ArtThumb extends StatelessWidget {
  const ArtThumb({
    super.key,
    required this.track,
    required this.size,
    required this.radius,
    this.decodeSize,
  });

  final Track track;
  final double size, radius;
  final double? decodeSize;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final (from, to) = placeholderColours(track);
    final fallback = DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [t.color(Tk.avatar(from)), t.color(Tk.avatar(to))],
        ),
      ),
      child: Icon(
        Icons.music_note,
        size: size * .45,
        color: glassWhite(t, .85),
      ),
    );
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        boxShadow: [
          BoxShadow(
            color: t.color(Tk.background).withValues(alpha: .55),
            blurRadius: size / 5,
            offset: Offset(0, size / 12),
          ),
        ],
      ),
      foregroundDecoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: glassWhite(t, .15)),
      ),
      clipBehavior: Clip.antiAlias,
      child: track.artUrl.isEmpty
          ? fallback
          : Image(
              image: ResizeImage.resizeIfNeeded(
                ((decodeSize ?? size) * 3).round(),
                null,
                artImage(track.artUrl),
              ),
              fit: BoxFit.cover,
              gaplessPlayback: true,
              frameBuilder: (_, child, frame, sync) =>
                  frame == null && !sync ? fallback : child,
              errorBuilder: (_, _, _) => fallback,
            ),
    );
  }
}

/// Two avatar colour names for a track without art, stable per album.
(String, String) placeholderColours(Track track) {
  final key =
      '${track.artist}\u0000${track.album.isEmpty ? track.title : track.album}';
  final h = key.codeUnits.fold(17, (h, c) => (h * 31 + c) & 0x3fffffff);
  final n = avatarColourNames.length;
  final from = h % n;
  return (
    avatarColourNames[from],
    avatarColourNames[(from + 2 + (h ~/ n) % (n - 3)) % n],
  );
}

Color barBase(ThemeTokens t, double alpha) => Color.lerp(
  t.color(Tk.backgroundAlt),
  t.color(Tk.background),
  .2,
)!.withValues(alpha: alpha);
