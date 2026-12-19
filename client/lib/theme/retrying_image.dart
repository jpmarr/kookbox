import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';

const imageRetryDelays = [
  Duration(seconds: 1),
  Duration(seconds: 2),
  Duration(seconds: 4),
  Duration(seconds: 8),
];

bool _transient(Object error) {
  if (error is! NetworkImageLoadException) return false;
  final s = error.statusCode;
  return s == 0 || s == 401 || s == 403 || s == 408 || s == 429 || s >= 500;
}

/// A [NetworkImage] that retries transient failures.
@immutable
class RetryingNetworkImage extends ImageProvider<RetryingNetworkImage> {
  const RetryingNetworkImage(this.url);

  final String url;

  @override
  Future<RetryingNetworkImage> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(
    RetryingNetworkImage key,
    ImageDecoderCallback decode,
  ) {
    final network = NetworkImage(key.url);
    return RetryingImageStreamCompleter(
      () => network.loadImage(network, decode),
      onGiveUp: () => PaintingBinding.instance.imageCache.evict(key),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is RetryingNetworkImage && other.url == url;

  @override
  int get hashCode => url.hashCode;

  @override
  String toString() => 'RetryingNetworkImage("$url")';
}

class RetryingImageStreamCompleter extends ImageStreamCompleter {
  RetryingImageStreamCompleter(
    this._load, {
    this.delays = imageRetryDelays,
    this.onGiveUp,
  }) {
    _attempt();
  }

  final ImageStreamCompleter Function() _load;
  final List<Duration> delays;
  final VoidCallback? onGiveUp;
  int _failures = 0;
  ImageStreamCompleter? _inner;
  ImageStreamListener? _listener;
  Timer? _retry;

  void _attempt() {
    final inner = _inner = _load();
    final listener = _listener = ImageStreamListener(
      (image, _) => setImage(image),
      onChunk: reportImageChunkEvent,
      onError: (error, stack) {
        _detach();
        if (_failures < delays.length && _transient(error)) {
          _retry = Timer(delays[_failures++], _attempt);
          return;
        }
        reportError(exception: error, stack: stack);
        onGiveUp?.call();
      },
    );
    inner.addListener(listener);
  }

  void _detach() {
    final listener = _listener;
    if (listener != null) _inner?.removeListener(listener);
    _inner = null;
    _listener = null;
  }

  @override
  void onDisposed() {
    _retry?.cancel();
    _detach();
    super.onDisposed();
  }
}
