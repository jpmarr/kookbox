import 'dart:convert';
import 'dart:ui' as ui;
import 'dart:ui' show Offset, Rect, Size;

import 'package:flutter_test/flutter_test.dart';
import 'package:kookbox_client/ui/picture_crop.dart';

final onePixelPng = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==',
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('cover frames the centred square of the short side', () {
    final c = PictureCrop.cover(const Size(400, 300));
    expect(c.zoom, 1);
    expect(c.source, const Rect.fromLTWH(50, 0, 300, 300));
  });

  test('panning moves the opposite way and stays inside the image', () {
    final c = PictureCrop.cover(const Size(400, 300));
    expect(
      c.panBy(const Offset(20, 0), 150).source,
      const Rect.fromLTWH(10, 0, 300, 300),
    );
    expect(c.panBy(const Offset(-500, 90), 150).source.left, 100);
    expect(c.panBy(const Offset(0, 90), 150).source.top, 0);
  });

  test('zoom clamps to 1–4x and keeps the focal point still', () {
    final c = PictureCrop.cover(const Size(400, 300));
    expect(c.zoomTo(9, 150).zoom, maxPictureZoom);
    expect(c.zoomTo(.2, 150).zoom, 1);
    final z = c.zoomTo(2, 150, focal: const Offset(0, 0));
    expect(z.source, const Rect.fromLTWH(50, 0, 150, 150));
    final back = z.zoomTo(1, 150);
    expect(back.source.width, 300);
    expect(back.source.left, inInclusiveRange(0, 100));
  });

  test('decodes and renders a square PNG', () async {
    final image = await decodePicture(onePixelPng);
    expect(image.width, 1);
    final png = await renderCrop(
      image,
      PictureCrop.cover(const Size(1, 1)),
      size: 32,
    );
    final codec = await ui.instantiateImageCodec(png);
    final frame = await codec.getNextFrame();
    expect(frame.image.width, 32);
    expect(frame.image.height, 32);
  });

  test('a file that is not an image fails to decode', () async {
    await expectLater(
      decodePicture(utf8.encode('<svg xmlns="http://www.w3.org/2000/svg"/>')),
      throwsA(anything),
    );
  });
}
