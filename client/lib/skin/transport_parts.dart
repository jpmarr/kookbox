import 'package:flutter/services.dart';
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

class VolumeSlider extends StatefulWidget {
  const VolumeSlider({
    super.key,
    required this.d,
    required this.value,
    required this.theme,
    required this.inset,
    this.height = 32,
  });

  final TransportData d;
  final int? value;
  final SliderThemeData theme;

  /// Half the thumb's width, so the thumb stays inside the hit area at 0 and 100.
  final double inset;
  final double height;

  @override
  State<VolumeSlider> createState() => _VolumeSliderState();
}

class _VolumeSliderState extends State<VolumeSlider> {
  var _dragging = false;

  bool get _live =>
      widget.d.live && widget.value != null && widget.d.onVolume != null;

  @override
  void didUpdateWidget(VolumeSlider old) {
    super.didUpdateWidget(old);
    if (!_live) _cancel();
  }

  @override
  void dispose() {
    _cancel();
    super.dispose();
  }

  void _cancel() {
    if (!_dragging) return;
    _dragging = false;
    widget.d.onVolumeCancel?.call();
  }

  @override
  Widget build(BuildContext context) {
    final onVolume = widget.d.onVolume, onEnd = widget.d.onVolumeEnd;
    final live = _live;
    return SizedBox(
      height: widget.height,
      child: SliderTheme(
        data: widget.theme,
        child: Slider(
          key: const Key('volume-slider'),
          value: (widget.value ?? 0).toDouble(),
          max: 100,
          padding: EdgeInsets.symmetric(horizontal: widget.inset),
          semanticFormatterCallback: (v) => 'Room volume ${v.round()}',
          onChangeStart: live ? (_) => _dragging = true : null,
          onChanged: live ? (v) => onVolume!(v.round()) : null,
          onChangeEnd: live
              ? (v) {
                  _dragging = false;
                  onEnd?.call(v.round());
                }
              : null,
        ),
      ),
    );
  }
}

class _ToggleIntent extends Intent {
  const _ToggleIntent();
}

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
          shortcuts: const {
            SingleActivator(LogicalKeyboardKey.enter): _ToggleIntent(),
            SingleActivator(LogicalKeyboardKey.numpadEnter): _ToggleIntent(),
            SingleActivator(LogicalKeyboardKey.space): _ToggleIntent(),
          },
          actions: {
            _ToggleIntent: CallbackAction<_ToggleIntent>(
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
