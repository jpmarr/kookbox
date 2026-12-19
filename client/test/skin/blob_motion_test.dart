import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:kookbox_client/skin/neo_gel/blob_motion.dart';

const _alphas = [0.75, 0.5, 0.6];

double _fract(double x) => x - x.floorToDouble();

double _hash(double x, double y) {
  var px = _fract(x * 123.34), py = _fract(y * 456.21);
  final d = px * (px + 45.32) + py * (py + 45.32);
  px += d;
  py += d;
  return _fract(px * py);
}

double _noise(double x, double y) {
  final ix = x.floorToDouble(), iy = y.floorToDouble();
  final fx = x - ix, fy = y - iy;
  final ux = fx * fx * (3 - 2 * fx), uy = fy * fy * (3 - 2 * fy);
  double lerp(double a, double b, double t) => a + (b - a) * t;
  return lerp(
    lerp(_hash(ix, iy), _hash(ix + 1, iy), ux),
    lerp(_hash(ix, iy + 1), _hash(ix + 1, iy + 1), ux),
    uy,
  );
}

Offset _warp(Offset p, double time) {
  final t = time * BlobMotion.timeScale;
  return Offset(
    (_noise(p.dx * 2.2 + t, p.dy * 2.2 + t) - .5) * .18,
    (_noise(p.dx * 2.2 - t + 7, p.dy * 2.2 - t + 7) - .5) * .18,
  );
}

bool _behindText(BlobFrame f, double aspect, double time, bool warp) {
  final zone = BlobMotion.keepOut(aspect);
  for (var a = 0; a < 5; a++) {
    for (var b = 0; b < 3; b++) {
      var p = Offset(
        zone.left + zone.width * (a + .5) / 5,
        zone.top + zone.height * (b + .5) / 3,
      );
      if (warp) p += _warp(p, time);
      for (var i = 0; i < 3; i++) {
        final d = p - f.centres[i];
        final r = f.radii[i];
        if (math.exp(-d.distanceSquared / (r * r)) * _alphas[i] > .3) {
          return true;
        }
      }
    }
  }
  return false;
}

void main() {
  test('starts at the home layout and holds still while time stands', () {
    final m = BlobMotion();
    expect(m.sample(0, 1.6).centres, BlobMotion.home(1.6));
    expect(m.sample(0, 1.6).centres, BlobMotion.home(1.6));
  });

  test('the first frame moves smoothly away from home', () {
    for (final aspect in [1.6, 9 / 19.5]) {
      final m = BlobMotion()..sample(0, aspect);
      final next = m.sample(1 / 60, aspect).centres;
      final home = BlobMotion.home(aspect);
      for (var i = 0; i < 3; i++) {
        expect((next[i] - home[i]).distance, lessThan(.001));
      }
    }
  });

  test('a long gap advances by at most one capped step', () {
    final jumped = BlobMotion()..sample(0, 1.6);
    final capped = BlobMotion()..sample(0, 1.6);
    final a = jumped.sample(3600, 1.6).centres;
    final b = capped.sample(BlobMotion.maxStep / BlobMotion.timeScale, 1.6);
    for (var i = 0; i < 3; i++) {
      expect((a[i] - b.centres[i]).distance, lessThan(1e-9));
    }
  });

  test('a resize rescales x and keeps y', () {
    final m = BlobMotion()..sample(0, 1.6);
    final wide = m.sample(10, 1.6).centres;
    final narrow = m.sample(10, 0.8).centres;
    for (var i = 0; i < 3; i++) {
      expect(narrow[i].dx, closeTo(wide[i].dx / 2, 1e-9));
      expect(narrow[i].dy, wide[i].dy);
    }
  });

  test('an empty viewport leaves the state intact', () {
    final m = BlobMotion()..sample(0, 1.6);
    final before = m.sample(10, 1.6).centres;
    m
      ..sample(11, 0)
      ..sample(12, double.infinity)
      ..sample(13, double.nan);
    expect(m.sample(10, 1.6).centres, before);
    for (final c in m.sample(30, 1.6).centres) {
      expect(c.dx.isFinite && c.dy.isFinite, isTrue);
    }
  });

  test('reset returns to the home layout', () {
    final m = BlobMotion()..sample(0, 1.6);
    m.sample(100, 1.6);
    m.reset();
    expect(m.sample(200, 0.5).centres, BlobMotion.home(0.5));
  });

  for (final (label, aspect, maxShare) in [
    ('desktop', 1.6, .06),
    ('phone', 9 / 19.5, .12),
  ]) {
    for (final warp in [false, true]) {
      test('each blob roams the $label screen and rarely sits behind the '
          'text${warp ? ' under the full-fx warp' : ''}', () {
        final m = BlobMotion();
        const dt = .25, minutes = 60;
        var covered = 0, run = 0.0, longest = 0.0;
        final lo = List.filled(3, const Offset(1e9, 1e9));
        final hi = List.filled(3, const Offset(-1e9, -1e9));
        final steps = minutes * 60 ~/ dt;
        for (var k = 0; k < steps; k++) {
          final time = k * dt;
          final f = m.sample(time, aspect);
          for (var i = 0; i < 3; i++) {
            final c = f.centres[i];
            lo[i] = Offset(math.min(lo[i].dx, c.dx), math.min(lo[i].dy, c.dy));
            hi[i] = Offset(math.max(hi[i].dx, c.dx), math.max(hi[i].dy, c.dy));
          }
          if (_behindText(f, aspect, time, warp)) {
            covered++;
            run += dt;
            longest = math.max(longest, run);
          } else {
            run = 0;
          }
        }
        for (var i = 0; i < 3; i++) {
          expect(lo[i].dx, greaterThanOrEqualTo(-BlobMotion.bound));
          expect(hi[i].dx, lessThanOrEqualTo(aspect + BlobMotion.bound));
          expect(lo[i].dy, greaterThanOrEqualTo(-BlobMotion.bound));
          expect(hi[i].dy, lessThanOrEqualTo(1 + BlobMotion.bound));
          expect(hi[i].dx - lo[i].dx, greaterThan(aspect * .6));
          expect(hi[i].dy - lo[i].dy, greaterThan(.6));
        }
        expect(covered / steps, lessThan(maxShare));
        expect(longest, lessThan(60));
      });
    }
  }
}
