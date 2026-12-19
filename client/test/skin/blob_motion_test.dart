import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:kookbox_client/skin/neo_gel/blob_motion.dart';

const _alphas = [0.75, 0.5, 0.6];

bool _behindText(BlobFrame f, double aspect) {
  final zone = BlobMotion.keepOut(aspect);
  for (var a = 0; a < 5; a++) {
    for (var b = 0; b < 3; b++) {
      final p = Offset(
        zone.left + zone.width * (a + .5) / 5,
        zone.top + zone.height * (b + .5) / 3,
      );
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

  for (final (label, aspect, maxShare) in [
    ('desktop', 1.6, .06),
    ('phone', 9 / 19.5, .2),
  ]) {
    test('roams the $label screen and rarely sits behind the text', () {
      final m = BlobMotion();
      const dt = .25, minutes = 60;
      var covered = 0, run = 0.0, longest = 0.0;
      var minX = double.infinity, maxX = -double.infinity;
      var minY = double.infinity, maxY = -double.infinity;
      final steps = minutes * 60 ~/ dt;
      for (var k = 0; k < steps; k++) {
        final f = m.sample(k * dt, aspect);
        for (final c in k == 0 ? const <Offset>[] : f.centres) {
          minX = math.min(minX, c.dx);
          maxX = math.max(maxX, c.dx);
          minY = math.min(minY, c.dy);
          maxY = math.max(maxY, c.dy);
        }
        if (_behindText(f, aspect)) {
          covered++;
          run += dt;
          longest = math.max(longest, run);
        } else {
          run = 0;
        }
      }
      expect(minX, greaterThanOrEqualTo(-.05));
      expect(maxX, lessThanOrEqualTo(aspect + .05));
      expect(minY, greaterThanOrEqualTo(-.05));
      expect(maxY, lessThanOrEqualTo(1.05));
      expect(maxX - minX, greaterThan(aspect * .7));
      expect(maxY - minY, greaterThan(.7));
      expect(covered / steps, lessThan(maxShare));
      expect(longest, lessThan(60));
    });
  }
}
