import 'package:fixnum/fixnum.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kookbox_client/domain/room_strip.dart';
import 'package:kookbox_client/net/room_connection.dart';
import 'package:kookbox_client/protocol/protocol.dart';
import 'package:kookbox_client/state/room_state.dart';

const me = 'u_me';
const t0 = 1000000000;
const minute = 60000;
const hour = 60 * minute;

PermissionWindow window({
  bool allowed = true,
  bool limited = false,
  int remaining = 0,
  int limit = 0,
  int? resets,
  int? change,
  int? retry,
}) => PermissionWindow(
  permission: 'request_track',
  allowed: allowed,
  limited: limited,
  remaining: remaining,
  limit: limit,
  resetsAtUnixMs: resets == null ? null : Int64(resets),
  nextChangeAtUnixMs: change == null ? null : Int64(change),
  retryAtUnixMs: retry == null ? null : Int64(retry),
);

RoomState room({PermissionWindow? w, List<BanInfo> bans = const []}) =>
    RoomState(
      roomId: 'main',
      epoch: 'e1',
      bans: bans,
      policy: {'request_track': ?w},
    );

StripState at(
  int serverNow, {
  RoomState? r,
  LinkStatus status = LinkStatus.live,
  int localNow = 0,
  int since = -100000,
  int? retryAt,
  bool personal = true,
}) => stripState(
  StripInput(
    status: status,
    room: r ?? room(),
    localNowMs: localNow,
    serverNowMs: serverNow,
    statusSinceMs: since,
    retryAtLocalMs: retryAt,
    self: me,
    personal: personal,
    wallClock: (ms) => '@${(ms - t0) ~/ minute}m',
  ),
);

String? text(StripState s) => s.line?.toString();

void main() {
  group('quota', () {
    test(
      'no window or an unlimited one with no change ahead shows nothing',
      () {
        expect(text(at(t0)), isNull);
        expect(text(at(t0, r: room(w: window()))), isNull);
      },
    );

    test('unlimited until a change in the next 12 hours', () {
      final r = room(w: window(change: t0 + 13 * hour));
      final far = at(t0, r: r);
      expect(far.line, isNull);
      expect(far.wakeInMs, hour);
      final near = at(t0 + hour, r: r);
      expect(text(near), 'Unlimited requests until **@780m**');
      expect(near.wakeInMs, 12 * hour);
    });

    test('limited: what is left and when another comes back', () {
      final r = room(
        w: window(limited: true, remaining: 2, limit: 5, resets: t0 + 754000),
      );
      final s = at(t0, r: r);
      expect(text(s), '**2** of 5 requests left · another in **12:34**');
      expect(s.line!.tone, StripTone.normal);
      expect(s.wakeInMs, 1000);
      expect(text(at(t0 + 500, r: r)), contains('**12:34**'));
      expect(text(at(t0 + 1000, r: r)), contains('**12:33**'));
    });

    test('a reset after the rule changes is not advertised', () {
      final r = room(
        w: window(
          limited: true,
          remaining: 1,
          limit: 3,
          resets: t0 + 2 * hour,
          change: t0 + hour,
        ),
      );
      final s = at(t0, r: r);
      expect(text(s), '**1** of 3 requests left');
      expect(s.wakeInMs, hour);
    });

    test('exhausted: counts down to the retry, then shows the clock beyond an hour', () {
      final soon = room(
        w: window(
          allowed: false,
          limited: true,
          limit: 3,
          resets: t0 + 245000,
          retry: t0 + 245000,
        ),
      );
      final s = at(t0, r: soon);
      expect(text(s), 'You can request in **4:05**');
      expect(s.line!.tone, StripTone.warning);
      final later = room(
        w: window(
          allowed: false,
          limited: true,
          limit: 3,
          retry: t0 + 3 * hour,
        ),
      );
      final l = at(t0, r: later);
      expect(text(l), 'You can request at **@180m**');
      expect(l.wakeInMs, 2 * hour + 1);
      expect(
        text(at(t0 + 2 * hour + 1, r: later)),
        'You can request in **60:00**',
      );
    });

    test(
      'a quota reset that is blocked by a closed window waits for the retry',
      () {
        final r = room(
          w: window(
            allowed: false,
            limited: true,
            limit: 2,
            resets: t0 + 10 * minute,
            change: t0 + 30 * minute,
            retry: t0 + 3 * 24 * hour,
          ),
        );
        expect(text(at(t0, r: r)), 'You can request at **@4320m**');
      },
    );

    test('closed with no retry ahead', () {
      expect(
        text(at(t0, r: room(w: window(allowed: false)))),
        'Requests are closed',
      );
    });

    test('a passed deadline shows "Checking…" until the server re-sends', () {
      final r = room(
        w: window(allowed: false, limited: true, limit: 3, retry: t0 + 1000),
      );
      expect(text(at(t0 + 999, r: r)), 'You can request in **0:01**');
      expect(text(at(t0 + 1000, r: r)), 'Checking…');
      expect(at(t0 + 1000, r: r).wakeInMs, isNull);
      final next = room(w: window(limited: true, remaining: 3, limit: 3));
      expect(text(at(t0 + 1000, r: next)), '**3** of 3 requests left');
      final change = room(w: window(change: t0 + minute));
      expect(text(at(t0 + minute, r: change)), 'Checking…');
    });

    test('never negative and ceiled to whole seconds', () {
      expect(formatSeconds(-5), '0:00');
      expect(formatSeconds(1), '0:01');
      expect(formatSeconds(60000), '1:00');
      expect(formatSeconds(59001), '1:00');
    });
  });

  group('ban', () {
    test('a ban on me wins over the quota', () {
      final r = room(
        w: window(limited: true, remaining: 1, limit: 3),
        bans: [
          BanInfo(
            target: BanTarget(userId: me),
            untilUnixMs: Int64(t0 + hour),
          ),
        ],
      );
      final s = at(t0, r: r);
      expect(text(s), "You're banned until **@60m**");
      expect(s.line!.tone, StripTone.danger);
      expect(s.wakeInMs, hour);
      expect(text(at(t0 + hour, r: r)), '**1** of 3 requests left');
    });

    test('a permanent ban', () {
      expect(
        text(
          at(
            t0,
            r: room(
              bans: [BanInfo(target: BanTarget(userId: me))],
            ),
          ),
        ),
        "You're banned",
      );
    });

    test('other people’s bans are not mine', () {
      expect(
        text(
          at(
            t0,
            r: room(
              bans: [BanInfo(target: BanTarget(userId: 'u_x'))],
            ),
          ),
        ),
        isNull,
      );
    });
  });

  group('connection', () {
    test('a quick connect stays quiet, then says so', () {
      final quiet = at(
        t0,
        status: LinkStatus.connecting,
        localNow: 400,
        since: 0,
      );
      expect(quiet.line, isNull);
      expect(quiet.wakeInMs, 600);
      final shown = at(
        t0,
        status: LinkStatus.connecting,
        localNow: 1000,
        since: 0,
      );
      expect(text(shown), 'Connecting…');
      expect(shown.line!.action, StripAction.retry);
    });

    test('a scheduled retry counts down and offers Retry now', () {
      final s = at(
        t0,
        status: LinkStatus.reconnecting,
        localNow: 1000,
        retryAt: 7500,
      );
      expect(text(s), 'Connection lost · retrying in **0:07**');
      expect(s.line!.action, StripAction.retry);
      expect(s.wakeInMs, 500);
      final attempting = at(
        t0,
        status: LinkStatus.reconnecting,
        localNow: 8000,
        retryAt: 7500,
      );
      expect(text(attempting), 'Reconnecting…');
      expect(attempting.line!.action, StripAction.retry);
    });

    test('the link beats a ban and the quota', () {
      final r = room(
        bans: [BanInfo(target: BanTarget(userId: me))],
      );
      expect(
        text(at(t0, r: r, status: LinkStatus.reloadRequired)),
        'A new version is available',
      );
      expect(
        at(t0, r: r, status: LinkStatus.reloadRequired).line!.action,
        StripAction.reload,
      );
      expect(text(at(t0, status: LinkStatus.roomNotFound)), 'No such room');
    });

    test('the display shows only the connection', () {
      final r = room(
        bans: [BanInfo(target: BanTarget(userId: me))],
      );
      expect(at(t0, r: r, personal: false).line, isNull);
    });
  });
}
