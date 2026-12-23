import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../domain/notices.dart';
import '../domain/room_strip.dart';
import '../motion/frame_clock.dart';
import '../motion/motion_scope.dart';
import '../theme/core_tokens.dart';
import '../theme/tokens.dart';
import '../ui/track_info.dart';
import 'skin.dart';
import 'skin_scope.dart';

ThemeData materialFromTokens(
  ThemeTokens t, {
  TextTheme Function(TextTheme base)? text,
  double? buttonRadius,
}) {
  final dark = t.choice(Tk.brightness) == 'dark';
  final scheme = ColorScheme(
    brightness: dark ? Brightness.dark : Brightness.light,
    primary: t.color(Tk.accent),
    onPrimary: t.color(Tk.onAccent),
    secondary: t.color(Tk.accent),
    onSecondary: t.color(Tk.onAccent),
    error: t.color(Tk.danger),
    onError: t.color(Tk.onAccent),
    surface: t.color(Tk.surface),
    onSurface: t.color(Tk.onSurface),
    onSurfaceVariant: t.color(Tk.muted),
    surfaceContainerLowest: t.color(Tk.surface),
    surfaceContainerLow: t.color(Tk.surface),
    surfaceContainer: t.color(Tk.surfaceAlt),
    surfaceContainerHigh: t.color(Tk.surfaceAlt),
    surfaceContainerHighest: t.color(Tk.surfaceAlt),
    secondaryContainer: t.color(Tk.surfaceAlt),
    onSecondaryContainer: t.color(Tk.onSurface),
    primaryContainer: t.color(Tk.surfaceAlt),
    onPrimaryContainer: t.color(Tk.onSurface),
    outline: t.color(Tk.outline),
    outlineVariant: t.color(Tk.outline),
  );
  final base = ThemeData.from(colorScheme: scheme, useMaterial3: true);
  final panel = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(t.number(Tk.radiusPanel)),
  );
  final button = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(
      buttonRadius ?? t.number(Tk.radiusTile),
    ),
  );
  return base.copyWith(
    scaffoldBackgroundColor: Colors.transparent,
    canvasColor: scheme.surface,
    textTheme: text?.call(base.textTheme) ?? base.textTheme,
    appBarTheme: AppBarTheme(
      backgroundColor: Colors.transparent,
      foregroundColor: scheme.onSurface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
    ),
    cardTheme: CardThemeData(color: scheme.surface, shape: panel),
    dialogTheme: DialogThemeData(backgroundColor: scheme.surface, shape: panel),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: scheme.surface,
      shape: panel,
    ),
    popupMenuTheme: PopupMenuThemeData(color: scheme.surface),
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: scheme.primary,
      selectionColor: scheme.primary.withValues(alpha: .35),
      selectionHandleColor: scheme.primary,
    ),
    dividerTheme: DividerThemeData(color: scheme.outline),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(shape: button),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(shape: button),
    ),
  );
}

Color foregroundOn(Color bg, ThemeTokens t) {
  final a = t.color(Tk.surface), b = t.color(Tk.onSurface);
  final (light, dark) = a.computeLuminance() > b.computeLuminance()
      ? (a, b)
      : (b, a);
  return ThemeData.estimateBrightnessForColor(bg) == Brightness.dark
      ? light
      : dark;
}

class SnowLayer extends StatefulWidget {
  const SnowLayer({super.key, required this.color, required this.animate});

  final Color color;
  final bool animate;

  @override
  State<SnowLayer> createState() => _SnowLayerState();
}

class _SnowLayerState extends State<SnowLayer> {
  final _time = ValueNotifier<double>(0);
  FrameClock? _clock;

  void _tick(Duration now) => _time.value = now.inMicroseconds / 1e6;

  void _listen() {
    final clock = MotionScope.of(context).clock;
    final want = widget.animate ? clock : null;
    if (identical(want, _clock)) return;
    _clock?.removeListener(_tick);
    _clock = want?..addListener(_tick);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _listen();
  }

  @override
  void didUpdateWidget(SnowLayer old) {
    super.didUpdateWidget(old);
    _listen();
  }

  @override
  void dispose() {
    _clock?.removeListener(_tick);
    _time.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: CustomPaint(
      key: const Key('fx-snow'),
      painter: _SnowPainter(_time, widget.color),
    ),
  );
}

class _SnowPainter extends CustomPainter {
  _SnowPainter(this.time, this.color) : super(repaint: time);

  final ValueListenable<double> time;
  final Color color;

  static final _flakes = List.generate(70, (i) {
    final r = math.Random(i);
    return (r.nextDouble(), r.nextDouble(), 1.5 + r.nextDouble() * 2.5);
  });

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = color;
    final t = time.value;
    for (final (x, y, radius) in _flakes) {
      final speed = .02 + radius * .01;
      final dy = (y + t * speed) % 1;
      final dx = x + math.sin(t * .8 + y * 10) * .01;
      canvas.drawCircle(
        Offset(dx * size.width, dy * size.height),
        radius,
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_SnowPainter old) => old.color != color;
}

class PetalStill extends StatelessWidget {
  const PetalStill({super.key, required this.colors});

  final List<Color> colors;

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: CustomPaint(
      key: const Key('fx-petals'),
      painter: _PetalPainter(colors),
    ),
  );
}

class _PetalPainter extends CustomPainter {
  _PetalPainter(this.colors);

  final List<Color> colors;

  static final _petals = List.generate(36, (i) {
    final r = math.Random(i + 101);
    return (r.nextDouble(), r.nextDouble(), r.nextDouble() * math.pi);
  });

  @override
  void paint(Canvas canvas, Size size) {
    for (final (i, (x, y, a)) in _petals.indexed) {
      canvas
        ..save()
        ..translate(x * size.width, y * size.height)
        ..rotate(a);
      canvas.drawOval(
        const Rect.fromLTWH(-5, -2.5, 10, 5),
        Paint()..color = colors[i % colors.length].withValues(alpha: .55),
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_PetalPainter old) => !listEquals(old.colors, colors);
}

class HeroProgress extends StatelessWidget {
  const HeroProgress({super.key, required this.data, required this.bar});

  final HeroData data;
  final Widget Function(double value) bar;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final u = context.tokens.number(Tk.spaceUnit);
    final progress = data.progress;
    return Row(
      children: [
        Text(
          formatClock(data.elapsedMs!),
          key: const Key('elapsed'),
          style: text.titleMedium,
        ),
        SizedBox(width: u * 1.5),
        Expanded(
          child: progress == null
              ? bar(0)
              : ValueListenableBuilder<double>(
                  valueListenable: progress,
                  builder: (context, v, _) => bar(v),
                ),
        ),
        SizedBox(width: u * 1.5),
        Text(formatClock(data.durationMs), style: text.titleMedium),
      ],
    );
  }
}

IconData statusGlyphIcon(StatusGlyph g) => switch (g) {
  StatusGlyph.play => Icons.play_arrow_rounded,
  StatusGlyph.pause => Icons.pause_rounded,
  StatusGlyph.volume => Icons.volume_up_rounded,
  StatusGlyph.stall => Icons.hourglass_top_rounded,
};

IconData stripIconData(StripIcon i) => switch (i) {
  StripIcon.offline => Icons.wifi_off_rounded,
  StripIcon.banned => Icons.block,
  StripIcon.timer => Icons.timer_outlined,
  StripIcon.open => Icons.all_inclusive,
  StripIcon.closed => Icons.lock_clock,
  StripIcon.speaker => Icons.speaker,
};

TextSpan runsSpan(List<TextRun> runs, TextStyle base, TextStyle strong) =>
    TextSpan(
      style: base,
      children: [
        for (final r in runs)
          TextSpan(text: r.text, style: r.strong ? strong : null),
      ],
    );

Widget framedPicture(AvatarData d, Widget fallback, {required bool circle}) {
  final image = d.image;
  if (image == null) return fallback;
  final picture = SizedBox.expand(
    child: Image(
      image: image,
      fit: BoxFit.cover,
      gaplessPlayback: true,
      frameBuilder: (_, child, frame, sync) =>
          frame == null && !sync ? Center(child: fallback) : child,
      errorBuilder: (_, _, _) => Center(child: fallback),
    ),
  );
  return circle ? ClipOval(child: picture) : ClipRect(child: picture);
}

double textWidth(BuildContext context, String text, TextStyle style) =>
    TextPainter.computeWidth(
      text: TextSpan(
        text: text,
        style: DefaultTextStyle.of(context).style
            .merge(style)
            .merge(
              TextStyle(
                fontWeight: MediaQuery.boldTextOf(context)
                    ? FontWeight.bold
                    : null,
                letterSpacing: MediaQuery.maybeLetterSpacingOverrideOf(context),
                wordSpacing: MediaQuery.maybeWordSpacingOverrideOf(context),
              ),
            ),
      ),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    );

extension TilePartPaints on TilePart {
  bool get content => this == TilePart.full || this == TilePart.content;
  bool get extras => this == TilePart.full || this == TilePart.extras;
  bool get surface => this == TilePart.full || this == TilePart.surface;
}

Widget folded(double collapse, Widget child) {
  final f = (collapse * 1.5).clamp(0.0, 1.0);
  final gone = f >= .5;
  return ClipRect(
    clipBehavior: f > 0 ? Clip.hardEdge : Clip.none,
    child: Align(
      alignment: AlignmentDirectional.topStart,
      heightFactor: 1 - f,
      child: Opacity(
        opacity: (1 - f * 2).clamp(0.0, 1.0),
        child: IgnorePointer(
          ignoring: gone,
          child: ExcludeFocus(excluding: gone, child: child),
        ),
      ),
    ),
  );
}

Widget topAligned(double collapse, Widget child) => LayoutBuilder(
  builder: (context, box) => Align(
    alignment: Alignment.topCenter,
    child: ConstrainedBox(
      constraints: BoxConstraints(
        minWidth: box.hasBoundedWidth ? box.maxWidth : 0,
        minHeight: collapse > 0 || !box.hasBoundedHeight ? 0 : box.maxHeight,
      ),
      child: child,
    ),
  ),
);

/// Keeps [child]'s space when this part doesn't paint it.
Widget partOf(bool paints, Widget child) => paints
    ? child
    : Visibility(
        visible: false,
        maintainSize: true,
        maintainAnimation: true,
        maintainState: true,
        child: child,
      );
