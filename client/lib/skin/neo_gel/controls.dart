import 'package:material_ui/material_ui.dart';

import '../../motion/motion_scope.dart';
import '../../theme/core_tokens.dart';
import '../../theme/tokens.dart';
import '../skin.dart';
import '../skin_scope.dart';
import '../transport_parts.dart';
import 'materials.dart';

class NeoGelTabBar extends StatelessWidget {
  const NeoGelTabBar(this.d, {super.key});

  final TabBarData d;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final motion = MotionScope.of(context).profile;
    return GlassPanel(
      radius: 24,
      base: Color.lerp(
        t.color(Tk.backgroundAlt),
        t.color(Tk.background),
        .2,
      )!.withValues(alpha: .72),
      rim: .12,
      blur: true,
      padding: const EdgeInsets.all(8),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (i, (icon, label)) in d.tabs.indexed)
            Padding(
              padding: const EdgeInsets.only(right: 4),
              child: _Tab(
                key: ValueKey('tab-$i'),
                icon: icon,
                label: label,
                selected: i == d.selected,
                onTap: () => d.onSelect(i),
                duration: motion.toggle,
                curve: motion.move,
              ),
            ),
        ],
      ),
    );
  }
}

class _Tab extends StatelessWidget {
  const _Tab({
    super.key,
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
    required this.duration,
    required this.curve,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final Duration duration;
  final Curve curve;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final fg = selected ? t.color(Tk.onSurface) : glassWhite(t, .6);
    final body = AnimatedSize(
      duration: duration,
      curve: curve,
      alignment: Alignment.centerLeft,
      child: SizedBox(
        height: 44,
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: selected ? 16 : 12),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 20, color: fg),
              if (selected) ...[
                const SizedBox(width: 8),
                Text(label, style: figtree(14, 700, fg)),
              ],
            ],
          ),
        ),
      ),
    );
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      onTap: onTap,
      excludeSemantics: true,
      child: Tooltip(
        message: label,
        child: InkWell(
          borderRadius: BorderRadius.circular(22),
          onTap: onTap,
          child: Stack(
            children: [
              Positioned.fill(
                child: AnimatedOpacity(
                  opacity: selected ? 1 : 0,
                  duration: duration,
                  curve: curve,
                  child: const GelSurface(
                    kind: GelKind.glass,
                    radius: 22,
                    child: SizedBox.expand(),
                  ),
                ),
              ),
              body,
            ],
          ),
        ),
      ),
    );
  }
}

class NeoGelProgress extends StatelessWidget {
  const NeoGelProgress({
    super.key,
    required this.value,
    this.height = 6,
    this.transport,
  });

  final double value, height;
  final TransportData? transport;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final v = value.clamp(0.0, 1.0);
    final knob = height * 2.4;
    final pause = transport?.paused ?? false ? transport : null;
    final paused = pause != null;
    return SizedBox(
      key: const Key('track-progress'),
      height: knob,
      child: LayoutBuilder(
        builder: (context, box) {
          final x = box.maxWidth * v;
          return Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.centerLeft,
            children: [
              Container(
                height: height,
                decoration: BoxDecoration(
                  color: glassWhite(t, .14),
                  borderRadius: BorderRadius.circular(height),
                ),
              ),
              Container(
                width: x,
                height: height,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(height),
                  color: paused ? glassWhite(t, .4) : null,
                  gradient: paused
                      ? null
                      : LinearGradient(
                          colors: [t.color(Tk.accent), t.color(NgTk.accentAlt)],
                        ),
                  boxShadow: paused
                      ? null
                      : [
                          BoxShadow(
                            color: t.color(Tk.accent).withValues(alpha: .7),
                            blurRadius: 12,
                          ),
                        ],
                ),
              ),
              if (pause == null)
                Positioned(left: x - knob / 2, child: _knob(t, knob))
              else
                Positioned.fill(
                  child: PausedHandle(
                    value: v,
                    transport: pause,
                    knobSize: height * 3.6,
                    avatarSize: height * 3.6,
                    knob: _knob(
                      t,
                      height * 3.6,
                      child: Icon(
                        Icons.pause_rounded,
                        size: height * 2.6,
                        color: t.color(Tk.background).withValues(alpha: 1),
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }

  Widget _knob(ThemeTokens t, double size, {Widget? child}) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: t.color(Tk.onSurface),
      boxShadow: [
        BoxShadow(color: glassWhite(t, .2), spreadRadius: height * .6),
        BoxShadow(
          color: t.color(NgTk.accentAlt).withValues(alpha: .9),
          blurRadius: 14,
        ),
      ],
    ),
    child: child,
  );
}
