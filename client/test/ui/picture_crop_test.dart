import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter_test/flutter_test.dart';
import 'package:kookbox_client/ui/picture_crop.dart';
import 'package:material_ui/material_ui.dart'
    show
        ListView,
        Offset,
        Rect,
        ScrollController,
        Size,
        SizedBox,
        StatefulBuilder;

import '../support/skinned.dart';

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

  testWidgets('dragging the picture pans it instead of scrolling the sheet', (
    tester,
  ) async {
    final image = (await tester.runAsync(
      () => createTestImage(width: 400, height: 300),
    ))!;
    var crop = PictureCrop.cover(const Size(400, 300));
    final scroll = ScrollController();
    await pumpSkinned(
      tester,
      StatefulBuilder(
        builder: (context, setState) => ListView(
          controller: scroll,
          children: [
            PictureCropper(
              image: image,
              crop: crop,
              onChanged: (c) => setState(() => crop = c),
            ),
            const SizedBox(height: 2000),
          ],
        ),
      ),
    );
    await tester.drag(find.byType(PictureCropper), const Offset(40, -80));
    await tester.pump();
    expect(scroll.offset, 0);
    expect(crop.source.left, lessThan(50));
    final at = tester.getCenter(find.byType(PictureCropper));
    final mouse = TestPointer(1, PointerDeviceKind.mouse);
    await tester.sendEventToBinding(mouse.hover(at));
    await tester.sendEventToBinding(mouse.scroll(const Offset(0, -200)));
    await tester.pump();
    expect(scroll.offset, 0);
    expect(crop.zoom, greaterThan(1));
  });
}
