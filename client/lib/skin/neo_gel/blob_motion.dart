import 'dart:math' as math;
import 'dart:ui';

typedef BlobFrame = ({List<Offset> centres, List<double> radii});

/// Background blob positions in shader units: x in [0, aspect], y in [0, 1].
class BlobMotion {
  static const timeScale = 0.06;
  static const maxStep = 0.05;
  static const radii = [0.13, 0.13, 0.14];
  static const clearance = 0.12;
  static const bound = 0.25;

  static List<Offset> home(double aspect) => [
    Offset(aspect * 0.08, 0.12),
    Offset(aspect * 0.96 + 0.06, 0.38),
    Offset(aspect * 0.35 + 0.12 * math.sin(2.0), 1.10),
  ];

  static Rect keepOut(double aspect) => aspect > 1
      ? Rect.fromLTRB(0.28 * aspect, 0.22, 0.72 * aspect, 0.50)
      : Rect.fromLTRB(0.07 * aspect, 0.16, 0.93 * aspect, 0.36);

  double? _aspect;
  double _time = 0;
  double _tau = 0;
  List<Offset> _p = const [];
  List<Offset> _v = const [];

  void reset() => _aspect = null;

  BlobFrame sample(double time, double aspect) {
    if (!aspect.isFinite || aspect <= 0) {
      return (centres: home(1), radii: radii);
    }
    if (_aspect == null) {
      _p = home(aspect);
      _v = List.filled(3, Offset.zero);
      _time = time;
    } else if (aspect != _aspect) {
      final k = aspect / _aspect!;
      _p = [for (final p in _p) Offset(p.dx * k, p.dy)];
    }
    _aspect = aspect;
    final dt = ((time - _time) * timeScale).clamp(0.0, maxStep);
    _time = time;
    if (dt > 0) {
      _tau += dt;
      _step(dt, aspect);
    }
    return (centres: List.unmodifiable(_p), radii: radii);
  }

  void _step(double dt, double aspect) {
    final zone = keepOut(aspect);
    final hc = zone.center;
    final hw = Offset(
      (zone.width / 2 + clearance) * 1.3,
      (zone.height / 2 + clearance) * 1.3,
    );
    final force = <Offset>[];
    for (var i = 0; i < 3; i++) {
      var tgt = Offset(
        aspect * (0.05 + 0.9 * _spread(_fbm(_tau * 0.45, i * 2 + 1.0))),
        0.04 + 0.92 * _spread(_fbm(_tau * 0.45, i * 2 + 2.0)),
      );
      final te = _ellipse(tgt, hc, hw);
      if (te.distance < 1.15) {
        final k = 1.15 / math.max(te.distance, 1e-3);
        tgt = Offset(hc.dx + te.dx * k * hw.dx, hc.dy + te.dy * k * hw.dy);
      }
      var f = (tgt - _p[i]) * 2.2;
      for (var j = 0; j < 3; j++) {
        if (j == i) continue;
        final d = _p[i] - _p[j];
        final d2 = d.distanceSquared + 0.004;
        if (d2 < 0.5) f += d * (0.09 / d2);
      }
      final e = _ellipse(_p[i], hc, hw);
      final e2 = e.distanceSquared;
      if (e2 < 1.3) {
        final s = 9 * (1.3 - e2);
        f += Offset(e.dx * s * hw.dx, e.dy * s * hw.dy);
      }
      force.add(f);
    }
    _v = [for (var i = 0; i < 3; i++) _v[i] + (force[i] - _v[i] * 2.4) * dt];
    _p = [
      for (var i = 0; i < 3; i++)
        Offset(
          (_p[i].dx + _v[i].dx * dt).clamp(-bound, aspect + bound),
          (_p[i].dy + _v[i].dy * dt).clamp(-bound, 1 + bound),
        ),
    ];
  }

  static Offset _ellipse(Offset p, Offset c, Offset half) =>
      Offset((p.dx - c.dx) / half.dx, (p.dy - c.dy) / half.dy);

  static double _hash(double n) {
    final x = math.sin(n * 127.1 + 31.7) * 43758.5453;
    return x - x.floorToDouble();
  }

  static double _noise(double x, double seed) {
    final i = x.floorToDouble(), f = x - i, k = seed * 57.3;
    final p0 = _hash(i - 1 + k), p1 = _hash(i + k);
    final p2 = _hash(i + 1 + k), p3 = _hash(i + 2 + k);
    return p1 +
        0.5 *
            f *
            (p2 -
                p0 +
                f *
                    (2 * p0 -
                        5 * p1 +
                        4 * p2 -
                        p3 +
                        f * (3 * (p1 - p2) + p3 - p0)));
  }

  static double _fbm(double x, double seed) =>
      _noise(x, seed) * 0.7 + _noise(x * 1.71 + 11.1, seed + 3) * 0.3;

  static double _spread(double v) {
    final z = (v - 0.5) * 4;
    return 0.5 + 0.58 * z / math.sqrt(1 + z * z);
  }
}
