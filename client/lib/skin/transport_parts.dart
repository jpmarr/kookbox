import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/core_tokens.dart';
import '../ui/avatar.dart';
import 'skin.dart';
import 'skin_scope.dart';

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

IconData volumeIcon(int? v, {bool local = false}) => switch (v) {
  _ when local => Icons.headphones,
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
    this.height = 32,
  });

  final TransportData d;
  final int? value;
  final SliderThemeData theme;
  final double height;

  @override
  State<VolumeSlider> createState() => _VolumeSliderState();
}

class _VolumeSliderState extends State<VolumeSlider> {
  var _dragging = false;

  bool get _live =>
      (widget.d.live || widget.d.localVolume) &&
      widget.value != null &&
      widget.d.onVolume != null;

  @override
  void didUpdateWidget(VolumeSlider old) {
    super.didUpdateWidget(old);
    if (!_live || old.d.localVolume != widget.d.localVolume) _dragging = false;
  }

  @override
  void dispose() {
    if (_dragging) {
      if (widget.d.onVolumeCancel case final cancel?) scheduleMicrotask(cancel);
    }
    super.dispose();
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
          semanticFormatterCallback: (v) =>
              '${widget.d.localVolume ? 'This device’s volume' : 'Room volume'} '
              '${v.round()}',
          onChangeStart: live ? (_) => _dragging = true : null,
          onChanged: live
              ? (v) {
                  if (_dragging) onVolume!(v.round());
                }
              : null,
          onChangeEnd: live
              ? (v) {
                  if (!_dragging) return;
                  _dragging = false;
                  onEnd?.call(v.round());
                }
              : null,
        ),
      ),
    );
  }
}

class _PressIntent extends Intent {
  const _PressIntent();
}

class TransportToggle extends StatelessWidget {
  const TransportToggle({super.key, required this.d, required this.child});

  final TransportData d;
  final Widget child;

  @override
  Widget build(BuildContext context) => TransportButton(
    buttonKey: const Key('transport-toggle'),
    label: d.paused ? 'Resume the room' : 'Pause the room',
    onTap: d.canToggle ? d.onToggle : null,
    child: child,
  );
}

class TransportSkip extends StatelessWidget {
  const TransportSkip({super.key, required this.d, required this.child});

  final TransportData d;
  final Widget child;

  @override
  Widget build(BuildContext context) => TransportButton(
    buttonKey: const Key('transport-skip'),
    label: 'Skip this track',
    onTap: d.canSkip ? d.onSkip : null,
    child: child,
  );
}

class TransportButton extends StatefulWidget {
  const TransportButton({
    super.key,
    required this.buttonKey,
    required this.label,
    required this.onTap,
    required this.child,
  });

  final Key buttonKey;
  final String label;
  final VoidCallback? onTap;
  final Widget child;

  @override
  State<TransportButton> createState() => _TransportButtonState();
}

class _TransportButtonState extends State<TransportButton> {
  var _focused = false;

  @override
  Widget build(BuildContext context) {
    final onTap = widget.onTap, label = widget.label;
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
          onShowFocusHighlight: (v) => setState(() => _focused = v),
          mouseCursor: onTap == null
              ? SystemMouseCursors.basic
              : SystemMouseCursors.click,
          shortcuts: const {
            SingleActivator(LogicalKeyboardKey.enter): _PressIntent(),
            SingleActivator(LogicalKeyboardKey.numpadEnter): _PressIntent(),
            SingleActivator(LogicalKeyboardKey.space): _PressIntent(),
          },
          actions: {
            _PressIntent: CallbackAction<_PressIntent>(
              onInvoke: (_) {
                onTap?.call();
                return null;
              },
            ),
          },
          child: GestureDetector(
            key: widget.buttonKey,
            onTap: onTap,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Opacity(opacity: onTap == null ? .5 : 1, child: widget.child),
                if (_focused)
                  Positioned.fill(
                    left: -3,
                    top: -3,
                    right: -3,
                    bottom: -3,
                    child: IgnorePointer(
                      child: DecoratedBox(
                        key: const Key('transport-focus'),
                        decoration: BoxDecoration(
                          border: Border.all(
                            color: context.tokens.color(Tk.onSurface),
                            width: 2,
                          ),
                          borderRadius: BorderRadius.circular(6),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class PausedHandle extends StatelessWidget {
  const PausedHandle({
    super.key,
    required this.value,
    required this.transport,
    required this.knob,
    required this.knobSize,
    required this.avatarSize,
  });

  final double value;
  final TransportData transport;
  final Widget knob;
  final double knobSize, avatarSize;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final width = box.maxWidth, height = box.maxHeight;
      final x = width * value.clamp(0.0, 1.0);
      final gap = knobSize / 4;
      var avatarLeft = x + knobSize / 2 + gap;
      if (avatarLeft + avatarSize > width) {
        avatarLeft = x - knobSize / 2 - gap - avatarSize;
      }
      final by = transport.pausedBy;
      return Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            left: x - knobSize / 2,
            top: (height - knobSize) / 2,
            child: Semantics(
              key: const Key('paused-by'),
              label: transport.status,
              child: SizedBox.square(dimension: knobSize, child: knob),
            ),
          ),
          if (by != null)
            Positioned(
              key: const Key('pauser'),
              left: avatarLeft,
              top: (height - avatarSize) / 2,
              child: actorBadge(by, avatarSize),
            ),
        ],
      );
    },
  );
}
