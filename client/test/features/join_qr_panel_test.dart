import 'dart:async';

import 'package:clock/clock.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kookbox_client/features/display/join_qr_panel.dart';
import 'package:kookbox_client/features/room/join_requests.dart';
import 'package:kookbox_client/net/backoff.dart';
import 'package:kookbox_client/state/api.dart';
import 'package:kookbox_client/state/providers.dart';

import '../support/fakes.dart';

void main() {
  final now = DateTime.utc(2026, 12, 16, 20);

  test('the refetch delay follows the mode with a 5 s floor', () {
    JoinCode rotating(Duration left) =>
        JoinCode(mode: JoinMode.rotating, url: 'u', rotatesAt: now.add(left));
    expect(
      joinCodeRefetchDelay(rotating(const Duration(seconds: 90)), now),
      const Duration(seconds: 90),
    );
    expect(
      joinCodeRefetchDelay(rotating(const Duration(seconds: 2)), now),
      const Duration(seconds: 5),
    );
    expect(
      joinCodeRefetchDelay(rotating(const Duration(seconds: -30)), now),
      const Duration(seconds: 5),
    );
    expect(
      joinCodeRefetchDelay(const JoinCode(mode: JoinMode.frozen), now),
      const Duration(seconds: 60),
    );
    expect(
      joinCodeRefetchDelay(const JoinCode(mode: JoinMode.hidden), now),
      const Duration(seconds: 30),
    );
  });

  test('the poller refetches at rotatesAt, then follows mode changes', () {
    fakeAsync((async) {
      final responses = <JoinCode Function()>[
        () => JoinCode(
          mode: JoinMode.rotating,
          url: 'a',
          rotatesAt: clock.now().add(const Duration(minutes: 2)),
        ),
        () => const JoinCode(mode: JoinMode.frozen, url: 'b'),
        () => const JoinCode(mode: JoinMode.hidden),
        () => JoinCode(
          mode: JoinMode.rotating,
          url: 'c',
          rotatesAt: clock.now().add(const Duration(seconds: 1)),
        ),
      ];
      var fetches = 0;
      final poller = JoinCodePoller(
        () async => responses[fetches++ % responses.length](),
      )..start();
      async.flushMicrotasks();
      expect(fetches, 1);
      expect(poller.value?.url, 'a');

      async.elapse(const Duration(seconds: 119));
      expect(fetches, 1);
      async.elapse(const Duration(seconds: 1));
      expect(fetches, 2);
      expect(poller.value?.mode, JoinMode.frozen);

      async.elapse(const Duration(seconds: 59));
      expect(fetches, 2);
      async.elapse(const Duration(seconds: 1));
      expect(fetches, 3);
      expect(poller.value?.mode, JoinMode.hidden);

      async.elapse(const Duration(seconds: 29));
      expect(fetches, 3);
      async.elapse(const Duration(seconds: 1));
      expect(fetches, 4);
      expect(poller.value?.url, 'c');

      async.elapse(const Duration(seconds: 4));
      expect(fetches, 4);
      async.elapse(const Duration(seconds: 1));
      expect(fetches, 5);

      poller.dispose();
      async.elapse(const Duration(minutes: 10));
      expect(fetches, 5);
    });
  });

  test('the poller backs off on errors and keeps the last code', () {
    fakeAsync((async) {
      var fetches = 0;
      var fail = false;
      final poller = JoinCodePoller(
        () async {
          fetches++;
          if (fail) throw StateError('down');
          return const JoinCode(mode: JoinMode.frozen, url: 'a');
        },
        backoff: Backoff(
          initial: const Duration(seconds: 8),
          max: const Duration(seconds: 64),
          random: FixedRandom(),
        ),
      )..start();
      async.flushMicrotasks();
      fail = true;
      async.elapse(const Duration(seconds: 60));
      expect(fetches, 2);
      expect(poller.value?.url, 'a');
      async.elapse(const Duration(seconds: 8));
      expect(fetches, 3);
      async.elapse(const Duration(seconds: 16));
      expect(fetches, 4);
      fail = false;
      async.elapse(const Duration(seconds: 32));
      expect(fetches, 5);
      async.elapse(const Duration(seconds: 59));
      expect(fetches, 5);
      async.elapse(const Duration(seconds: 1));
      expect(fetches, 6);
      poller.dispose();
    });
  });

  test('a code disappears at expiry while the server is down', () {
    fakeAsync((async) {
      var fail = false;
      final poller = JoinCodePoller(
        () async {
          if (fail) throw StateError('down');
          return JoinCode(
            mode: JoinMode.rotating,
            url: 'a',
            rotatesAt: clock.now().add(const Duration(minutes: 2)),
            expiresAt: clock.now().add(const Duration(minutes: 3)),
          );
        },
        backoff: Backoff(
          initial: const Duration(seconds: 8),
          max: const Duration(seconds: 64),
          random: FixedRandom(),
        ),
      )..start();
      async.flushMicrotasks();
      fail = true;
      async.elapse(const Duration(minutes: 2, seconds: 59));
      expect(poller.value?.url, 'a');
      async.elapse(const Duration(seconds: 1));
      expect(poller.value, isNull);
      poller.dispose();
    });
  });

  test('a 403 or 404 clears the code at once', () {
    for (final status in [403, 404]) {
      fakeAsync((async) {
        var fail = false;
        final poller = JoinCodePoller(() async {
          if (fail) throw ApiError(status, 'no');
          return JoinCode(
            mode: JoinMode.frozen,
            url: 'a',
            expiresAt: clock.now().add(const Duration(minutes: 10)),
          );
        })..start();
        async.flushMicrotasks();
        expect(poller.value?.url, 'a');
        fail = true;
        async.elapse(const Duration(seconds: 60));
        expect(poller.value, isNull);
        poller.dispose();
      });
    }
  });

  test('an already expired code is never shown', () {
    fakeAsync((async) {
      final poller = JoinCodePoller(
        () async => JoinCode(
          mode: JoinMode.frozen,
          url: 'a',
          expiresAt: clock.now().subtract(const Duration(seconds: 1)),
        ),
      )..start();
      async.flushMicrotasks();
      expect(poller.value, isNull);
      poller.dispose();
    });
  });

  for (final (skew, label) in [
    (const Duration(minutes: 3), 'ahead of'),
    (const Duration(minutes: -3), 'behind'),
  ]) {
    test('a kiosk clock 3 minutes $label the server keeps time', () {
      fakeAsync((async) {
        var fetches = 0;
        final poller = JoinCodePoller(() async {
          fetches++;
          final server = clock.now().subtract(skew);
          return JoinCode(
            mode: JoinMode.rotating,
            url: 'u$fetches',
            serverNow: server,
            rotatesAt: server.add(const Duration(minutes: 2)),
            expiresAt: server.add(const Duration(minutes: 3)),
          );
        })..start();
        async.flushMicrotasks();
        expect(poller.value?.url, 'u1');
        async.elapse(const Duration(seconds: 119));
        expect(fetches, 1);
        expect(poller.value?.url, 'u1');
        async.elapse(const Duration(seconds: 1));
        expect(fetches, 2);
        expect(poller.value?.url, 'u2');
        poller.dispose();
      });
    });

    test('expiry follows the server clock with the kiosk $label it', () {
      fakeAsync((async) {
        var fail = false;
        final poller = JoinCodePoller(
          () async {
            if (fail) throw StateError('down');
            final server = clock.now().subtract(skew);
            return JoinCode(
              mode: JoinMode.frozen,
              url: 'a',
              serverNow: server,
              expiresAt: server.add(const Duration(minutes: 2)),
            );
          },
          backoff: Backoff(
            initial: const Duration(seconds: 8),
            random: FixedRandom(),
          ),
        )..start();
        async.flushMicrotasks();
        expect(poller.value?.url, 'a');
        fail = true;
        async.elapse(const Duration(seconds: 119));
        expect(poller.value?.url, 'a');
        async.elapse(const Duration(seconds: 1));
        expect(poller.value, isNull);
        poller.dispose();
      });
    });
  }

  test('a 401 clears the code and reports the lost session', () {
    fakeAsync((async) {
      var fail = false;
      var lost = 0;
      final poller = JoinCodePoller(() async {
        if (fail) throw ApiError(401, 'sign in first');
        return const JoinCode(mode: JoinMode.frozen, url: 'a');
      }, onUnauthorized: () => lost++)..start();
      async.flushMicrotasks();
      fail = true;
      async.elapse(const Duration(seconds: 60));
      expect(poller.value, isNull);
      expect(lost, 1);
      poller.dispose();
    });
  });

  test('only the latest join-requests response applies', () {
    fakeAsync((async) {
      final pending = <Completer<List<JoinRequest>>>[];
      final poller = JoinRequestsPoller(() {
        final c = Completer<List<JoinRequest>>();
        pending.add(c);
        return c.future;
      });
      unawaited(poller.refresh());
      unawaited(poller.refresh());
      pending[1].complete(const [JoinRequest(userId: 'u_new', name: 'New')]);
      async.flushMicrotasks();
      pending[0].complete(const [JoinRequest(userId: 'u_old', name: 'Old')]);
      async.flushMicrotasks();
      expect(poller.value.requests.single.userId, 'u_new');
      poller.dispose();
    });
  });
}
