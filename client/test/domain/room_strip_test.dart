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

RoomState room({
  PermissionWindow? w,
  List<BanInfo> bans = const [],
  String held = '',
}) => RoomState(
  held: held,
  roomId: 'main',
  epoch: 'e1',
  bans: bans,
  policy: {'request_track': ?w},
);

StripInput input(
  int serverNow, {
  RoomState? r,
  LinkStatus status = LinkStatus.live,
  int localNow = 0,
  int since = -100000,
  int? retryAt,
  bool personal = true,
  bool listening = false,
}) => StripInput(
  status: status,
  room: r ?? room(),
  localNowMs: localNow,
  serverNowMs: serverNow,
  statusSinceMs: since,
  retryAtLocalMs: retryAt,
  self: me,
  personal: personal,
  listening: listening,
  wallClock: (ms) => '@${(ms - t0) ~/ minute}m',
);

StripState at(
  int serverNow, {
  RoomState? r,
  LinkStatus status = LinkStatus.live,
  int localNow = 0,
  int since = -100000,
  int? retryAt,
  bool personal = true,
  bool listening = false,
}) => stripState(
  input(
    serverNow,
    r: r,
    status: status,
    localNow: localNow,
    since: since,
    retryAt: retryAt,
    personal: personal,
    listening: listening,
  ),
);

QuotaState q(int serverNow, {RoomState? r, LinkStatus? status}) =>
    quotaState(input(serverNow, r: r, status: status ?? LinkStatus.live));

String? text(StripState s) => s.line?.toString();
String? quota(QuotaState s) => s.line?.toString();

void main() {
  group('quota', () {
    test(
      'no window or an unlimited one with no change ahead shows nothing',
      () {
        expect(quota(q(t0)), isNull);
        expect(quota(q(t0, r: room(w: window()))), isNull);
      },
    );

    test('unlimited until a change in the next 12 hours', () {
      final r = room(w: window(change: t0 + 13 * hour));
      final far = q(t0, r: r);
      expect(far.line, isNull);
      expect(far.wakeInMs, hour);
      final near = q(t0 + hour, r: r);
      expect(quota(near), 'Unlimited requests until **@780m**');
      expect(near.badge, isNull);
      expect(near.wakeInMs, 12 * hour);
    });

    test('limited: what is left and when another comes back', () {
      final r = room(
        w: window(limited: true, remaining: 2, limit: 5, resets: t0 + 754000),
      );
      final s = q(t0, r: r);
      expect(quota(s), '**2** of 5 requests left · another in **12:34**');
      expect(s.line!.tone, StripTone.normal);
      expect(s.badge, '2');
      expect(s.wakeInMs, 1000);
      expect(quota(q(t0 + 500, r: r)), contains('**12:34**'));
      expect(quota(q(t0 + 1000, r: r)), contains('**12:33**'));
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
      final s = q(t0, r: r);
      expect(quota(s), '**1** of 3 requests left');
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
      final s = q(t0, r: soon);
      expect(quota(s), 'You can request in **4:05**');
      expect(s.badge, '5m');
      expect(s.line!.tone, StripTone.warning);
      final later = room(
        w: window(
          allowed: false,
          limited: true,
          limit: 3,
          retry: t0 + 3 * hour,
        ),
      );
      final l = q(t0, r: later);
      expect(quota(l), 'You can request at **@180m**');
      expect(l.badge, '3h');
      expect(q(t0 + hour, r: later).badge, '2h');
      expect(q(t0 + 30 * minute, r: later).wakeInMs, 30 * minute);
      expect(l.wakeInMs, hour);
      expect(
        quota(q(t0 + 2 * hour + 1, r: later)),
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
        expect(quota(q(t0, r: r)), 'You can request at **@4320m**');
      },
    );

    test('closed with no retry ahead', () {
      final s = q(t0, r: room(w: window(allowed: false)));
      expect(quota(s), 'Requests are closed');
      expect(s.badge, '✕');
    });

    test('a passed deadline shows "Checking…" until the server re-sends', () {
      final r = room(
        w: window(allowed: false, limited: true, limit: 3, retry: t0 + 1000),
      );
      expect(quota(q(t0 + 999, r: r)), 'You can request in **0:01**');
      expect(q(t0 + 999, r: r).badge, '1s');
      expect(quota(q(t0 + 1000, r: r)), 'Checking…');
      expect(q(t0 + 1000, r: r).badge, isNull);
      expect(q(t0 + 1000, r: r).wakeInMs, isNull);
      final next = room(w: window(limited: true, remaining: 3, limit: 3));
      expect(quota(q(t0 + 1000, r: next)), '**3** of 3 requests left');
      final change = room(w: window(change: t0 + minute));
      expect(quota(q(t0 + minute, r: change)), 'Checking…');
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
      expect(at(t0 + hour, r: r).line, isNull);
      final banned = q(t0, r: r);
      expect(banned.badge, isNull);
      expect(banned.wakeInMs, hour);
      expect(q(t0 + hour, r: r).badge, '1');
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
    test('the quota is not part of the strip and hides while offline', () {
      final r = room(w: window(limited: true, remaining: 2, limit: 5));
      expect(at(t0, r: r).line, isNull);
      expect(q(t0, r: r, status: LinkStatus.reconnecting).badge, isNull);
    });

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

    test('a held queue says why, on the display too', () {
      final r = room(held: 'the device is offline');
      for (final personal in [true, false]) {
        final s = at(t0, r: r, personal: personal);
        expect(text(s), 'The device is offline');
        expect(s.line!.tone, StripTone.warning);
      }
    });

    group('a track off the stream', () {
      RoomState playing({
        bool onStream = false,
        bool paused = false,
        String held = '',
        List<BanInfo> bans = const [],
      }) {
        final now = QueueEntry(id: 'np');
        return RoomState(
          roomId: 'main',
          epoch: 'e1',
          nowPlaying: now,
          nowPlayingStartsAtStreamPosMs: onStream ? Int64(0) : null,
          progress: ProgressPoint(entry: now, atStreamPosMs: 0, atUnixMs: t0),
          paused: paused,
          held: held,
          bans: bans,
        );
      }

      const note = "This track is playing on the room's speakers only";

      test('is noted for a listener', () {
        expect(text(at(t0, r: playing(), listening: true)), note);
        expect(at(t0, r: playing()).line, isNull);
      });

      test('is not noted on the stream, while paused or before it starts', () {
        for (final r in [
          playing(onStream: true),
          playing(paused: true),
          RoomState(
            roomId: 'main',
            nowPlaying: QueueEntry(id: 'np'),
          ),
        ]) {
          expect(at(t0, r: r, listening: true).line, isNull);
        }
      });

      test('gives way to a held queue and a ban', () {
        expect(
          text(at(t0, r: playing(held: 'offline'), listening: true)),
          'Offline',
        );
        final banned = playing(
          bans: [BanInfo(target: BanTarget(userId: me))],
        );
        expect(text(at(t0, r: banned, listening: true)), "You're banned");
      });
    });

    test("the display leaves out the user's own ban", () {
      final r = room(
        bans: [BanInfo(target: BanTarget(userId: me))],
      );
      expect(at(t0, r: r, personal: false).line, isNull);
    });
  });
}
