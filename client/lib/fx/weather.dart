import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'package:flame/components.dart';

import '../motion/fx_level.dart';
import '../skin/skin.dart' show FxSlot;
import 'fx_cue.dart';
import 'fx_game.dart';

const weatherSlots = {FxSlot.snow, FxSlot.petals, FxSlot.fireworks};

int weatherReserve(Iterable<FxSlot> slots, FxLevel level) => slots.fold(
  0,
  (sum, slot) =>
      sum +
      switch (slot) {
        FxSlot.snow => FxCounts.snow(level),
        FxSlot.petals => FxCounts.petals(level),
        FxSlot.fireworks =>
          2 * FxCounts.rockets(level) * FxCounts.sparks(level),
        _ => 0,
      },
);

Component? weatherFor(FxSlot slot) => switch (slot) {
  FxSlot.snow => SnowField(),
  FxSlot.petals => PetalField(),
  FxSlot.fireworks => Fireworks(),
  _ => null,
};

mixin _FadeIn on Component {
  double _shown = 0;

  double get fade => _shown;

  void fadeStep(double dt) => _shown = math.min(1, _shown + dt);
}

abstract class _Field extends Component
    with HasGameReference<FxGame>, FxEffect, _FadeIn {
  @override
  bool get weather => true;

  late Particles p;
  Vector2 _size = Vector2.zero();

  int get want;

  void seed(int i, math.Random rng, {required bool top});

  @override
  void onMount() {
    super.onMount();
    _size = game.size.clone();
    p = Particles(claim(want));
    for (var i = 0; i < p.count; i++) {
      seed(i, game.rng, top: false);
    }
  }

  @override
  void onGameResize(Vector2 size) {
    super.onGameResize(size);
    if (!isMounted || _size.x <= 0 || _size.y <= 0) {
      _size = size.clone();
      return;
    }
    final sx = size.x / _size.x, sy = size.y / _size.y;
    for (var i = 0; i < p.count; i++) {
      p.x[i] *= sx;
      p.y[i] *= sy;
    }
    _size = size.clone();
  }

  @override
  void update(double dt) {
    fadeStep(dt);
    p.step(dt);
    final h = game.size.y, w = game.size.x;
    for (var i = 0; i < p.count; i++) {
      if (p.y[i] > h + 12) seed(i, game.rng, top: true);
      if (p.x[i] < -20) p.x[i] += w + 40;
      if (p.x[i] > w + 20) p.x[i] -= w + 40;
    }
  }
}

class SnowField extends _Field {
  static const _bands = 3;
  var _points = Float32List(0);

  @override
  int get want => FxCounts.snow(game.level);

  @override
  void seed(int i, math.Random rng, {required bool top}) {
    final band = i % _bands;
    p
      ..x[i] = rng.nextDouble() * game.size.x
      ..y[i] = top ? -8 - rng.nextDouble() * 20 : rng.nextDouble() * game.size.y
      ..vx[i] = (rng.nextDouble() - .5) * 8
      ..vy[i] = 18 + band * 16 + rng.nextDouble() * 22
      ..sway[i] = 6 + rng.nextDouble() * 12
      ..life[i] = double.infinity
      ..colour[i] = band;
  }

  @override
  void render(Canvas canvas) {
    final ink = game.palette.ink;
    final points = _points.length == p.count * 2
        ? _points
        : _points = Float32List(p.count * 2);
    for (var band = 0; band < _bands; band++) {
      var n = 0;
      for (var i = band; i < p.count; i += _bands) {
        points[n++] = p.x[i];
        points[n++] = p.y[i];
      }
      if (n == 0) continue;
      canvas.drawRawPoints(
        PointMode.points,
        Float32List.sublistView(points, 0, n),
        Paint()
          ..color = ink.withValues(alpha: (.5 + band * .17) * fade)
          ..strokeWidth = 2 + band * 1.5
          ..strokeCap = StrokeCap.round,
      );
    }
  }
}

class PetalField extends _Field {
  @override
  int get want => FxCounts.petals(game.level);

  @override
  void seed(int i, math.Random rng, {required bool top}) {
    p
      ..x[i] = rng.nextDouble() * game.size.x
      ..y[i] = top
          ? -10 - rng.nextDouble() * 30
          : rng.nextDouble() * game.size.y
      ..vx[i] = 6 + rng.nextDouble() * 14
      ..vy[i] = 22 + rng.nextDouble() * 30
      ..sway[i] = 14 + rng.nextDouble() * 18
      ..size[i] = 10 + rng.nextDouble() * 7
      ..angle[i] = rng.nextDouble() * math.pi * 2
      ..spin[i] = (rng.nextDouble() - .5) * 3
      ..life[i] = double.infinity
      ..colour[i] = rng.nextInt(3);
  }

  @override
  void render(Canvas canvas) {
    final c = game.palette;
    final colours = [
      Color.lerp(c.accent, c.ink, .45)!,
      Color.lerp(c.accentAlt, c.ink, .55)!,
      c.ink,
    ].map((k) => k.withValues(alpha: .85 * fade)).toList();
    p.renderQuads(canvas, colours, petal: true);
  }
}

class Fireworks extends Component
    with HasGameReference<FxGame>, FxEffect, _FadeIn {
  final _rockets = <_Rocket>[];
  double _next = .6;

  @override
  void update(double dt) {
    fadeStep(dt);
    final rng = game.rng;
    _next -= dt;
    if (_next <= 0 && _rockets.length < FxCounts.rockets(game.level)) {
      final s = game.size;
      _rockets.add(
        _Rocket(
          x: s.x * (.15 + rng.nextDouble() * .7),
          y: s.y + 8,
          apex: s.y * (.12 + rng.nextDouble() * .3),
          colour: game.palette.confetti[rng.nextInt(4)],
        ),
      );
      _next = 1.2 + rng.nextDouble() * 2.6;
    }
    for (final r in _rockets) {
      r.trail
        ..insert(0, Offset(r.x, r.y))
        ..length = math.min(r.trail.length, 6);
      r.y -= r.speed * dt;
      r.speed = math.max(120, r.speed - 260 * dt);
      if (r.y <= r.apex) _explode(r);
    }
    _rockets.removeWhere((r) => r.y <= r.apex);
  }

  void _explode(_Rocket r) {
    final ring = 140 + game.rng.nextDouble() * 80;
    game.add(
      ParticleBatch(
        want: FxCounts.sparks(game.level),
        shape: ParticleShape.dot,
        colours: [r.colour, game.palette.ink],
        gravity: 70,
        drag: 1.4,
        weather: true,
        spawn: (p, i, rng) {
          final a = i / p.count * math.pi * 2 + rng.nextDouble() * .2;
          final v = ring * (.75 + rng.nextDouble() * .25);
          p
            ..x[i] = r.x
            ..y[i] = r.apex
            ..vx[i] = math.cos(a) * v
            ..vy[i] = math.sin(a) * v
            ..size[i] = 2.5 + rng.nextDouble() * 1.5
            ..life[i] = 1.1 + rng.nextDouble() * .7
            ..colour[i] = i % 5 == 0 ? 1 : 0;
        },
      ),
    );
  }

  @override
  void render(Canvas canvas) {
    for (final r in _rockets) {
      for (final (i, at) in r.trail.indexed) {
        canvas.drawCircle(
          at,
          2.2 - i * .3,
          Paint()..color = r.colour.withValues(alpha: (1 - i / 6) * fade),
        );
      }
    }
  }
}

class _Rocket {
  _Rocket({
    required this.x,
    required this.y,
    required this.apex,
    required this.colour,
  });

  final double x, apex;
  double y, speed = 520;
  final Color colour;
  final trail = <Offset>[];
}
