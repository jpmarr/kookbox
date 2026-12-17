import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../motion/choreographed_queue.dart';
import '../../motion/motion_profile.dart';
import '../../motion/motion_scope.dart';
import '../../theme/core_tokens.dart';
import '../../theme/tokens.dart';
import '../../ui/track_info.dart';
import '../common.dart';
import '../skin.dart';
import '../skin_scope.dart';

const _gloss = 'gel.gloss';

class NeoGelSkin extends Skin {
  const NeoGelSkin();

  static const skinId = 'neo-gel';

  static final _schema = TokenSchema(
    [...coreTokenSpecs, const TokenSpec.number(_gloss, min: 0, max: 1)],
    {
      Tk.brightness: 'dark',
      Tk.background: const Color(0xFF0E1430),
      Tk.backgroundAlt: const Color(0xFF2A1B4F),
      Tk.surface: const Color(0xFF1B2347),
      Tk.surfaceAlt: const Color(0xFF26305C),
      Tk.onSurface: const Color(0xFFF2F4FF),
      Tk.muted: const Color(0xFFA9B1D6),
      Tk.outline: const Color(0xFF3B4677),
      Tk.accent: const Color(0xFF5B9BFF),
      Tk.onAccent: const Color(0xFF0B1020),
      Tk.danger: const Color(0xFFFF6B7A),
      Tk.balloon: const Color(0xFFFFE066),
      Tk.onBalloon: const Color(0xFF2B2300),
      Tk.radiusTile: 16.0,
      Tk.radiusPanel: 24.0,
      Tk.spaceUnit: 8.0,
      Tk.elevation: 8.0,
      Tk.avatar('red'): const Color(0xFFF44336),
      Tk.avatar('orange'): const Color(0xFFFF9800),
      Tk.avatar('amber'): const Color(0xFFFFC107),
      Tk.avatar('green'): const Color(0xFF4CAF50),
      Tk.avatar('teal'): const Color(0xFF009688),
      Tk.avatar('blue'): const Color(0xFF2196F3),
      Tk.avatar('indigo'): const Color(0xFF3F51B5),
      Tk.avatar('pink'): const Color(0xFFE91E63),
      _gloss: .35,
    },
  );

  static final _highContrast = TokenPatch({
    Tk.brightness: 'dark',
    Tk.background: const Color(0xFF000000),
    Tk.backgroundAlt: const Color(0xFF000000),
    Tk.surface: const Color(0xFF000000),
    Tk.surfaceAlt: const Color(0xFF141414),
    Tk.onSurface: const Color(0xFFFFFFFF),
    Tk.muted: const Color(0xFFE0E0E0),
    Tk.outline: const Color(0xFFFFFFFF),
    Tk.accent: const Color(0xFF8CC4FF),
    Tk.onAccent: const Color(0xFF000000),
    Tk.danger: const Color(0xFFFF8A95),
    Tk.balloon: const Color(0xFFFFE066),
    Tk.onBalloon: const Color(0xFF000000),
    _gloss: 0.0,
  });

  @override
  String get id => skinId;

  @override
  String get name => 'Neo-gel';

  @override
  TokenSchema get schema => _schema;

  @override
  TokenPatch get highContrast => _highContrast;

  @override
  MotionProfile get motion => MotionProfile.neoGel;

  @override
  Set<FxSlot> get supportedFx => const {FxSlot.snow, FxSlot.glow};

  @override
  ThemeData material(ThemeTokens t) => materialFromTokens(t);

  BorderRadius _tile(ThemeTokens t) =>
      BorderRadius.circular(t.number(Tk.radiusTile));

  List<BoxShadow> _glow(ThemeTokens t, double strength) => [
    BoxShadow(
      color: t.color(Tk.accent).withValues(alpha: .45 * strength),
      blurRadius: t.number(Tk.elevation) * 3,
    ),
  ];

  Gradient _gel(ThemeTokens t, Color base) => LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [
      Color.lerp(base, t.color(Tk.onSurface), t.number(_gloss) * .25)!,
      base,
    ],
  );

  @override
  Widget background(BuildContext context, ThemeTokens t) => DecoratedBox(
    decoration: BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [t.color(Tk.backgroundAlt), t.color(Tk.background)],
      ),
    ),
  );

  @override
  Widget queueTile(BuildContext context, QueueTileData d) {
    final t = context.tokens;
    final text = Theme.of(context).textTheme;
    final u = t.number(Tk.spaceUnit);
    final e = d.entry;
    final history = d.role == TileRole.history;
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: u * 2, vertical: u / 2),
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: _tile(t),
          gradient: _gel(t, t.color(Tk.surface)),
          border: Border.all(color: t.color(Tk.outline)),
          boxShadow: d.flash > 0 ? _glow(t, d.flash) : null,
        ),
        child: Opacity(
          opacity: history ? .6 : 1,
          child: ListTile(
            dense: !d.large,
            leading: d.position == null
                ? null
                : CircleAvatar(
                    radius: d.large ? 18 : 14,
                    backgroundColor: t.color(Tk.surfaceAlt),
                    foregroundColor: t.color(Tk.onSurface),
                    child: Text('${d.position}'),
                  ),
            title: Text(
              e.track.title,
              style: d.large ? text.headlineSmall : null,
            ),
            subtitle: Text(
              [
                describeTrack(e.track),
                requester(e),
              ].where((s) => s.isNotEmpty).join(' — '),
              style: TextStyle(color: t.color(Tk.muted)),
            ),
            trailing: SourceLink.of(e.track),
          ),
        ),
      ),
    );
  }

  @override
  Widget playingTile(BuildContext context, PlayingData d) {
    final t = context.tokens;
    final text = Theme.of(context).textTheme;
    final u = t.number(Tk.spaceUnit);
    final e = d.entry;
    if (e == null) {
      return ListTile(
        title: Text(
          'Nothing playing',
          style: d.large ? text.displaySmall : null,
        ),
      );
    }
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: u * 2, vertical: u),
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(t.number(Tk.radiusPanel)),
          gradient: _gel(t, t.color(Tk.surfaceAlt)),
          boxShadow: _glow(t, 1),
        ),
        child: ListTile(
          key: const Key('now-playing'),
          leading: Icon(Icons.play_arrow, color: t.color(Tk.accent)),
          title: Text(
            e.track.title,
            style: d.large ? text.displayMedium : text.titleLarge,
          ),
          subtitle: Text(
            [
              describeTrack(e.track),
              requester(e),
              if (e.dedication.isNotEmpty) '“${e.dedication}”',
            ].where((s) => s.isNotEmpty).join('\n'),
            style: d.large ? text.headlineSmall : null,
          ),
          trailing: SourceLink.of(e.track),
        ),
      ),
    );
  }

  @override
  Widget pollPie(BuildContext context, PollData d) {
    final t = context.tokens;
    return SizedBox.square(
      dimension: 160,
      child: CustomPaint(
        painter: _PiePainter(d, [
          t.color(Tk.accent),
          t.color(Tk.balloon),
          t.color(Tk.danger),
          t.color(Tk.muted),
        ], t.color(Tk.onSurface)),
        child: Center(
          child: Text(
            d.options.map((o) => o.label).join(' / '),
            textAlign: TextAlign.center,
            style: TextStyle(color: t.color(Tk.onAccent)),
          ),
        ),
      ),
    );
  }

  @override
  Widget toast(BuildContext context, ToastData d) {
    final t = context.tokens;
    final u = t.number(Tk.spaceUnit);
    final error = d.kind == ToastKind.error;
    return Container(
      padding: EdgeInsets.symmetric(horizontal: u * 2, vertical: u * 1.5),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(t.number(Tk.radiusPanel)),
        gradient: _gel(t, error ? t.color(Tk.danger) : t.color(Tk.surfaceAlt)),
        boxShadow: _glow(t, .6),
      ),
      child: Text(
        d.message,
        style: TextStyle(
          color: error ? t.color(Tk.onAccent) : t.color(Tk.onSurface),
        ),
      ),
    );
  }

  @override
  Widget tabBar(BuildContext context, TabBarData d) {
    final t = context.tokens;
    final u = t.number(Tk.spaceUnit);
    final motion = MotionScope.of(context).profile;
    return Container(
      padding: EdgeInsets.all(u / 2),
      decoration: BoxDecoration(
        color: t.color(Tk.surface),
        borderRadius: BorderRadius.circular(t.number(Tk.radiusPanel)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (i, (icon, label)) in d.tabs.indexed)
            GestureDetector(
              onTap: () => d.onSelect(i),
              child: AnimatedContainer(
                duration: motion.toggle,
                curve: motion.move,
                padding: EdgeInsets.symmetric(horizontal: u * 2, vertical: u),
                decoration: BoxDecoration(
                  color: i == d.selected ? t.color(Tk.accent) : null,
                  borderRadius: BorderRadius.circular(t.number(Tk.radiusPanel)),
                ),
                child: Row(
                  children: [
                    Icon(
                      icon,
                      size: 18,
                      color: i == d.selected
                          ? t.color(Tk.onAccent)
                          : t.color(Tk.muted),
                    ),
                    if (i == d.selected) ...[
                      SizedBox(width: u),
                      Text(
                        label,
                        style: TextStyle(color: t.color(Tk.onAccent)),
                      ),
                    ],
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  @override
  Widget balloon(BuildContext context, BalloonData d) {
    final t = context.tokens;
    final u = t.number(Tk.spaceUnit);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: EdgeInsets.all(u * 1.5),
          decoration: BoxDecoration(
            color: t.color(Tk.balloon),
            borderRadius: BorderRadius.circular(t.number(Tk.radiusPanel)),
            boxShadow: [
              BoxShadow(
                color: t.color(Tk.background).withValues(alpha: .5),
                blurRadius: t.number(Tk.elevation),
                offset: Offset(0, u / 2),
              ),
            ],
          ),
          child: Text(
            d.text,
            style: TextStyle(color: t.color(Tk.onBalloon), fontSize: 16),
          ),
        ),
        Padding(
          padding: EdgeInsets.only(left: u * 2),
          child: CustomPaint(
            size: Size(u * 2, u),
            painter: _TailPainter(t.color(Tk.balloon)),
          ),
        ),
        Padding(
          padding: EdgeInsets.only(left: u),
          child: Text(d.author, style: TextStyle(color: t.color(Tk.muted))),
        ),
      ],
    );
  }

  @override
  Widget avatarFrame(BuildContext context, AvatarData d) {
    final t = context.tokens;
    final fg = foregroundOn(d.colour, t);
    return Container(
      width: d.size,
      height: d.size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: d.colour,
        border: Border.all(
          color: t.color(Tk.onSurface),
          width: math.max(1.5, d.size / 20),
        ),
        boxShadow: [
          BoxShadow(
            color: t.color(Tk.background).withValues(alpha: .6),
            blurRadius: d.size / 6,
            offset: Offset(0, d.size / 20),
          ),
        ],
      ),
      alignment: Alignment.center,
      child: d.icon == null
          ? Text(
              d.initial,
              style: TextStyle(fontSize: d.size * .45, color: fg),
            )
          : Icon(d.icon, size: d.size * .55, color: fg),
    );
  }

  @override
  Widget chartRow(BuildContext context, ChartRowData d) {
    final t = context.tokens;
    final text = Theme.of(context).textTheme;
    return ListTile(
      leading: Text(
        '${d.rank}',
        style: text.headlineMedium?.copyWith(color: t.color(Tk.accent)),
      ),
      title: Text(d.title),
      subtitle: Text(d.subtitle, style: TextStyle(color: t.color(Tk.muted))),
      trailing: _Delta(d.delta),
    );
  }

  @override
  Widget statusOverlay(BuildContext context, StatusData d) {
    final t = context.tokens;
    final u = t.number(Tk.spaceUnit);
    return Padding(
      padding: EdgeInsets.all(u),
      child: Container(
        padding: EdgeInsets.symmetric(horizontal: u * 2, vertical: u),
        decoration: BoxDecoration(
          color: t.color(Tk.surfaceAlt),
          borderRadius: BorderRadius.circular(t.number(Tk.radiusPanel)),
          border: Border.all(color: t.color(Tk.accent)),
        ),
        child: Row(
          children: [
            Icon(Icons.wifi_tethering, color: t.color(Tk.accent)),
            SizedBox(width: u * 1.5),
            Expanded(child: Text(d.text)),
            if (d.actionLabel != null)
              TextButton(onPressed: d.onAction, child: Text(d.actionLabel!)),
          ],
        ),
      ),
    );
  }

  @override
  Widget quotaStrip(BuildContext context, QuotaData d) {
    final t = context.tokens;
    final u = t.number(Tk.spaceUnit);
    return Row(
      children: [
        for (var i = 0; i < d.limit; i++)
          Padding(
            padding: EdgeInsets.only(right: u / 2),
            child: Container(
              width: u * 2,
              height: u * 2,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: i < d.limit - d.used
                    ? t.color(Tk.accent)
                    : t.color(Tk.surfaceAlt),
                boxShadow: i < d.limit - d.used ? _glow(t, .5) : null,
              ),
            ),
          ),
        SizedBox(width: u),
        Flexible(
          child: Text(
            '${d.limit - d.used} of ${d.limit} requests left',
            style: TextStyle(color: t.color(Tk.muted)),
          ),
        ),
      ],
    );
  }

  @override
  Widget displayHero(BuildContext context, HeroData d) {
    final t = context.tokens;
    final u = t.number(Tk.spaceUnit);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        playingTile(context, PlayingData(entry: d.entry, large: true)),
        if (d.elapsedMs != null && d.durationMs > 0)
          Padding(
            padding: EdgeInsets.symmetric(horizontal: u * 2),
            child: HeroProgress(
              data: d,
              bar: (v) => ClipRRect(
                borderRadius: BorderRadius.circular(u),
                child: LinearProgressIndicator(
                  key: const Key('track-progress'),
                  value: v,
                  minHeight: u,
                  color: t.color(Tk.accent),
                  backgroundColor: t.color(Tk.surfaceAlt),
                ),
              ),
            ),
          ),
      ],
    );
  }

  @override
  Widget fx(BuildContext context, FxSlot slot, {required bool animate}) {
    final t = context.tokens;
    return switch (slot) {
      FxSlot.snow => SnowLayer(
        color: t.color(Tk.onSurface).withValues(alpha: .8),
        animate: animate,
      ),
      FxSlot.glow => DecoratedBox(
        decoration: BoxDecoration(
          gradient: RadialGradient(
            colors: [
              t.color(Tk.accent).withValues(alpha: .18),
              t.color(Tk.accent).withValues(alpha: 0),
            ],
          ),
        ),
      ),
      FxSlot.sparkle => const SizedBox.shrink(),
    };
  }
}

class _Delta extends StatelessWidget {
  const _Delta(this.delta);

  final int delta;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    if (delta == 0) {
      return Text('–', style: TextStyle(color: t.color(Tk.muted)));
    }
    final up = delta > 0;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          up ? Icons.arrow_drop_up : Icons.arrow_drop_down,
          color: up ? t.color(Tk.accent) : t.color(Tk.danger),
        ),
        Text('${delta.abs()}'),
      ],
    );
  }
}

class _PiePainter extends CustomPainter {
  _PiePainter(this.data, this.colors, this.ring);

  final PollData data;
  final List<Color> colors;
  final Color ring;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final total = data.options.fold(0, (s, o) => s + o.votes);
    var start = -math.pi / 2;
    for (final (i, o) in data.options.indexed) {
      final sweep = total == 0
          ? 2 * math.pi / data.options.length
          : 2 * math.pi * o.votes / total;
      canvas.drawArc(
        rect.deflate(8),
        start,
        sweep,
        true,
        Paint()..color = colors[i % colors.length],
      );
      start += sweep;
    }
    canvas.drawArc(
      rect.deflate(2),
      -math.pi / 2,
      2 * math.pi * data.remaining,
      false,
      Paint()
        ..color = ring
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(_PiePainter old) => true;
}

class _TailPainter extends CustomPainter {
  _TailPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawPath(
      Path()
        ..moveTo(0, 0)
        ..lineTo(size.width, 0)
        ..lineTo(size.width * .2, size.height)
        ..close(),
      Paint()..color = color,
    );
  }

  @override
  bool shouldRepaint(_TailPainter old) => old.color != color;
}
