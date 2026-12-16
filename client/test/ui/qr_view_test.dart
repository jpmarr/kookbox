import 'package:flutter_test/flutter_test.dart';
import 'package:kookbox_client/ui/qr_view.dart';
import 'package:material_ui/material_ui.dart';
import 'package:qr/qr.dart';

void main() {
  final theme = ThemeData(
    colorScheme: ColorScheme.fromSeed(
      seedColor: const Color(0xFF3A7BD5),
      brightness: Brightness.dark,
    ),
  );

  Future<QrPainter> pumpQr(WidgetTester tester, String data) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: theme,
        home: Center(child: QrView(data, size: 300, semanticLabel: 'Join')),
      ),
    );
    final paint = tester.widget<CustomPaint>(
      find.descendant(
        of: find.byType(QrView),
        matching: find.byType(CustomPaint),
      ),
    );
    return paint.painter! as QrPainter;
  }

  for (final data in [
    'https://kookbox.test/join#t=abcDEF123_-',
    'https://kookbox.example.com:8443/pair#c=7K3MZQ9H',
  ]) {
    testWidgets('paints the same matrix as QrCode for $data', (tester) async {
      final painter = await pumpQr(tester, data);
      final reference = QrImage(
        QrCode(
          payload: QrPayload.fromString(data),
          errorCorrectLevel: QrErrorCorrectLevel.medium,
        ),
      );
      expect(painter.moduleCount, reference.moduleCount);
      for (var r = 0; r < reference.moduleCount; r++) {
        for (var c = 0; c < reference.moduleCount; c++) {
          expect(painter.image.isDark(r, c), reference.isDark(r, c));
        }
      }
    });
  }

  testWidgets('paints dark modules on a light quiet zone', (tester) async {
    final painter = await pumpQr(tester, 'https://kookbox.test/join#t=x');
    final colors = theme.colorScheme;
    final lightFirst =
        colors.surface.computeLuminance() >=
        colors.onSurface.computeLuminance();
    final light = lightFirst ? colors.surface : colors.onSurface;
    final dark = lightFirst ? colors.onSurface : colors.surface;
    expect(painter.background, light);
    expect(painter.module, dark);
    expect(
      painter.finder.computeLuminance(),
      lessThan(light.computeLuminance()),
    );
    final unit = 300 / (painter.moduleCount + 2 * qrQuietZone);
    expect(
      tester.renderObject(
        find.descendant(
          of: find.byType(QrView),
          matching: find.byType(CustomPaint),
        ),
      ),
      paints
        ..rect(rect: const Rect.fromLTWH(0, 0, 300, 300), color: light)
        ..path(color: dark, excludes: [Offset(unit * 2, unit * 2)])
        ..path(
          color: painter.finder,
          includes: [Offset(unit * 4.5, unit * 4.5)],
          excludes: [Offset(unit * 2, unit * 2)],
        ),
    );
  });

  testWidgets('has a semantics label', (tester) async {
    await pumpQr(tester, 'https://kookbox.test/join#t=x');
    expect(find.bySemanticsLabel('Join'), findsOneWidget);
  });
}
