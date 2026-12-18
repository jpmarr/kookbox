import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

import '../skin/skin_scope.dart';
import '../theme/core_tokens.dart';

const maxPictureBytes = 10 << 20;
const maxPictureZoom = 4.0;
const _maxDecodeSide = 2048;

/// A square window onto an image: [zoom] 1 covers its short side, [centre] is in image pixels.
@immutable
class PictureCrop {
  const PictureCrop._(this.image, this.zoom, this.centre);

  factory PictureCrop.cover(Size image) =>
      PictureCrop._(image, 1, image.center(Offset.zero));

  final Size image;
  final double zoom;
  final Offset centre;

  double get side => image.shortestSide / zoom;

  Rect get source => Rect.fromCenter(center: centre, width: side, height: side);

  PictureCrop panBy(Offset delta, double viewport) =>
      _at(zoom, centre - delta * (side / viewport));

  /// Zooms keeping the image point under [focal], in viewport pixels, still.
  PictureCrop zoomTo(double z, double viewport, {Offset? focal}) {
    z = z.clamp(1.0, maxPictureZoom);
    final f = focal ?? Offset(viewport / 2, viewport / 2);
    final point = source.topLeft + f * (side / viewport);
    final nextSide = image.shortestSide / z;
    final topLeft = point - f * (nextSide / viewport);
    return _at(z, topLeft + Offset(nextSide / 2, nextSide / 2));
  }

  PictureCrop _at(double z, Offset c) {
    final half = image.shortestSide / z / 2;
    return PictureCrop._(
      image,
      z,
      Offset(
        c.dx.clamp(half, image.width - half),
        c.dy.clamp(half, image.height - half),
      ),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is PictureCrop &&
      other.image == image &&
      other.zoom == zoom &&
      other.centre == centre;

  @override
  int get hashCode => Object.hash(image, zoom, centre);
}

Future<ui.Image> decodePicture(Uint8List bytes) async {
  final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
  final codec = await ui.instantiateImageCodecWithSize(
    buffer,
    getTargetSize: (w, h) {
      final scale = math.min(1.0, _maxDecodeSide / math.max(w, h));
      return ui.TargetImageSize(
        width: (w * scale).round(),
        height: (h * scale).round(),
      );
    },
  );
  final frame = await codec.getNextFrame();
  codec.dispose();
  return frame.image;
}

Future<Uint8List> renderCrop(
  ui.Image image,
  PictureCrop crop, {
  int size = 512,
}) async {
  final recorder = ui.PictureRecorder();
  final out = Rect.fromLTWH(0, 0, size.toDouble(), size.toDouble());
  Canvas(recorder, out).drawImageRect(
    image,
    crop.source,
    out,
    Paint()..filterQuality = FilterQuality.high,
  );
  final picture = recorder.endRecording();
  final img = await picture.toImage(size, size);
  picture.dispose();
  final data = await img.toByteData(format: ui.ImageByteFormat.png);
  img.dispose();
  return data!.buffer.asUint8List();
}

class PictureCropper extends StatefulWidget {
  const PictureCropper({
    super.key,
    required this.image,
    required this.crop,
    required this.onChanged,
    this.size = 196,
  });

  final ui.Image image;
  final PictureCrop crop;
  final ValueChanged<PictureCrop> onChanged;
  final double size;

  @override
  State<PictureCropper> createState() => _PictureCropperState();
}

class _PictureCropperState extends State<PictureCropper> {
  double _startZoom = 1;

  void _scroll(PointerSignalEvent e) {
    if (e is! PointerScrollEvent) return;
    final c = widget.crop;
    widget.onChanged(
      c.zoomTo(
        c.zoom * math.exp(-e.scrollDelta.dy / 400),
        widget.size,
        focal: e.localPosition,
      ),
    );
  }

  void _start(ScaleStartDetails _) => _startZoom = widget.crop.zoom;

  void _update(ScaleUpdateDetails d) {
    var c = widget.crop;
    if (d.pointerCount > 1) {
      c = c.zoomTo(_startZoom * d.scale, widget.size, focal: d.localFocalPoint);
    }
    widget.onChanged(c.panBy(d.focalPointDelta, widget.size));
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final rim = t.color(Tk.onSurface);
    return Semantics(
      label: 'Picture framing. Drag to move, pinch or scroll to zoom.',
      child: Listener(
        onPointerSignal: _scroll,
        child: RawGestureDetector(
          key: const Key('picture-cropper'),
          gestures: {
            _ClaimingScale:
                GestureRecognizerFactoryWithHandlers<_ClaimingScale>(
                  _ClaimingScale.new,
                  (r) => r
                    ..onStart = _start
                    ..onUpdate = _update,
                ),
          },
          child: MouseRegion(
            cursor: SystemMouseCursors.grab,
            child: Container(
              width: widget.size,
              height: widget.size,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: rim, width: 3),
                boxShadow: [
                  BoxShadow(
                    color: t.color(Tk.background).withValues(alpha: .55),
                    blurRadius: widget.size / 8,
                    offset: Offset(0, widget.size / 22),
                  ),
                ],
              ),
              child: ClipOval(
                child: CustomPaint(
                  size: Size.square(widget.size),
                  painter: _CropPainter(
                    widget.image,
                    widget.crop,
                    rim.withValues(alpha: .3),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Wins its pointers at once, so the sheet around it neither scrolls nor closes.
class _ClaimingScale extends ScaleGestureRecognizer {
  @override
  void addAllowedPointer(PointerDownEvent event) {
    super.addAllowedPointer(event);
    resolvePointer(event.pointer, GestureDisposition.accepted);
  }
}

class _CropPainter extends CustomPainter {
  _CropPainter(this.image, this.crop, this.guide);

  final ui.Image image;
  final PictureCrop crop;
  final Color guide;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawImageRect(
      image,
      crop.source,
      Offset.zero & size,
      Paint()..filterQuality = FilterQuality.medium,
    );
    final line = Paint()
      ..color = guide
      ..strokeWidth = 1;
    for (final f in const [1 / 3, 2 / 3]) {
      canvas
        ..drawLine(
          Offset(size.width * f, 0),
          Offset(size.width * f, size.height),
          line,
        )
        ..drawLine(
          Offset(0, size.height * f),
          Offset(size.width, size.height * f),
          line,
        );
    }
  }

  @override
  bool shouldRepaint(_CropPainter old) =>
      old.image != image || old.crop != crop || old.guide != guide;
}
