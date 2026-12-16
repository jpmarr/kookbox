import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' show PointMode;

import 'package:flame/components.dart';
import 'package:flame/game.dart';
import 'package:flame/particles.dart';
import 'package:flutter/painting.dart';

const _confetti = [
  Color(0xFFFFD54F),
  Color(0xFFFF6F91),
  Color(0xFF7FDBFF),
  Color(0xFFB9F6CA),
  Color(0xFFFFFFFF),
];

class FxGame extends FlameGame {
  FxGame({required this.ambient, required int seed}) : _rng = math.Random(seed);

  final int ambient;
  final math.Random _rng;
  SnowField? _snow;

  @override
  Color backgroundColor() => const Color(0x00000000);

  @override
  Future<void> onLoad() async {
    if (ambient > 0) {
      _snow = SnowField(ambient, _rng);
      add(_snow!);
    }
  }

  int get ambientCount => _snow?.count ?? 0;

  void burst(Vector2 at, int count) {
    if (count <= 0) return;
    add(
      ParticleSystemComponent(
        particle: Particle.generate(
          count: count,
          lifespan: 1.2,
          generator: (i) {
            final angle = _rng.nextDouble() * math.pi * 2;
            final speed = 80 + _rng.nextDouble() * 320;
            return AcceleratedParticle(
              acceleration: Vector2(0, 420),
              speed: Vector2(math.cos(angle), math.sin(angle)) * speed,
              position: at.clone(),
              child: CircleParticle(
                radius: 1.5 + _rng.nextDouble() * 2.5,
                paint: Paint()..color = _confetti[i % _confetti.length],
              ),
            );
          },
        ),
      ),
    );
  }
}

/// Constant-count ambient snow: one component, packed arrays, three drawRawPoints calls.
class SnowField extends Component with HasGameReference<FxGame> {
  SnowField(this.count, this._rng)
    : _x = Float32List(count),
      _y = Float32List(count),
      _speed = Float32List(count),
      _phase = Float32List(count);

  final int count;
  final math.Random _rng;
  final Float32List _x;
  final Float32List _y;
  final Float32List _speed;
  final Float32List _phase;
  final List<Float32List> _points = [];
  double _t = 0;

  static final _paints = [
    for (final w in [2.0, 3.5, 5.0])
      Paint()
        ..color = const Color(0xCCFFFFFF)
        ..strokeWidth = w
        ..strokeCap = StrokeCap.round,
  ];

  @override
  void onMount() {
    super.onMount();
    final s = game.size;
    for (var i = 0; i < count; i++) {
      _x[i] = _rng.nextDouble() * s.x;
      _y[i] = _rng.nextDouble() * s.y;
      _speed[i] = 20 + _rng.nextDouble() * 60;
      _phase[i] = _rng.nextDouble() * math.pi * 2;
    }
    final per = (count / 3).ceil();
    _points
      ..clear()
      ..addAll([for (var b = 0; b < 3; b++) Float32List(2 * math.max(0, math.min(per, count - b * per)))]);
  }

  @override
  void update(double dt) {
    _t += dt;
    final s = game.size;
    final per = (count / 3).ceil();
    for (var i = 0; i < count; i++) {
      var y = _y[i] + _speed[i] * dt;
      if (y > s.y + 4) y -= s.y + 8;
      _y[i] = y;
      final x = _x[i] + math.sin(_t * 0.8 + _phase[i]) * 12;
      final b = i ~/ per;
      final j = (i - b * per) * 2;
      _points[b][j] = x;
      _points[b][j + 1] = y;
    }
  }

  @override
  void render(Canvas canvas) {
    for (var b = 0; b < _points.length; b++) {
      canvas.drawRawPoints(PointMode.points, _points[b], _paints[b]);
    }
  }
}
