import 'dart:math' as math;
import 'dart:typed_data';

const cueSampleRate = 32000;
const _nyquistGuard = 14000.0;

class _Rng {
  _Rng(int seed) : _s = seed & 0x7fffffff;

  int _s;

  double next() {
    _s = (_s * 1103515245 + 12345) & 0x7fffffff;
    return _s / 0x7fffffff;
  }

  double range(double lo, double hi) => lo + (hi - lo) * next();
}

Float64List _buffer(double seconds) =>
    Float64List((seconds * cueSampleRate).round());

void _partials(
  Float64List out,
  double at,
  double f0,
  List<(double, double, double)> partials, {
  double gain = 1,
}) {
  final start = (at * cueSampleRate).round();
  for (final (ratio, amp, tau) in partials) {
    final f = f0 * ratio;
    if (f >= _nyquistGuard) continue;
    final w = 2 * math.pi * f / cueSampleRate;
    final len = math.min(out.length - start, (tau * 6 * cueSampleRate).ceil());
    for (var i = 0; i < len; i++) {
      final t = i / cueSampleRate;
      final attack = math.min(1.0, i / 32);
      out[start + i] +=
          gain * amp * attack * math.exp(-t / tau) * math.sin(w * i);
    }
  }
}

void _noiseBurst(
  Float64List out,
  _Rng rng,
  double at,
  double seconds,
  double gain,
) {
  final start = (at * cueSampleRate).round();
  final len = math.min(out.length - start, (seconds * cueSampleRate).round());
  var prev = 0.0;
  for (var i = 0; i < len; i++) {
    final n = rng.range(-1, 1);
    final hp = n - prev;
    prev = n;
    out[start + i] += gain * hp * (1 - i / len);
  }
}

void _bellHit(Float64List out, _Rng rng, double at, double gain) {
  final f0 = rng.range(2600, 4200);
  final tau = rng.range(.06, .14);
  _partials(out, at, f0, [
    (1, 1, tau),
    (2.76, .5, tau * .6),
    (5.4, .25, tau * .35),
  ], gain: gain);
  _noiseBurst(out, rng, at, .004, gain * .5);
}

void _shake(Float64List out, _Rng rng, double at, double gain) {
  for (var b = 0; b < 6; b++) {
    _bellHit(out, rng, at + rng.range(0, .035), gain * rng.range(.5, 1));
  }
}

Float64List _chime() {
  final out = _buffer(1.1);
  const ring = [(1.0, 1.0, .35), (2.0, .25, .2), (3.0, .08, .12)];
  _partials(out, 0, 1318.5, ring);
  _partials(out, .12, 1975.5, ring);
  return out;
}

Float64List _ding() {
  final out = _buffer(1.3);
  _partials(out, 0, 1760, [(1, 1, .45), (2, .2, .25), (2.76, .1, .15)]);
  return out;
}

Float64List _pop() {
  final out = _buffer(.16);
  var phase = 0.0;
  for (var i = 0; i < out.length; i++) {
    final t = i / cueSampleRate;
    final f = 300 + 600 * math.exp(-t / .02);
    phase += 2 * math.pi * f / cueSampleRate;
    out[i] = math.min(1.0, i / 16) * math.exp(-t / .03) * math.sin(phase);
  }
  return out;
}

Float64List _whoosh() {
  final out = _buffer(.7);
  final rng = _Rng(7);
  var y1 = 0.0, y2 = 0.0;
  for (var i = 0; i < out.length; i++) {
    final p = i / out.length;
    final fc = 600 + 1900 * p;
    final r = .985;
    final a1 = -2 * r * math.cos(2 * math.pi * fc / cueSampleRate);
    final y = rng.range(-1, 1) * (1 - r) - a1 * y1 - r * r * y2;
    y2 = y1;
    y1 = y;
    out[i] = y * math.sin(math.pi * p);
  }
  return out;
}

Float64List _jingle() {
  final out = _buffer(.6);
  final rng = _Rng(11);
  _shake(out, rng, 0, 1);
  _shake(out, rng, .13, .8);
  return out;
}

Float64List _sleighBell() {
  final out = _buffer(1.5);
  final rng = _Rng(25);
  for (var k = 0; k < 10; k++) {
    final accent = k.isEven ? 1.0 : .7;
    final fade = k < 7 ? 1.0 : 1 - (k - 6) * .25;
    _shake(out, rng, k * .12 + rng.range(0, .01), accent * fade);
  }
  return out;
}

Int16List _normalise(Float64List x, double peakDb) {
  var peak = 0.0;
  for (final v in x) {
    peak = math.max(peak, v.abs());
  }
  final target = math.pow(10, peakDb / 20) * 32767;
  final fadeLen = math.min(x.length, cueSampleRate ~/ 100);
  final out = Int16List(x.length);
  for (var i = 0; i < x.length; i++) {
    final tail = x.length - i;
    final fade = tail < fadeLen ? tail / fadeLen : 1.0;
    out[i] = (x[i] / peak * target * fade).round().clamp(-32768, 32767);
  }
  return out;
}

Uint8List wav(Int16List pcm) {
  final data = pcm.buffer.asUint8List(pcm.offsetInBytes, pcm.lengthInBytes);
  final b = ByteData(44);
  void tag(int at, String s) {
    for (var i = 0; i < 4; i++) {
      b.setUint8(at + i, s.codeUnitAt(i));
    }
  }

  tag(0, 'RIFF');
  b.setUint32(4, 36 + data.length, Endian.little);
  tag(8, 'WAVE');
  tag(12, 'fmt ');
  b.setUint32(16, 16, Endian.little);
  b.setUint16(20, 1, Endian.little);
  b.setUint16(22, 1, Endian.little);
  b.setUint32(24, cueSampleRate, Endian.little);
  b.setUint32(28, cueSampleRate * 2, Endian.little);
  b.setUint16(32, 2, Endian.little);
  b.setUint16(34, 16, Endian.little);
  tag(36, 'data');
  b.setUint32(40, data.length, Endian.little);
  return Uint8List.fromList([...b.buffer.asUint8List(), ...data]);
}

/// Every bundled cue sound as 16-bit mono PCM, keyed by its token value.
Map<String, Int16List> synthesiseCues() => {
  'chime': _normalise(_chime(), -6),
  'ding': _normalise(_ding(), -6),
  'pop': _normalise(_pop(), -6),
  'whoosh': _normalise(_whoosh(), -6),
  'jingle': _normalise(_jingle(), -9),
  'sleigh-bell': _normalise(_sleighBell(), -3),
};
