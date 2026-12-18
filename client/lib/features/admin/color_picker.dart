import 'package:material_ui/material_ui.dart';

import '../../theme/tokens.dart';

const _rim = Color(
  0x55FFFFFF,
); // style-guard: fixed chrome over any picked colour
const _white = Color(
  0xFFFFFFFF,
); // style-guard: fixed chrome over any picked colour
const _clear = Color(
  0x00000000,
); // style-guard: fixed chrome over any picked colour
const _black = Color(
  0xFF000000,
); // style-guard: fixed chrome over any picked colour

Future<Color?> pickColor(BuildContext context, Color initial, String title) =>
    showDialog<Color>(
      context: context,
      builder: (_) => _ColorDialog(initial: initial, title: title),
    );

class _ColorDialog extends StatefulWidget {
  const _ColorDialog({required this.initial, required this.title});

  final Color initial;
  final String title;

  @override
  State<_ColorDialog> createState() => _ColorDialogState();
}

class _ColorDialogState extends State<_ColorDialog> {
  late HSVColor _hsv = HSVColor.fromColor(widget.initial);
  late final _hex = TextEditingController(text: formatHexColor(widget.initial));
  bool _hexInvalid = false;

  @override
  void dispose() {
    _hex.dispose();
    super.dispose();
  }

  void _set(HSVColor v) => setState(() {
    _hsv = v;
    _hexInvalid = false;
    _hex.text = formatHexColor(v.toColor());
  });

  @override
  Widget build(BuildContext context) {
    final colour = _hsv.toColor();
    return AlertDialog(
      title: Text(widget.title),
      content: SizedBox(
        width: 300,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AspectRatio(
              aspectRatio: 1.4,
              child: _SvPlane(hsv: _hsv, onChanged: _set),
            ),
            const SizedBox(height: 12),
            _Track(
              key: const Key('picker-hue'),
              value: _hsv.hue / 360,
              gradient: LinearGradient(
                colors: [
                  for (var h = 0; h <= 360; h += 60)
                    HSVColor.fromAHSV(1, h.toDouble(), 1, 1).toColor(),
                ],
              ),
              onChanged: (v) => _set(_hsv.withHue(v * 360)),
            ),
            const SizedBox(height: 8),
            _Track(
              key: const Key('picker-alpha'),
              value: _hsv.alpha,
              gradient: LinearGradient(
                colors: [
                  colour.withValues(alpha: 0),
                  colour.withValues(alpha: 1),
                ],
              ),
              onChanged: (v) => _set(_hsv.withAlpha(v)),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: colour,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: _rim),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextField(
                    key: const Key('picker-hex'),
                    controller: _hex,
                    decoration: InputDecoration(
                      labelText: '#AARRGGBB',
                      errorText: _hexInvalid ? 'Not a colour' : null,
                    ),
                    onChanged: (s) {
                      final c = parseHexColor(s.trim());
                      setState(() {
                        _hexInvalid = c == null;
                        if (c != null) _hsv = HSVColor.fromColor(c);
                      });
                    },
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const Key('picker-done'),
          onPressed: _hexInvalid ? null : () => Navigator.pop(context, colour),
          child: const Text('Use colour'),
        ),
      ],
    );
  }
}

class _SvPlane extends StatelessWidget {
  const _SvPlane({required this.hsv, required this.onChanged});

  final HSVColor hsv;
  final ValueChanged<HSVColor> onChanged;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      void at(Offset p) => onChanged(
        hsv
            .withSaturation((p.dx / box.maxWidth).clamp(0, 1))
            .withValue(1 - (p.dy / box.maxHeight).clamp(0, 1)),
      );
      return GestureDetector(
        onPanDown: (d) => at(d.localPosition),
        onPanUpdate: (d) => at(d.localPosition),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: Stack(
            fit: StackFit.expand,
            children: [
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      _white,
                      HSVColor.fromAHSV(1, hsv.hue, 1, 1).toColor(),
                    ],
                  ),
                ),
              ),
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [_clear, _black],
                  ),
                ),
              ),
              Positioned(
                left: hsv.saturation * box.maxWidth - 9,
                top: (1 - hsv.value) * box.maxHeight - 9,
                child: Container(
                  width: 18,
                  height: 18,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: _white, width: 3),
                    boxShadow: const [BoxShadow(blurRadius: 4)],
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}

class _Track extends StatelessWidget {
  const _Track({
    super.key,
    required this.value,
    required this.gradient,
    required this.onChanged,
  });

  final double value;
  final Gradient gradient;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      void at(Offset p) => onChanged((p.dx / box.maxWidth).clamp(0, 1));
      return GestureDetector(
        onPanDown: (d) => at(d.localPosition),
        onPanUpdate: (d) => at(d.localPosition),
        child: SizedBox(
          height: 22,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned.fill(
                top: 5,
                bottom: 5,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: gradient,
                    borderRadius: BorderRadius.circular(6),
                  ),
                ),
              ),
              Positioned(
                left: value * box.maxWidth - 11,
                child: Container(
                  width: 22,
                  height: 22,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: _white,
                    boxShadow: const [BoxShadow(blurRadius: 4)],
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}
