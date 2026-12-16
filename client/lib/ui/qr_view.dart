import 'package:material_ui/material_ui.dart';
import 'package:qr/qr.dart';

const qrQuietZone = 4;

class QrView extends StatefulWidget {
  const QrView(this.data, {super.key, this.size, this.semanticLabel});

  final String data;
  final double? size;
  final String? semanticLabel;

  @override
  State<QrView> createState() => _QrViewState();
}

class _QrViewState extends State<QrView> {
  late QrImage _image;

  @override
  void initState() {
    super.initState();
    _image = _encode(widget.data);
  }

  @override
  void didUpdateWidget(QrView old) {
    super.didUpdateWidget(old);
    if (old.data != widget.data) _image = _encode(widget.data);
  }

  static QrImage _encode(String data) => QrImage(
    QrCode(
      payload: QrPayload.fromString(data),
      errorCorrectLevel: QrErrorCorrectLevel.medium,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    // Many phone scanners cannot read inverted codes, so modules are always the darker colour.
    final (
      light,
      dark,
    ) = colors.surface.computeLuminance() >= colors.onSurface.computeLuminance()
        ? (colors.surface, colors.onSurface)
        : (colors.onSurface, colors.surface);
    final finder =
        colors.primary.computeLuminance() < light.computeLuminance() / 2
        ? colors.primary
        : dark;
    final paint = CustomPaint(
      painter: QrPainter(
        image: _image,
        background: light,
        module: dark,
        finder: finder,
      ),
    );
    return Semantics(
      label: widget.semanticLabel ?? 'QR code',
      image: true,
      excludeSemantics: true,
      child: widget.size == null
          ? AspectRatio(aspectRatio: 1, child: paint)
          : SizedBox.square(dimension: widget.size, child: paint),
    );
  }
}

class QrPainter extends CustomPainter {
  QrPainter({
    required this.image,
    required this.background,
    required this.module,
    required this.finder,
  });

  final QrImage image;
  final Color background;
  final Color module;
  final Color finder;

  int get moduleCount => image.moduleCount;

  bool _inFinder(int row, int col) {
    final far = moduleCount - 7;
    return (row < 7 && col < 7) ||
        (row < 7 && col >= far) ||
        (row >= far && col < 7);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final side = size.shortestSide;
    final unit = side / (moduleCount + 2 * qrQuietZone);
    canvas.drawRect(
      Offset.zero & Size.square(side),
      Paint()..color = background,
    );
    final modules = Path();
    final finders = Path();
    for (var r = 0; r < moduleCount; r++) {
      for (var c = 0; c < moduleCount; c++) {
        if (!image.isDark(r, c)) continue;
        final rect = Rect.fromLTWH(
          (c + qrQuietZone) * unit,
          (r + qrQuietZone) * unit,
          unit,
          unit,
        );
        (_inFinder(r, c) ? finders : modules).addRect(rect);
      }
    }
    canvas
      ..drawPath(modules, Paint()..color = module)
      ..drawPath(finders, Paint()..color = finder);
  }

  @override
  bool shouldRepaint(QrPainter old) =>
      old.image != image ||
      old.background != background ||
      old.module != module ||
      old.finder != finder;
}
