import 'dart:math' as math;
import 'dart:ui';

import 'package:flame/components.dart';
import 'package:flame/game.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart' show Colors;

import '../motion/fx_level.dart';
import 'fx_cue.dart';

class FxGame extends FlameGame {
  FxGame({
    required this.level,
    required this.palette,
    required this.budget,
    double Function()? timeScale,
    int seed = 0,
  }) : _timeScale = timeScale ?? (() => 1),
       rng = math.Random(seed) {
    if (manualTime) _manual.add(this);
  }

  /// Games ignore frame time and move only through [stepAll].
  static bool manualTime = false;
  static final _manual = <FxGame>[];

  static void stepAll(double dt, int steps) {
    _manual.removeWhere((g) => g._retired);
    for (final g in _manual) {
      for (var i = 0; i < steps; i++) {
        g._step(dt);
      }
    }
  }

  var _stepping = false;

  void _step(double dt) {
    _stepping = true;
    try {
      update(dt);
    } finally {
      _stepping = false;
    }
  }

  final FxLevel level;
  FxPalette palette;
  final FxBudget budget;
  final double Function() _timeScale;
  final math.Random rng;

  final active = ValueNotifier<int>(0);
  bool _retired = false;

  @override
  Color backgroundColor() => Colors.transparent;

  @override
  void update(double dt) => super.update(dt * _timeScale());

  @override
  void updateTree(double dt) => manualTime && !_stepping
      ? processLifecycleEvents()
      : super.updateTree(dt);

  /// Hands back every claim; a disposed GameWidget never removes children.
  void retire() {
    _retired = true;
    for (final c in descendants().whereType<FxEffect>()) {
      c._release();
    }
  }
}

mixin FxEffect on Component, HasGameReference<FxGame> {
  int _granted = 0;

  bool get weather => false;

  int claim(int want) {
    if (game._retired) return 0;
    final granted = game.budget.take(want, weather: weather);
    _granted += granted;
    return granted;
  }

  void _release() {
    game.budget.release(_granted, weather: weather);
    _granted = 0;
  }

  @override
  void onMount() {
    super.onMount();
    game.active.value++;
  }

  @override
  void onRemove() {
    _release();
    game.active.value--;
    super.onRemove();
  }
}

enum ParticleShape { dot, quad, shard, heart }

class ParticleBatch extends Component with HasGameReference<FxGame>, FxEffect {
  ParticleBatch({
    required this.want,
    required this.shape,
    required this.colours,
    required this.spawn,
    this.gravity = 0,
    this.drag = 0,
    this.delay = 0,
    this.weather = false,
  });

  @override
  final bool weather;
  final int want;
  final ParticleShape shape;
  final List<Color> colours;

  /// Fills particle [i] of [p]; positions are layer-local.
  final void Function(Particles p, int i, math.Random rng) spawn;
  final double gravity, drag, delay;

  late final Particles p;
  double _wait = 0;

  @override
  void onMount() {
    super.onMount();
    p = Particles(claim(want));
    _wait = delay;
    for (var i = 0; i < p.count; i++) {
      spawn(p, i, game.rng);
    }
    if (p.count == 0) removeFromParent();
  }

  @override
  void update(double dt) {
    if (_wait > 0) {
      _wait -= dt;
      return;
    }
    if (p.step(dt, gravity: gravity, drag: drag) == 0) removeFromParent();
  }

  @override
  void render(Canvas canvas) {
    if (_wait > 0) return;
    switch (shape) {
      case ParticleShape.dot:
        p.renderDots(canvas, colours);
      case ParticleShape.quad || ParticleShape.shard:
        p.renderQuads(canvas, colours, shard: shape == ParticleShape.shard);
      case ParticleShape.heart:
        p.renderHearts(canvas, colours);
    }
  }
}

class Particles {
  Particles(this.count)
    : x = Float32List(count),
      y = Float32List(count),
      vx = Float32List(count),
      vy = Float32List(count),
      age = Float32List(count),
      life = Float32List(count),
      size = Float32List(count),
      angle = Float32List(count),
      spin = Float32List(count),
      sway = Float32List(count),
      colour = Uint8List(count),
      _points = Float32List(count * 2),
      _verts = Float32List(count * 24),
      _vcolours = Int32List(count * 12);

  final int count;
  final Float32List x, y, vx, vy, age, life, size, angle, spin, sway;
  final Uint8List colour;
  final Float32List _points, _verts;
  final Int32List _vcolours;
  double _t = 0;

  /// Advances every particle; returns how many are still alive.
  int step(double dt, {double gravity = 0, double drag = 0}) {
    _t += dt;
    final keep = drag <= 0 ? 1.0 : math.exp(-drag * dt);
    var alive = 0;
    for (var i = 0; i < count; i++) {
      if (age[i] >= life[i]) continue;
      age[i] += dt;
      vx[i] *= keep;
      vy[i] = vy[i] * keep + gravity * dt;
      x[i] += (vx[i] + math.sin(_t * 3 + i) * sway[i]) * dt;
      y[i] += vy[i] * dt;
      angle[i] += spin[i] * dt;
      if (age[i] < life[i]) alive++;
    }
    return alive;
  }

  double alpha(int i) {
    final t = age[i] / life[i];
    if (t >= 1) return 0;
    return t < .7 ? 1 : 1 - (t - .7) / .3;
  }

  void renderDots(Canvas canvas, List<Color> colours) {
    const steps = 3;
    for (var c = 0; c < colours.length; c++) {
      for (var s = 0; s < steps; s++) {
        var n = 0;
        var width = 0.0;
        for (var i = 0; i < count; i++) {
          if (colour[i] != c) continue;
          final a = alpha(i);
          if (a <= 0 || (a * steps).ceil() - 1 != s) continue;
          _points[n++] = x[i];
          _points[n++] = y[i];
          width = math.max(width, size[i]);
        }
        if (n == 0) continue;
        canvas.drawRawPoints(
          PointMode.points,
          Float32List.sublistView(_points, 0, n),
          Paint()
            ..color = colours[c].withValues(alpha: (s + 1) / steps)
            ..strokeWidth = width
            ..strokeCap = StrokeCap.round,
        );
      }
    }
  }

  void renderQuads(
    Canvas canvas,
    List<Color> colours, {
    bool shard = false,
    bool petal = false,
  }) {
    var v = 0, k = 0;
    for (var i = 0; i < count; i++) {
      final a = alpha(i);
      if (a <= 0) continue;
      final w = size[i] * (shard ? .35 : (petal ? .55 : 1));
      final h = size[i] * (shard ? 1.6 : (petal ? 1.1 : .6));
      final flip = shard ? 1.0 : math.cos(angle[i] * 1.7).abs() * .8 + .2;
      final c = math.cos(angle[i]), s = math.sin(angle[i]);
      final ax = c * w * .5, ay = s * w * .5;
      final bx = -s * h * .5 * flip, by = c * h * .5 * flip;
      final corners = petal
          ? _lens(x[i], y[i], ax, ay, bx, by)
          : [
              Offset(x[i] - ax - bx, y[i] - ay - by),
              Offset(x[i] + ax - bx, y[i] + ay - by),
              Offset(x[i] + ax + bx, y[i] + ay + by),
              Offset(x[i] - ax + bx, y[i] - ay + by),
            ];
      final base = colours[colour[i] % colours.length];
      final argb = base.withValues(alpha: base.a * a).toARGB32();
      for (var t = 1; t + 1 < corners.length; t++) {
        for (final p in [corners[0], corners[t], corners[t + 1]]) {
          _verts[v++] = p.dx;
          _verts[v++] = p.dy;
          _vcolours[k++] = argb;
        }
      }
    }
    if (v == 0) return;
    final vertices = Vertices.raw(
      VertexMode.triangles,
      Float32List.sublistView(_verts, 0, v),
      colors: Int32List.sublistView(_vcolours, 0, k),
    );
    canvas.drawVertices(vertices, BlendMode.dst, Paint());
    vertices.dispose();
  }

  static List<Offset> _lens(
    double x,
    double y,
    double ax,
    double ay,
    double bx,
    double by,
  ) => [
    Offset(x - bx, y - by),
    Offset(x + ax * .8 - bx * .35, y + ay * .8 - by * .35),
    Offset(x + ax * .8 + bx * .35, y + ay * .8 + by * .35),
    Offset(x + bx, y + by),
    Offset(x - ax * .8 + bx * .35, y - ay * .8 + by * .35),
    Offset(x - ax * .8 - bx * .35, y - ay * .8 - by * .35),
  ];

  void renderHearts(Canvas canvas, List<Color> colours) {
    for (var i = 0; i < count; i++) {
      final a = alpha(i);
      if (a <= 0) continue;
      canvas
        ..save()
        ..translate(x[i], y[i])
        ..rotate(angle[i])
        ..scale(size[i] / 16);
      canvas.drawPath(
        heartPath,
        Paint()
          ..color = colours[colour[i] % colours.length].withValues(alpha: a),
      );
      canvas.restore();
    }
  }
}

/// A 16-unit heart centred on the origin.
final heartPath = Path()
  ..moveTo(0, 6)
  ..cubicTo(-8, 0, -8, -7, -3.5, -7)
  ..cubicTo(-1.5, -7, 0, -5.5, 0, -4)
  ..cubicTo(0, -5.5, 1.5, -7, 3.5, -7)
  ..cubicTo(8, -7, 8, 0, 0, 6)
  ..close();
