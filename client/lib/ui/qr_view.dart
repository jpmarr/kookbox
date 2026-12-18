import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:qr/qr.dart';

const qrQuietZone = 4;
const qrMinContrast = 7.0;
const _qrWhite = Color(0xFFFFFFFF); // style-guard: QR scannability fallback
const _qrBlack = Color(0xFF000000); // style-guard: QR scannability fallback

double contrastRatio(Color a, Color b) {
  final la = a.computeLuminance(), lb = b.computeLuminance();
  return (max(la, lb) + .05) / (min(la, lb) + .05);
}

/// Opaque background, module and finder colours that a phone can scan, whatever the theme.
(Color, Color, Color) qrColours(ColorScheme colors) {
  final a = colors.surface.withValues(alpha: 1);
  final b = colors.onSurface.withValues(alpha: 1);
  var (light, dark) = a.computeLuminance() >= b.computeLuminance()
      ? (a, b)
      : (b, a);
  if (contrastRatio(light, dark) < qrMinContrast) {
    (light, dark) = (_qrWhite, _qrBlack);
  }
  final primary = colors.primary.withValues(alpha: 1);
  final finder =
      contrastRatio(primary, light) >= qrMinContrast &&
          primary.computeLuminance() < light.computeLuminance()
      ? primary
      : dark;
  return (light, dark, finder);
}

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
    // Many phone scanners cannot read inverted codes, so modules are always the darker colour.
    final (light, dark, finder) = qrColours(Theme.of(context).colorScheme);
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

bool isLoopbackLink(String url) {
  final host = Uri.tryParse(url)?.host.toLowerCase() ?? '';
  if (host == 'localhost' || host == '::1') return true;
  final octets = host.split('.').map(int.tryParse).toList();
  return octets.length == 4 &&
      octets.every((o) => o != null && o >= 0 && o <= 255) &&
      octets.first == 127;
}

class LocalOnlyLinkHint extends StatelessWidget {
  const LocalOnlyLinkHint(this.url, {super.key, this.width, this.style});

  final String url;
  final double? width;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    if (!isLoopbackLink(url)) return const SizedBox.shrink();
    final base = style ?? Theme.of(context).textTheme.bodySmall;
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: SizedBox(
        width: width,
        child: Text(
          "Phones can't open this code. Set KOOKBOX_JOIN_URL.",
          key: const Key('qr-local-only'),
          textAlign: TextAlign.center,
          style: base?.copyWith(color: Theme.of(context).colorScheme.error),
        ),
      ),
    );
  }
}
