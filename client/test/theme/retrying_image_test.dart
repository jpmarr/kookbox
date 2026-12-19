import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kookbox_client/theme/retrying_image.dart';

class _Attempt extends ImageStreamCompleter {
  void fail(int status) => reportError(
    exception: NetworkImageLoadException(
      statusCode: status,
      uri: Uri.parse('/art/spotify/x'),
    ),
    silent: true,
  );

  void succeed(ui.Image image) => setImage(ImageInfo(image: image));
}

class _Harness {
  _Harness({void Function()? onGiveUp}) {
    completer = RetryingImageStreamCompleter(() {
      final a = _Attempt();
      attempts.add(a);
      return a;
    }, onGiveUp: onGiveUp);
    listener = ImageStreamListener((info, _) {
      images++;
      info.dispose();
    }, onError: (e, _) => errors.add(e));
    completer.addListener(listener);
  }

  final attempts = <_Attempt>[];
  final errors = <Object>[];
  int images = 0;
  late final RetryingImageStreamCompleter completer;
  late final ImageStreamListener listener;
}

void main() {
  testWidgets('retries transient failures until the image loads', (
    tester,
  ) async {
    final image = (await tester.runAsync(() => createTestImage()))!;
    final h = _Harness();

    h.attempts.last.fail(503);
    await tester.pump(const Duration(seconds: 1));
    expect(h.attempts, hasLength(2));
    h.attempts.last.fail(401);
    await tester.pump(const Duration(seconds: 2));
    expect(h.attempts, hasLength(3));
    h.attempts.last.succeed(image);

    expect(h.images, 1);
    expect(h.errors, isEmpty);
    h.completer.removeListener(h.listener);
  });

  testWidgets('gives up after the last retry and reports the error', (
    tester,
  ) async {
    var gaveUp = false;
    final h = _Harness(onGiveUp: () => gaveUp = true);

    for (final delay in imageRetryDelays) {
      h.attempts.last.fail(502);
      await tester.pump(delay);
    }
    expect(h.errors, isEmpty);
    h.attempts.last.fail(502);

    expect(h.attempts, hasLength(imageRetryDelays.length + 1));
    expect(h.errors, hasLength(1));
    expect(gaveUp, isTrue);
    await tester.pump(const Duration(minutes: 1));
    expect(h.attempts, hasLength(imageRetryDelays.length + 1));
  });

  testWidgets('does not retry missing art', (tester) async {
    final h = _Harness();

    h.attempts.last.fail(404);
    await tester.pump(const Duration(minutes: 1));

    expect(h.attempts, hasLength(1));
    expect(h.errors, hasLength(1));
  });

  testWidgets('stops retrying once nobody is listening', (tester) async {
    final h = _Harness();

    h.attempts.last.fail(503);
    h.completer.removeListener(h.listener);
    await tester.pump(const Duration(minutes: 1));

    expect(h.attempts, hasLength(1));
  });

  testWidgets('a failed image leaves the cache so a later resolve retries', (
    tester,
  ) async {
    const provider = RetryingNetworkImage('/art/spotify/missing');
    final failed = Completer<void>();
    final stream = provider.resolve(ImageConfiguration.empty);
    final listener = ImageStreamListener(
      (info, _) => info.dispose(),
      onError: (_, _) => failed.complete(),
    );
    stream.addListener(listener);

    await tester.runAsync(() => failed.future);
    stream.removeListener(listener);

    expect(imageCache.statusForKey(provider).untracked, isTrue);
  });
}
