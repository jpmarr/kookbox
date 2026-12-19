import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'retrying_image.dart';

List<Color> dominantColours(Uint8List rgba, {int count = 3}) {
  final buckets = <int, ({int n, double r, double g, double b})>{};
  for (var i = 0; i + 3 < rgba.length; i += 4) {
    if (rgba[i + 3] < 128) continue;
    final r = rgba[i], g = rgba[i + 1], b = rgba[i + 2];
    final hsv = HSVColor.fromColor(Color.fromARGB(255, r, g, b));
    if (hsv.saturation < .25 || hsv.value < .35) continue;
    final key = (r >> 5) << 6 | (g >> 5) << 3 | b >> 5;
    final o = buckets[key];
    buckets[key] = (
      n: (o?.n ?? 0) + 1,
      r: (o?.r ?? 0) + r,
      g: (o?.g ?? 0) + g,
      b: (o?.b ?? 0) + b,
    );
  }
  final scored = [
    for (final v in buckets.values)
      () {
        final c = Color.fromARGB(
          255,
          (v.r / v.n).round(),
          (v.g / v.n).round(),
          (v.b / v.n).round(),
        );
        final hsv = HSVColor.fromColor(c);
        return (c, v.n * (.2 + hsv.saturation) * (.2 + hsv.value));
      }(),
  ]..sort((a, b) => b.$2.compareTo(a.$2));
  final picked = <Color>[];
  for (final (c, _) in scored) {
    final h = HSVColor.fromColor(c).hue;
    final distinct = picked.every((p) {
      final d = (HSVColor.fromColor(p).hue - h).abs();
      return math.min(d, 360 - d) > 25;
    });
    if (distinct) picked.add(c);
    if (picked.length == count) break;
  }
  return picked;
}

const _assetScheme = 'asset:';

ImageProvider artImage(String url) => url.startsWith(_assetScheme)
    ? AssetImage(url.substring(_assetScheme.length))
    : RetryingNetworkImage(url);

Future<List<Color>> _load(String url) async {
  final ImageProvider source = url.startsWith(_assetScheme)
      ? AssetImage(url.substring(_assetScheme.length))
      : NetworkImage(url);
  final provider = ResizeImage(source, width: 24, height: 24);
  final stream = provider.resolve(ImageConfiguration.empty);
  final done = Completer<ui.Image>();
  late final ImageStreamListener listener;
  listener = ImageStreamListener(
    (info, _) {
      stream.removeListener(listener);
      if (!done.isCompleted) done.complete(info.image.clone());
      info.dispose();
    },
    onError: (e, st) {
      stream.removeListener(listener);
      if (!done.isCompleted) done.completeError(e, st);
    },
  );
  stream.addListener(listener);
  final ui.Image image;
  try {
    image = await done.future.timeout(const Duration(seconds: 10));
  } on TimeoutException {
    stream.removeListener(listener);
    rethrow;
  }
  try {
    final bytes = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    if (bytes == null) return const [];
    return dominantColours(bytes.buffer.asUint8List());
  } finally {
    image.dispose();
  }
}

class AmbientArt extends Notifier<String?> {
  Object? _owner;

  @override
  String? build() => null;

  void set(String? url, {Object? owner}) {
    _owner = owner;
    final next = (url == null || url.isEmpty) ? null : url;
    if (next != state) state = next;
  }

  void release(Object owner) {
    if (ref.mounted && identical(owner, _owner)) set(null);
  }
}

final ambientArtProvider = NotifierProvider<AmbientArt, String?>(
  AmbientArt.new,
);

final artPaletteProvider = FutureProvider.autoDispose
    .family<List<Color>, String>((ref, url) => _load(url));

/// Null while the art is still loading, so callers can keep what they show.
final ambientPaletteProvider = Provider<List<Color>?>(
  (ref) => watchPalette(ref, ref.watch(ambientArtProvider)),
);

List<Color>? watchPalette(Ref ref, String? url) {
  if (url == null) return const [];
  return switch (ref.watch(artPaletteProvider(url))) {
    AsyncData(:final value) => value,
    AsyncError() => const [],
    _ => null,
  };
}
