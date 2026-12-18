import 'package:material_ui/material_ui.dart';

import 'skin.dart';

class PaintedKnob extends SliderComponentShape {
  const PaintedKnob(this.size, this.draw);

  final Size size;
  final void Function(Canvas canvas, Rect rect, bool enabled) draw;

  @override
  Size getPreferredSize(bool isEnabled, bool isDiscrete) => size;

  @override
  void paint(
    PaintingContext context,
    Offset center, {
    required Animation<double> activationAnimation,
    required Animation<double> enableAnimation,
    required bool isDiscrete,
    required TextPainter labelPainter,
    required RenderBox parentBox,
    required SliderThemeData sliderTheme,
    required TextDirection textDirection,
    required double value,
    required double textScaleFactor,
    required Size sizeWithOverflow,
  }) => draw(
    context.canvas,
    Rect.fromCenter(center: center, width: size.width, height: size.height),
    enableAnimation.value > .5,
  );
}

IconData volumeIcon(int? v) => switch (v) {
  null || 0 => Icons.volume_off_rounded,
  < 40 => Icons.volume_down_rounded,
  _ => Icons.volume_up_rounded,
};

/// The room volume slider: 0–100, reporting whole steps.
class VolumeSlider extends StatelessWidget {
  const VolumeSlider({
    super.key,
    required this.d,
    required this.value,
    required this.theme,
    this.height = 32,
  });

  final TransportData d;
  final int? value;
  final SliderThemeData theme;
  final double height;

  @override
  Widget build(BuildContext context) {
    final onVolume = d.onVolume, onEnd = d.onVolumeEnd;
    final live = value != null && onVolume != null;
    return SizedBox(
      height: height,
      child: SliderTheme(
        data: theme,
        child: Slider(
          key: const Key('volume-slider'),
          value: (value ?? 0).toDouble(),
          max: 100,
          padding: EdgeInsets.zero,
          semanticFormatterCallback: (v) => 'Room volume ${v.round()}',
          onChanged: live ? (v) => onVolume(v.round()) : null,
          onChangeEnd: live && onEnd != null ? (v) => onEnd(v.round()) : null,
        ),
      ),
    );
  }
}

/// A play/pause hit target that reads and acts like a button.
class TransportToggle extends StatelessWidget {
  const TransportToggle({super.key, required this.d, required this.child});

  final TransportData d;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final onTap = d.canToggle ? d.onToggle : null;
    final label = d.paused ? 'Resume the room' : 'Pause the room';
    return Tooltip(
      message: label,
      child: Semantics(
        button: true,
        enabled: onTap != null,
        label: label,
        onTap: onTap,
        excludeSemantics: true,
        child: FocusableActionDetector(
          enabled: onTap != null,
          mouseCursor: onTap == null
              ? SystemMouseCursors.basic
              : SystemMouseCursors.click,
          actions: {
            ActivateIntent: CallbackAction<ActivateIntent>(
              onInvoke: (_) {
                onTap?.call();
                return null;
              },
            ),
          },
          child: GestureDetector(
            key: const Key('transport-toggle'),
            onTap: onTap,
            child: Opacity(opacity: onTap == null ? .5 : 1, child: child),
          ),
        ),
      ),
    );
  }
}
