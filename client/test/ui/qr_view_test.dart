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

  test(
    'theme colours that would hide the code fall back to black on white',
    () {
      for (final (surface, onSurface, primary) in [
        (
          const Color(0x00000000),
          const Color(0xFFFFFFFF),
          const Color(0xFF2244FF),
        ),
        (
          const Color(0xFF777777),
          const Color(0xFF888888),
          const Color(0xFF808080),
        ),
      ]) {
        final (light, dark, finder) = qrColours(
          ColorScheme.fromSeed(
            seedColor: primary,
          ).copyWith(surface: surface, onSurface: onSurface, primary: primary),
        );
        expect(light.a, 1);
        expect(dark.a, 1);
        expect(contrastRatio(light, dark), greaterThanOrEqualTo(qrMinContrast));
        expect(
          contrastRatio(light, finder),
          greaterThanOrEqualTo(qrMinContrast),
        );
      }
    },
  );

  test('a readable theme keeps its own colours', () {
    const surface = Color(0xFFFFF8E7), ink = Color(0xFF101010);
    final (light, dark, _) = qrColours(
      ColorScheme.fromSeed(seedColor: ink)
          .copyWith(surface: surface, onSurface: ink),
    );
    expect((light, dark), (surface, ink));
  });

  test('loopback links are recognised', () {
    for (final (url, want) in [
      ('http://localhost:8080/join#t=a', true),
      ('http://LOCALHOST/pair#c=a', true),
      ('http://127.0.0.1:8080/x', true),
      ('http://[::1]:8080/x', true),
      ('https://box.example.ts.net/join#t=a', false),
      ('http://192.168.1.156:8080/join#t=a', false),
      ('http://127.example.org/join#t=a', false),
      ('', false),
    ]) {
      expect(isLoopbackLink(url), want, reason: url);
    }
  });

  testWidgets('the local-only hint shows only for loopback links', (
    tester,
  ) async {
    Future<void> pump(String url) => tester.pumpWidget(
      MaterialApp(
        theme: theme,
        home: Scaffold(body: LocalOnlyLinkHint(url)),
      ),
    );
    await pump('https://box.example.ts.net/join#t=a');
    expect(find.byKey(const Key('qr-local-only')), findsNothing);
    await pump('http://localhost:8080/join#t=a');
    expect(find.byKey(const Key('qr-local-only')), findsOneWidget);
  });
}
