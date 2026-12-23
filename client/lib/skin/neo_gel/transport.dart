import 'package:material_ui/material_ui.dart';

import '../../theme/core_tokens.dart';
import '../../theme/tokens.dart';
import '../skin.dart';
import '../skin_scope.dart';
import '../transport_parts.dart';
import 'materials.dart';

class NeoGelTransportBar extends StatelessWidget {
  const NeoGelTransportBar(
    this.d, {
    super.key,
    this.scale = 1,
    this.compact = false,
  });

  final TransportData d;
  final double scale;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final volume = d.volume;
    return SizedBox(
      key: const Key('transport-bar'),
      height: 34 * scale,
      child: Row(
        children: [
          if (d.onToggle != null)
            TransportToggle(
              d: d,
              child: _button(
                t,
                d.paused ? Icons.play_arrow_rounded : Icons.pause_rounded,
                accent: d.paused,
              ),
            ),
          if (d.onToggle != null && d.onSkip != null)
            SizedBox(width: 8 * scale),
          if (d.onSkip != null)
            TransportSkip(d: d, child: _button(t, Icons.skip_next_rounded)),
          if ((d.onToggle != null || d.onSkip != null) && volume != null)
            SizedBox(width: 12 * scale),
          if (volume != null)
            Expanded(
              child: ValueListenableBuilder<int?>(
                valueListenable: volume,
                builder: (context, v, _) => Row(
                  children: [
                    if (!compact || d.localVolume) ...[
                      Icon(
                        volumeIcon(v, local: d.localVolume),
                        size: 18 * scale,
                        color: glassWhite(t, .7),
                      ),
                      SizedBox(width: 8 * scale),
                    ],
                    Expanded(
                      child: VolumeSlider(
                        d: d,
                        value: v,
                        height: 32 * scale,
                        theme: _sliderTheme(context, t),
                      ),
                    ),
                    if (!compact)
                      SizedBox(
                        width: 30 * scale,
                        child: Text(
                          v == null ? '–' : '$v',
                          key: const Key('volume-value'),
                          textAlign: TextAlign.right,
                          style: figtree(12 * scale, 750, glassWhite(t, .85)),
                        ),
                      ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _button(ThemeTokens t, IconData icon, {bool accent = false}) {
    final smoke = Color.lerp(_dockBase(t), t.color(Tk.onSurface), .28)!;
    return SizedBox(
      width: 46 * scale,
      height: 32 * scale,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16 * scale),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: .55),
              blurRadius: 2,
              offset: const Offset(0, 1),
            ),
          ],
        ),
        child: GelSurface(
          kind: GelKind.candy,
          radius: 16 * scale,
          tint: accent ? t.color(Tk.accent) : smoke,
          halo: false,
          child: Center(
            child: Icon(
              icon,
              size: 20 * scale,
              color: t.color(accent ? Tk.onAccent : Tk.onSurface),
            ),
          ),
        ),
      ),
    );
  }

  SliderThemeData _sliderTheme(BuildContext context, ThemeTokens t) {
    final ink = t.color(Tk.onSurface);
    final shade = Color.lerp(ink, t.color(Tk.background), .22)!;
    return SliderTheme.of(context).copyWith(
      trackHeight: 6 * scale,
      trackShape: const RoundedRectSliderTrackShape(),
      activeTrackColor: ink.withValues(alpha: .85),
      inactiveTrackColor: t.color(Tk.background).withValues(alpha: .45),
      disabledActiveTrackColor: glassWhite(t, .25),
      disabledInactiveTrackColor: glassWhite(t, .1),
      overlayColor: glassWhite(t, .1),
      overlayShape: RoundSliderOverlayShape(overlayRadius: 14 * scale),
      thumbShape: PaintedKnob(Size(26 * scale, 18 * scale), (canvas, r, on) {
        final rr = RRect.fromRectAndRadius(r, Radius.circular(r.height / 2));
        canvas.drawShadow(Path()..addRRect(rr), Colors.black, 3, true);
        canvas.drawRRect(
          rr,
          Paint()
            ..shader = LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: on
                  ? [ink, Color.lerp(ink, shade, .6)!, shade, ink]
                  : [shade, shade, shade, shade],
              stops: const [0, .5, .51, 1],
            ).createShader(r),
        );
        canvas.drawRRect(
          rr.deflate(.5),
          Paint()
            ..style = PaintingStyle.stroke
            ..color = ink.withValues(alpha: .6),
        );
      }),
    );
  }
}

const _compactWidth = 320.0;

Color _dockBase(ThemeTokens t) =>
    Color.lerp(t.color(Tk.backgroundAlt), t.color(Tk.background), .2)!;

class NeoGelDock extends StatelessWidget {
  const NeoGelDock(this.d, {super.key});

  final DockData d;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final transport = d.transport;
    final request = d.request;
    final controls = transport != null && transport.hasControls;
    if (!controls) {
      return Align(
        alignment: Alignment.centerRight,
        heightFactor: 1,
        child: request,
      );
    }
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(32),
        boxShadow: [
          const BoxShadow(
            color: Colors.black,
            blurRadius: 10,
            blurStyle: BlurStyle.outer,
          ),
          const BoxShadow(
            color: Colors.black,
            blurRadius: 32,
            blurStyle: BlurStyle.outer,
          ),
        ],
      ),
      child: GlassPanel(
        key: const Key('dock'),
        radius: 32,
        base: _dockBase(t).withValues(alpha: .72),
        rim: .12,
        blur: true,
        clipChild: false,
        padding: const EdgeInsets.fromLTRB(14, 6, 6, 6),
        child: Row(
          children: [
            Expanded(
              child: LayoutBuilder(
                builder: (context, c) {
                  final compact =
                      transport.onSkip != null && c.maxWidth < _compactWidth;
                  return NeoGelTransportBar(
                    transport,
                    scale: compact ? 1 : 1.2,
                    compact: compact,
                  );
                },
              ),
            ),
            const SizedBox(width: 12),
            request,
          ],
        ),
      ),
    );
  }
}
