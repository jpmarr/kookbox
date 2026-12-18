import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'package:flame/components.dart';

import '../motion/easing.dart';
import '../motion/fx_level.dart';
import 'fx_cue.dart';
import 'fx_game.dart';

typedef ToLocal = Offset Function(Offset global);

/// The components that play [cue], mapping its global points with [toLocal].
List<Component> cueComponents(
  FxCue cue,
  FxGame g,
  ToLocal toLocal,
  ToLocal toGlobal,
) {
  final s = cue.scale;
  final level = g.level;
  final c = g.palette;
  return switch (cue) {
    WinBurst(:final at, :final colour) => [
      _Ring(toLocal(at), colour, scale: s),
      ParticleBatch(
        want: FxCounts.burst(level) ~/ 2,
        shape: ParticleShape.shard,
        colours: [colour, c.ink],
        gravity: 160 * s,
        drag: 2.2,
        spawn: _radial(toLocal(at), s, speed: 260, size: 9, life: .9),
      ),
      ParticleBatch(
        want: FxCounts.burst(level) ~/ 2,
        shape: ParticleShape.dot,
        colours: [colour, c.ink, c.balloon],
        gravity: 90 * s,
        drag: 2.6,
        spawn: _radial(toLocal(at), s, speed: 340, size: 3.5, life: .8),
      ),
    ],
    Confetti(:final at) => [
      ParticleBatch(
        want: FxCounts.confetti(level),
        shape: ParticleShape.quad,
        colours: c.confetti,
        gravity: 520 * s,
        drag: 1.6,
        spawn: (p, i, rng) {
          final o = toLocal(at);
          final a = -math.pi / 2 + (rng.nextDouble() - .5) * 2.2;
          final v = (220 + rng.nextDouble() * 380) * s;
          p
            ..x[i] = o.dx
            ..y[i] = o.dy
            ..vx[i] = math.cos(a) * v
            ..vy[i] = math.sin(a) * v
            ..sway[i] = (8 + rng.nextDouble() * 20) * s
            ..size[i] = (6 + rng.nextDouble() * 5) * s
            ..angle[i] = rng.nextDouble() * math.pi
            ..spin[i] = (rng.nextDouble() - .5) * 14
            ..life[i] = 1.5 + rng.nextDouble() * .9
            ..colour[i] = i % c.confetti.length;
        },
      ),
    ],
    Hearts(:final at) => [_hearts(toLocal(at), s, level, c)],
    Comet() => [
      CometTrail(
        from: toLocal(cue.from),
        target: () {
          final t = cue.target();
          return t == null ? null : toLocal(t);
        },
        colour: c.accent,
        head: c.ink,
        scale: s,
        onArrive: (local) {
          g.add(
            ParticleBatch(
              want: FxCounts.sparkle(level),
              shape: ParticleShape.dot,
              colours: [c.ink, c.accent, c.accentAlt],
              drag: 4,
              spawn: _radial(local, s, speed: 160, size: 3, life: .5),
            ),
          );
          final arrive = cue.onArrive;
          if (arrive != null) arrive(toGlobal(local));
        },
      ),
    ],
    Tears(:final rect) => [
      TearDrops(
        Rect.fromPoints(toLocal(rect.topLeft), toLocal(rect.bottomRight)),
        colour: Color.lerp(c.accentAlt, c.ink, .5)!,
        scale: s,
      ),
    ],
  };
}

ParticleBatch _hearts(Offset at, double s, FxLevel level, FxPalette c) =>
    ParticleBatch(
      want: FxCounts.hearts(level),
      shape: ParticleShape.heart,
      colours: [c.accent, c.danger, c.balloon],
      gravity: -40 * s,
      drag: 1.2,
      spawn: (p, i, rng) {
        p
          ..x[i] = at.dx + (rng.nextDouble() - .5) * 16 * s
          ..y[i] = at.dy
          ..vx[i] = (rng.nextDouble() - .5) * 60 * s
          ..vy[i] = -(50 + rng.nextDouble() * 70) * s
          ..sway[i] = 18 * s
          ..size[i] = (9 + rng.nextDouble() * 7) * s
          ..angle[i] = (rng.nextDouble() - .5) * .5
          ..life[i] = 1.3 + rng.nextDouble() * .8
          ..colour[i] = i % 3;
      },
    );

void Function(Particles, int, math.Random) _radial(
  Offset at,
  double s, {
  required double speed,
  required double size,
  required double life,
}) => (p, i, rng) {
  final a = rng.nextDouble() * math.pi * 2;
  final v = speed * (.35 + rng.nextDouble() * .65) * s;
  p
    ..x[i] = at.dx
    ..y[i] = at.dy
    ..vx[i] = math.cos(a) * v
    ..vy[i] = math.sin(a) * v
    ..size[i] = size * (.6 + rng.nextDouble() * .6) * s
    ..angle[i] = a
    ..spin[i] = (rng.nextDouble() - .5) * 10
    ..life[i] = life * (.7 + rng.nextDouble() * .5)
    ..colour[i] = i % 3 == 0 ? 1 : (i % 7 == 0 ? 2 : 0);
};

class _Ring extends Component with HasGameReference<FxGame>, FxEffect {
  _Ring(this.at, this.colour, {required this.scale});

  final Offset at;
  final Color colour;
  final double scale;
  double _t = 0;

  static const _duration = .45;

  @override
  void update(double dt) {
    _t += dt;
    if (_t >= _duration) removeFromParent();
  }

  @override
  void render(Canvas canvas) {
    final k = (_t / _duration).clamp(0.0, 1.0);
    final e = KookCurves.outCubic.transform(k);
    canvas.drawCircle(
      at,
      (14 + 62 * e) * scale,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = (5 * (1 - k) + .5) * scale
        ..color = colour.withValues(alpha: 1 - k),
    );
  }
}

/// A glowing head with a tapering trail that flies to a moving target.
class CometTrail extends Component with HasGameReference<FxGame>, FxEffect {
  CometTrail({
    required this.from,
    required this.target,
    required this.colour,
    required this.head,
    required this.scale,
    this.onArrive,
  });

  final Offset from;
  final Offset? Function() target;
  final Color colour, head;
  final double scale;
  final void Function(Offset at)? onArrive;

  static const flight = .65;
  static const _fade = .25;
  static const _length = 16;

  final _trail = <Offset>[];
  late final _verts = Float32List(_length * 12);
  late final _colours = Int32List(_length * 6);
  double _t = 0, _fading = 0;
  late final double _bend =
      (game.rng.nextBool() ? 1 : -1) * (.25 + game.rng.nextDouble() * .2);

  Offset get position => _trail.isEmpty ? from : _trail.first;

  @override
  void update(double dt) {
    if (_fading > 0) {
      _fading += dt;
      if (_trail.length > 1) _trail.removeLast();
      if (_fading >= _fade) removeFromParent();
      return;
    }
    final to = target();
    if (to == null) {
      _fading = 1e-6;
      return;
    }
    _t += dt;
    final k = KookCurves.inOutCubic.transform((_t / flight).clamp(0.0, 1.0));
    final mid = Offset.lerp(from, to, .5)!;
    final d = to - from;
    final control = mid + Offset(-d.dy, d.dx) * _bend;
    final a = Offset.lerp(from, control, k)!;
    final b = Offset.lerp(control, to, k)!;
    _trail.insert(0, Offset.lerp(a, b, k)!);
    if (_trail.length > _length) _trail.removeLast();
    if (_t >= flight) {
      onArrive?.call(to);
      removeFromParent();
    }
  }

  @override
  void render(Canvas canvas) {
    if (_trail.isEmpty) return;
    final fade = 1 - (_fading / _fade).clamp(0.0, 1.0);
    var v = 0, k = 0;
    for (var i = 0; i + 1 < _trail.length; i++) {
      final p0 = _trail[i], p1 = _trail[i + 1];
      final dir = p1 - p0;
      final len = dir.distance;
      if (len < .01) continue;
      final n = Offset(-dir.dy, dir.dx) / len;
      final w0 = (4.5 * (1 - i / _length)) * scale;
      final w1 = (4.5 * (1 - (i + 1) / _length)) * scale;
      final quad = [p0 + n * w0, p0 - n * w0, p1 - n * w1, p1 + n * w1];
      for (final j in const [0, 1, 2, 0, 2, 3]) {
        _verts[v++] = quad[j].dx;
        _verts[v++] = quad[j].dy;
      }
      final a0 = (1 - i / _length) * .8 * fade;
      final a1 = (1 - (i + 1) / _length) * .8 * fade;
      final c0 = colour.withValues(alpha: a0).toARGB32();
      final c1 = colour.withValues(alpha: a1).toARGB32();
      for (final j in const [0, 0, 1, 0, 1, 1]) {
        _colours[k++] = j == 0 ? c0 : c1;
      }
    }
    if (v > 0) {
      final vertices = Vertices.raw(
        VertexMode.triangles,
        Float32List.sublistView(_verts, 0, v),
        colors: Int32List.sublistView(_colours, 0, k),
      );
      canvas.drawVertices(vertices, BlendMode.dst, Paint());
      vertices.dispose();
    }
    final at = _trail.first;
    if (game.level == FxLevel.full) {
      canvas.drawCircle(
        at,
        9 * scale,
        Paint()..color = colour.withValues(alpha: .28 * fade),
      );
    }
    canvas.drawCircle(
      at,
      3.4 * scale,
      Paint()..color = head.withValues(alpha: fade),
    );
  }
}

/// Drops bead on the bottom edge of a rect, swell, fall and splash.
class TearDrops extends Component with HasGameReference<FxGame>, FxEffect {
  TearDrops(this.rect, {required this.colour, required this.scale});

  final Rect rect;
  final Color colour;
  final double scale;

  late final int _n = claim(FxCounts.tears(game.level));
  late final _x = Float32List(_n);
  late final _y = Float32List(_n);
  late final _vy = Float32List(_n);
  late final _t = Float32List(_n);
  late final _done = List.filled(_n, false);

  static const _bead = .45;

  @override
  void onMount() {
    super.onMount();
    final rng = game.rng;
    for (var i = 0; i < _n; i++) {
      _x[i] = rect.left + rect.width * (.15 + rng.nextDouble() * .7);
      _y[i] = rect.bottom;
      _t[i] = -i * (1.4 / math.max(1, _n)) - rng.nextDouble() * .1;
    }
    if (_n == 0) removeFromParent();
  }

  @override
  void update(double dt) {
    var live = 0;
    final floor = rect.bottom + 48 * scale;
    for (var i = 0; i < _n; i++) {
      if (_done[i]) continue;
      live++;
      _t[i] += dt;
      if (_t[i] < _bead) continue;
      _vy[i] += 900 * scale * dt;
      _y[i] += _vy[i] * dt;
      if (_y[i] >= floor) {
        _done[i] = true;
        _splash(Offset(_x[i], floor));
      }
    }
    if (live == 0) removeFromParent();
  }

  void _splash(Offset at) => game.add(
    ParticleBatch(
      want: 3,
      shape: ParticleShape.dot,
      colours: [colour],
      gravity: 500 * scale,
      spawn: (p, i, rng) {
        final a = -math.pi / 2 + (i - 1) * .7;
        final v = (70 + rng.nextDouble() * 40) * scale;
        p
          ..x[i] = at.dx
          ..y[i] = at.dy
          ..vx[i] = math.cos(a) * v
          ..vy[i] = math.sin(a) * v
          ..size[i] = 2.5 * scale
          ..life[i] = .35;
      },
    ),
  );

  @override
  void render(Canvas canvas) {
    final paint = Paint()..color = colour.withValues(alpha: .9);
    for (var i = 0; i < _n; i++) {
      if (_done[i] || _t[i] < 0) continue;
      final swell = (_t[i] / _bead).clamp(0.0, 1.0);
      final r = (2 + 2.5 * swell) * scale;
      final stretch = _t[i] < _bead ? 1.0 : 1.0 + (_vy[i] / (900 * scale)) * .6;
      canvas
        ..save()
        ..translate(_x[i], _y[i])
        ..scale(1, stretch);
      canvas.drawPath(_drop(r), paint);
      canvas.restore();
    }
  }

  static Path _drop(double r) => Path()
    ..moveTo(0, -r * 2.1)
    ..quadraticBezierTo(r * .9, -r * .6, r, 0)
    ..arcToPoint(Offset(-r, 0), radius: Radius.circular(r))
    ..quadraticBezierTo(-r * .9, -r * .6, 0, -r * 2.1)
    ..close();
}
