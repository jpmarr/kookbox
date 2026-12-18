import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

const maxStars = 3;

/// Three stars set by a tap or a drag across them; dragging off the left clears.
/// The pointer is claimed on contact, so a drag here never swipes the tile it sits on.
class StarRater extends StatefulWidget {
  const StarRater({
    super.key,
    required this.value,
    required this.colour,
    required this.emptyColour,
    this.onRate,
    this.size = 16,
    this.label = 'Your rating',
  });

  final int value;
  final Color colour, emptyColour;

  /// Null shows the rating read-only.
  final ValueChanged<int>? onRate;
  final double size;
  final String label;

  @override
  State<StarRater> createState() => _StarRaterState();
}

class _StarRaterState extends State<StarRater> {
  int? _drag;
  int? _pointer;

  double get _pad => widget.size * .25;
  double get _step => widget.size + _pad;

  int _at(double x) {
    if (x < _pad) return 0;
    return ((x - _pad) / _step).floor().clamp(0, maxStars - 1) + 1;
  }

  void _commit(int stars) {
    setState(() => _drag = null);
    if (stars != widget.value) widget.onRate?.call(stars);
  }

  KeyEventResult _key(FocusNode _, KeyEvent e) {
    if (e is! KeyDownEvent && e is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final v = widget.value;
    final next = switch (e.logicalKey) {
      LogicalKeyboardKey.arrowRight || LogicalKeyboardKey.arrowUp => v + 1,
      LogicalKeyboardKey.arrowLeft || LogicalKeyboardKey.arrowDown => v - 1,
      LogicalKeyboardKey.digit0 || LogicalKeyboardKey.numpad0 => 0,
      LogicalKeyboardKey.digit1 || LogicalKeyboardKey.numpad1 => 1,
      LogicalKeyboardKey.digit2 || LogicalKeyboardKey.numpad2 => 2,
      LogicalKeyboardKey.digit3 || LogicalKeyboardKey.numpad3 => 3,
      _ => null,
    };
    if (next == null) return KeyEventResult.ignored;
    _commit(next.clamp(0, maxStars));
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final onRate = widget.onRate;
    final shown = _drag ?? widget.value;
    final stars = Padding(
      padding: EdgeInsets.symmetric(horizontal: _pad / 2, vertical: _pad),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < maxStars; i++)
            Padding(
              padding: EdgeInsets.only(left: _pad / 2, right: _pad / 2),
              child: Icon(
                i < shown ? Icons.star_rounded : Icons.star_outline_rounded,
                key: Key('star-${i + 1}'),
                size: widget.size,
                color: i < shown ? widget.colour : widget.emptyColour,
              ),
            ),
        ],
      ),
    );
    final semantics = '$shown of $maxStars stars';
    if (onRate == null) {
      return Semantics(
        label: '${widget.label}: $semantics',
        excludeSemantics: true,
        child: stars,
      );
    }
    return Focus(
      onKeyEvent: _key,
      child: Semantics(
        slider: true,
        label: widget.label,
        value: semantics,
        increasedValue: '${(shown + 1).clamp(0, maxStars)} of $maxStars stars',
        decreasedValue: '${(shown - 1).clamp(0, maxStars)} of $maxStars stars',
        onIncrease: () => _commit((widget.value + 1).clamp(0, maxStars)),
        onDecrease: () => _commit((widget.value - 1).clamp(0, maxStars)),
        excludeSemantics: true,
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          child: RawGestureDetector(
            gestures: {
              EagerGestureRecognizer:
                  GestureRecognizerFactoryWithHandlers<EagerGestureRecognizer>(
                    () => EagerGestureRecognizer(
                      allowedButtonsFilter: (b) => b == kPrimaryButton,
                    ),
                    (_) {},
                  ),
            },
            child: Listener(
              key: const Key('star-rater'),
              behavior: HitTestBehavior.opaque,
              onPointerDown: (e) {
                if (_pointer != null || e.buttons != kPrimaryButton) return;
                _pointer = e.pointer;
                setState(() => _drag = _at(e.localPosition.dx));
              },
              onPointerMove: (e) {
                if (e.pointer != _pointer) return;
                final v = _at(e.localPosition.dx);
                if (v != _drag) setState(() => _drag = v);
              },
              onPointerUp: (e) {
                if (e.pointer != _pointer) return;
                _pointer = null;
                _commit(_at(e.localPosition.dx));
              },
              onPointerCancel: (e) {
                if (e.pointer != _pointer) return;
                _pointer = null;
                setState(() => _drag = null);
              },
              child: stars,
            ),
          ),
        ),
      ),
    );
  }
}
