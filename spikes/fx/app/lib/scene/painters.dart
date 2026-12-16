import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';

class Shaders {
  static late final ui.FragmentProgram bg;
  static late final ui.FragmentProgram gel;

  static Future<void> load() async {
    bg = await ui.FragmentProgram.fromAsset('shaders/bg.frag');
    gel = await ui.FragmentProgram.fromAsset('shaders/gel.frag');
  }
}

const tintA = Color(0xFF1B2A6B);
const tintB = Color(0xFF7A3FA0);

void _setColor(ui.FragmentShader s, int i, Color c) {
  s
    ..setFloat(i, c.r)
    ..setFloat(i + 1, c.g)
    ..setFloat(i + 2, c.b)
    ..setFloat(i + 3, c.a);
}

class BackgroundPainter extends CustomPainter {
  BackgroundPainter({required this.time, required this.shader, required this.octaves, required this.grain})
    : super(repaint: shader == null ? null : time);

  final ValueListenable<double> time;
  final ui.FragmentShader? shader;
  final int octaves;
  final double grain;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final s = shader;
    if (s == null) {
      canvas.drawRect(
        rect,
        Paint()..shader = ui.Gradient.linear(rect.topCenter, rect.bottomCenter, const [tintA, tintB]),
      );
      return;
    }
    s
      ..setFloat(0, size.width)
      ..setFloat(1, size.height)
      ..setFloat(2, time.value);
    _setColor(s, 3, tintA);
    _setColor(s, 7, tintB);
    s
      ..setFloat(11, octaves.toDouble())
      ..setFloat(12, grain);
    canvas.drawRect(rect, Paint()..shader = s);
  }

  @override
  bool shouldRepaint(BackgroundPainter old) =>
      old.shader != shader || old.octaves != octaves || old.grain != grain;
}

class GelPainter extends CustomPainter {
  GelPainter({required this.time, required this.shader, required this.tint, required this.radius})
    : super(repaint: shader == null ? null : time);

  final ValueListenable<double> time;
  final ui.FragmentShader? shader;
  final Color tint;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final rrect = RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(radius));
    final s = shader;
    if (s == null) {
      canvas.drawRRect(rrect, Paint()..color = tint);
      return;
    }
    s
      ..setFloat(0, size.width)
      ..setFloat(1, size.height)
      ..setFloat(2, radius)
      ..setFloat(3, time.value);
    _setColor(s, 4, tint);
    canvas.drawRect(Offset.zero & size, Paint()..shader = s);
  }

  @override
  bool shouldRepaint(GelPainter old) => old.shader != shader || old.tint != tint || old.radius != radius;
}
