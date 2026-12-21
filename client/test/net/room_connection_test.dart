import 'dart:async';
import 'dart:math';

import 'package:fake_async/fake_async.dart';
import 'package:fixnum/fixnum.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kookbox_client/net/backoff.dart';
import 'package:kookbox_client/net/room_connection.dart';
import 'package:kookbox_client/protocol/protocol.dart';

import '../support/fakes.dart';

const room = 'main';

class Harness {
  Harness(
    this.async, {
    this.auth = AuthCheck.ok,
    this.authDelay,
    String buildId = 'b1',
  }) {
    conn = RoomConnection(
      roomId: room,
      connect: () {
        final t = FakeTransport();
        transports.add(t);
        return t;
      },
      authenticate: () async {
        if (authDelay != null) await Future<void>.delayed(authDelay!);
        return auth;
      },
      onChange: views.add,
      onNewBuild: newBuilds.add,
      buildId: buildId,
      wakeups: wakeups.stream,
      pageHides: hides.stream,
      backoff: Backoff(random: Random(0)),
      localNow: () => localNow,
    );
  }

  int localNow = 0;

  final FakeAsync async;
  AuthCheck auth;
  Duration? authDelay;
  late final RoomConnection conn;
  final transports = <FakeTransport>[];
  final views = <RoomView>[];
  final newBuilds = <String>[];
  final wakeups = StreamController<void>.broadcast();
  final hides = StreamController<void>.broadcast();

  FakeTransport get t => transports.last;
  LinkStatus get status => conn.view.status;

  void flush() => async.flushMicrotasks();

  JoinRoom openAndJoin() {
    flush();
    t.open();
    flush();
    final cmd = t.sent.last;
    expect(cmd.hasJoinRoom(), isTrue);
    return cmd.joinRoom;
  }

  void joined({
    required String epoch,
    required int seq,
    bool resumed = false,
    String buildId = '',
  }) {
    t.pushResult(
      Result(
        commandId: t.sent.last.id,
        joinRoom: JoinRoomResult(
          epoch: epoch,
          seq: Int64(seq),
          resumed: resumed,
          buildId: buildId,
        ),
      ),
    );
    flush();
  }

  void event(Event e) {
    t.pushEvent(e);
    flush();
  }

  void live({
    String epoch = 'e1',
    int seq = 5,
    List<String> queue = const ['a'],
  }) {
    openAndJoin();
    joined(epoch: epoch, seq: seq);
    event(
      snapshotEvent(
        room,
        seq,
        epoch: epoch,
        queue: [for (final id in queue) entry(id)],
      ),
    );
    expect(status, LinkStatus.live);
  }
}

void main() {
  test('joins with an empty cursor and goes live on the snapshot', () {
    fakeAsync((async) {
      final h = Harness(async)..conn.start();
      final join = h.openAndJoin();
      expect(join.roomId, room);
      expect(join.epoch, isEmpty);
      expect(join.lastSeq, Int64.ZERO);
      expect(join.policyWindows, isTrue);
      h.joined(epoch: 'e1', seq: 3);
      expect(h.status, isNot(LinkStatus.live));
      h.event(snapshotEvent(room, 3, queue: [entry('a')]));
      expect(h.status, LinkStatus.live);
      expect(h.conn.view.room.queue.single.id, 'a');
      h.event(queueEvent(room, 4, [insertOp(0, entry('r'))]));
      expect(h.conn.view.room.queue.map((e) => e.id), ['r', 'a']);
      h.event(
        Event(
          roomId: room,
          policyWindow: PolicyWindow(
            windows: [PermissionWindow(permission: 'skip', allowed: true)],
          ),
        ),
      );
      expect(h.status, LinkStatus.live);
      expect(h.conn.view.room.policy['skip']!.allowed, isTrue);
      expect(h.conn.view.room.seq, Int64(4));
    });
  });

  test('reconnects with backoff and resumes from its cursor', () {
    fakeAsync((async) {
      final h = Harness(async)..conn.start();
      h.live(seq: 5);
      h.t.serverClose(1006);
      h.flush();
      expect(h.status, LinkStatus.reconnecting);
      expect(h.transports, hasLength(1));
      async.elapse(const Duration(seconds: 1));
      expect(h.transports, hasLength(2));
      final join = h.openAndJoin();
      expect(join.epoch, 'e1');
      expect(join.lastSeq, Int64(5));
      h.joined(epoch: 'e1', seq: 7, resumed: true);
      expect(
        h.status,
        LinkStatus.reconnecting,
        reason: 'waits for the replay target',
      );
      h.event(queueEvent(room, 6, [insertOp(1, entry('b'))]));
      expect(h.status, LinkStatus.reconnecting);
      h.event(queueEvent(room, 7, [removeOp('a')]));
      expect(h.status, LinkStatus.live);
      expect(h.conn.view.room.queue.map((e) => e.id), ['b']);
    });
  });

  test('live views carry the event that produced them', () {
    fakeAsync((async) {
      final h = Harness(async)..conn.start();
      h.live(seq: 5);
      final ev = queueEvent(room, 6, [insertOp(0, entry('r'))]);
      h.event(ev);
      expect(h.views.last.event?.queueChanged.ops.single.insert.entry.id, 'r');
      expect(h.views.last.replayed, isFalse);
      h.t.serverClose(1006);
      h.flush();
      expect(h.views.last.event, isNull);
    });
  });

  test('a scheduled retry is visible and retryNow skips the wait', () {
    fakeAsync((async) {
      final h = Harness(async)..conn.start();
      h.live(seq: 5);
      h.localNow = 1000;
      h.t.serverClose(1006);
      h.flush();
      final retryAt = h.conn.view.retryAtLocalMs;
      expect(retryAt, isNotNull);
      expect(retryAt, greaterThanOrEqualTo(1000));
      expect(h.transports, hasLength(1));
      h.conn.retryNow();
      h.flush();
      expect(h.transports, hasLength(2));
      expect(h.conn.view.retryAtLocalMs, isNull);
    });
  });

  test('retryNow replaces a hung handshake or a pending join at once', () {
    fakeAsync((async) {
      final h = Harness(async)..conn.start();
      h.flush();
      h.conn.retryNow();
      h.flush();
      expect(h.transports, hasLength(2));
      expect(h.transports.first.closed, isTrue);
      expect(h.transports.first.closeReason, 'retry now');
      h.openAndJoin();
      h.conn.retryNow();
      h.flush();
      expect(h.transports, hasLength(3));
      expect(h.transports[1].closeReason, 'retry now');
      h.live();
      h.conn.retryNow();
      h.flush();
      expect(h.transports, hasLength(3), reason: 'a live link is kept');
      expect(h.t.closed, isFalse);
    });
  });

  test('a resume with nothing missed goes live at once', () {
    fakeAsync((async) {
      final h = Harness(async)..conn.start();
      h.live(seq: 5);
      h.t.serverClose(4001);
      async.elapse(const Duration(seconds: 1));
      h.openAndJoin();
      h.joined(epoch: 'e1', seq: 5, resumed: true);
      expect(h.status, LinkStatus.live);
    });
  });

  test('a new epoch takes the snapshot afresh', () {
    fakeAsync((async) {
      final h = Harness(async)..conn.start();
      h.live(seq: 5);
      h.t.serverClose(1001);
      async.elapse(const Duration(seconds: 1));
      h.openAndJoin();
      h.joined(epoch: 'e2', seq: 1);
      h.event(snapshotEvent(room, 1, epoch: 'e2', queue: [entry('z')]));
      expect(h.status, LinkStatus.live);
      expect(h.conn.view.room.epoch, 'e2');
      expect(h.conn.view.room.queue.single.id, 'z');
    });
  });

  test('a gap reconnects at once with an empty cursor', () {
    fakeAsync((async) {
      final h = Harness(async)..conn.start();
      h.live(seq: 5);
      final first = h.t;
      h.event(queueEvent(room, 9, []));
      expect(first.closed, isTrue);
      expect(h.transports, hasLength(2));
      final join = h.openAndJoin();
      expect(join.epoch, isEmpty);
      expect(join.lastSeq, Int64.ZERO);
      expect(
        h.conn.view.room.queue.single.id,
        'a',
        reason: 'old state shown until the snapshot',
      );
    });
  });

  test('a forced resync survives a failed attempt', () {
    fakeAsync((async) {
      final h = Harness(async)..conn.start();
      h.live(seq: 5);
      h.event(queueEvent(room, 9, []));
      h.openAndJoin();
      h.t.serverClose(1006);
      async.elapse(const Duration(seconds: 1));
      final join = h.openAndJoin();
      expect(join.epoch, isEmpty);
      h.joined(epoch: 'e1', seq: 9);
      h.event(snapshotEvent(room, 9));
      h.t.serverClose(1006);
      async.elapse(const Duration(seconds: 1));
      expect(h.openAndJoin().lastSeq, Int64(9));
    });
  });

  test('stale frames from a dropped socket are ignored', () {
    fakeAsync((async) {
      final h = Harness(async)..conn.start();
      h.live(seq: 5);
      final first = h.t;
      h.event(queueEvent(room, 9, []));
      expect(() => first.pushEvent(queueEvent(room, 10, [])), throwsStateError);
      expect(h.transports, hasLength(2));
    });
  });

  test('reload and protocol close are terminal', () {
    fakeAsync((async) {
      final h = Harness(async)..conn.start();
      h.live();
      h.event(Event(reload: Reload(serverProtocol: 2)));
      expect(h.status, LinkStatus.reloadRequired);
      async.elapse(const Duration(minutes: 1));
      expect(h.transports, hasLength(1));
    });
    fakeAsync((async) {
      final h = Harness(async)..conn.start();
      h.live();
      h.t.serverClose(closeProtocol);
      h.flush();
      expect(h.status, LinkStatus.reloadRequired);
    });
  });

  test('a join from a server with another build requires a reload', () {
    fakeAsync((async) {
      final h = Harness(async)..conn.start();
      h.openAndJoin();
      h.joined(epoch: 'e1', seq: 1, buildId: 'b2');
      expect(h.status, LinkStatus.reloadRequired);
      expect(h.newBuilds, ['b2']);
      expect(h.t.closed, isTrue);
      async.elapse(const Duration(minutes: 1));
      expect(h.transports, hasLength(1));
    });
  });

  test('a matching or unstamped build joins as usual', () {
    for (final (client, server) in [('b1', 'b1'), ('b1', ''), ('', 'b2')]) {
      fakeAsync((async) {
        final h = Harness(async, buildId: client)..conn.start();
        h.openAndJoin();
        h.joined(epoch: 'e1', seq: 1, buildId: server);
        h.event(snapshotEvent(room, 1));
        expect(h.status, LinkStatus.live, reason: '$client vs $server');
        expect(h.newBuilds, isEmpty);
      });
    }
  });

  test('unknown room is terminal; other join errors retry', () {
    fakeAsync((async) {
      final h = Harness(async)..conn.start();
      h.openAndJoin();
      h.t.pushResult(
        Result(
          commandId: h.t.sent.last.id,
          error: Error(code: ErrorCode.ERROR_CODE_INVALID),
        ),
      );
      h.flush();
      expect(h.status, LinkStatus.roomNotFound);
    });
    fakeAsync((async) {
      final h = Harness(async)..conn.start();
      h.openAndJoin();
      h.t.pushResult(
        Result(
          commandId: h.t.sent.last.id,
          error: Error(code: ErrorCode.ERROR_CODE_UNAVAILABLE),
        ),
      );
      h.flush();
      expect(h.status, LinkStatus.reconnecting);
      async.elapse(const Duration(seconds: 1));
      expect(h.transports, hasLength(2));
    });
  });

  test('a join with no answer times out and retries', () {
    fakeAsync((async) {
      final h = Harness(async)..conn.start();
      h.openAndJoin();
      async.elapse(const Duration(seconds: 15));
      expect(h.t.closed, isTrue);
      expect(h.t.closeReason, 'join timeout');
      expect(h.status, LinkStatus.reconnecting);
    });
  });

  test('a drop checks the session: rejected is terminal, failures retry', () {
    fakeAsync((async) {
      final h = Harness(async, auth: AuthCheck.rejected)..conn.start();
      h.flush();
      expect(h.transports, hasLength(1));
      h.t.serverClose(1006);
      h.flush();
      expect(h.status, LinkStatus.unauthorized);
      async.elapse(const Duration(minutes: 1));
      expect(h.transports, hasLength(1));
    });
    fakeAsync((async) {
      final h = Harness(async, auth: AuthCheck.failed)..conn.start();
      h.flush();
      h.t.serverClose(1006);
      h.flush();
      expect(h.status, LinkStatus.reconnecting);
      async.elapse(const Duration(seconds: 1));
      expect(h.transports, hasLength(2));
    });
  });

  test('a denied join is terminal: not a member', () {
    fakeAsync((async) {
      final h = Harness(async)..conn.start();
      h.openAndJoin();
      h.t.pushResult(
        Result(
          commandId: h.t.sent.last.id,
          error: Error(code: ErrorCode.ERROR_CODE_DENIED),
        ),
      );
      h.flush();
      expect(h.status, LinkStatus.notMember);
      async.elapse(const Duration(minutes: 1));
      expect(h.transports, hasLength(1));
    });
  });

  test('losing membership clears the room', () {
    fakeAsync((async) {
      final h = Harness(async)..conn.start();
      h.openAndJoin();
      h.joined(epoch: 'e1', seq: 0);
      h.event(snapshotEvent(room, 1, queue: [entry('a')]));
      expect(h.conn.view.room.queue, isNotEmpty);
      h.t.serverClose(4004);
      h.flush();
      async.elapse(const Duration(seconds: 2));
      h.openAndJoin();
      h.t.pushResult(
        Result(
          commandId: h.t.sent.last.id,
          error: Error(code: ErrorCode.ERROR_CODE_DENIED),
        ),
      );
      h.flush();
      expect(h.status, LinkStatus.notMember);
      expect(h.conn.view.room.queue, isEmpty);
      expect(h.conn.view.room.hasSnapshot, isFalse);
    });
  });

  test('close 4003 signs the device out; 4004 reconnects', () {
    fakeAsync((async) {
      final h = Harness(async)..conn.start();
      h.openAndJoin();
      h.joined(epoch: 'e1', seq: 0);
      h.t.serverClose(4004);
      h.flush();
      expect(h.status, LinkStatus.reconnecting);
      async.elapse(const Duration(seconds: 2));
      expect(h.transports, hasLength(2));
      h.openAndJoin();
      h.t.serverClose(closeRevoked);
      h.flush();
      expect(h.status, LinkStatus.unauthorized);
      async.elapse(const Duration(minutes: 1));
      expect(h.transports, hasLength(2));
    });
  });

  test('a join that never completes its snapshot times out', () {
    fakeAsync((async) {
      final h = Harness(async)..conn.start();
      h.openAndJoin();
      h.joined(epoch: 'e1', seq: 3);
      async.elapse(const Duration(seconds: 15));
      expect(h.t.closed, isTrue);
      expect(h.status, LinkStatus.reconnecting);
    });
  });

  test('a replay that stalls part way times out', () {
    fakeAsync((async) {
      final h = Harness(async)..conn.start();
      h.live(seq: 5);
      h.t.serverClose(1006);
      async.elapse(const Duration(seconds: 1));
      h.openAndJoin();
      h.joined(epoch: 'e1', seq: 8, resumed: true);
      h.event(queueEvent(room, 6, []));
      async.elapse(const Duration(seconds: 15));
      expect(h.transports, hasLength(2));
      expect(h.t.closed, isTrue);
    });
  });

  test('a wakeup while live probes the socket with a ping', () {
    fakeAsync((async) {
      final h = Harness(async)..conn.start();
      h.live(seq: 5);
      h.wakeups.add(null);
      h.flush();
      final sent = h.t.sent.reversed.take(2).toList();
      expect(sent.last.hasPing(), isTrue);
      expect(
        sent.first.joinRoom.lastSeq,
        Int64(5),
        reason: 'once alive, rejoin to refresh join-only state',
      );
      h.joined(epoch: 'e1', seq: 5, resumed: true);
      expect(h.status, LinkStatus.live);
      async.elapse(const Duration(seconds: 30));
      expect(h.transports, hasLength(1));

      h.t.answer = null;
      h.wakeups.add(null);
      h.flush();
      async.elapse(const Duration(seconds: 5));
      expect(
        h.transports.first.closed,
        isTrue,
        reason: 'a half-open socket never answers',
      );
      expect(h.transports.first.closeReason, 'no answer to ping');
      expect(h.transports, hasLength(2), reason: 'reconnects at once');
      expect(h.openAndJoin().lastSeq, Int64(5));
    });
  });

  test('silence while live is probed, and any frame counts as an answer', () {
    fakeAsync((async) {
      final h = Harness(async)..conn.start();
      h.live();
      h.t.answer = null;
      async.elapse(RoomConnection.idleBeforePing);
      expect(h.t.sent.last.hasPing(), isTrue);
      async.elapse(const Duration(seconds: 4));
      h.event(queueEvent(room, 6, []));
      async.elapse(const Duration(seconds: 4));
      expect(h.transports.single.closed, isFalse);
      async.elapse(const Duration(seconds: 10));
      expect(h.transports.first.closed, isTrue);
      expect(h.transports, hasLength(2));
    });
  });

  test('leaving the page closes the socket until the page is shown again', () {
    fakeAsync((async) {
      final h = Harness(async)..conn.start();
      h.live(seq: 5);
      h.hides.add(null);
      h.flush();
      expect(h.transports.single.closed, isTrue);
      async.elapse(const Duration(minutes: 5));
      expect(h.transports, hasLength(1), reason: 'no retries while hidden');
      h.wakeups.add(null);
      h.flush();
      expect(h.transports, hasLength(2));
      final join = h.openAndJoin();
      expect(join.lastSeq, Int64(5));
    });
  });

  test('a command timeout reconnects', () {
    fakeAsync((async) {
      final h = Harness(async)..conn.start();
      h.live();
      h.conn
          .send(Command(request: Request()))
          .catchError((Object _) => Result());
      async.elapse(const Duration(seconds: 16));
      expect(h.transports.first.closed, isTrue);
      expect(h.transports.first.closeReason, 'command timeout (request)');
      expect(h.transports, hasLength(2));
      expect(h.openAndJoin().lastSeq, Int64(5));
    });
  });

  test('an answer slower than the server budget keeps the link', () {
    fakeAsync((async) {
      final h = Harness(async)..conn.start();
      h.live();
      Result? got;
      h.conn.send(Command(request: Request())).then((r) => got = r);
      final id = h.t.sent.last.id;
      async.elapse(const Duration(seconds: 12));
      expect(
        h.t.sent.where((c) => c.hasPing()),
        isEmpty,
        reason: 'no idle probe while a command is outstanding',
      );
      h.t.pushResult(Result(commandId: id, request: RequestResult()));
      h.flush();
      expect(got, isNotNull);
      expect(h.transports.single.closed, isFalse);
      expect(h.status, LinkStatus.live);
    });
  });

  test('a hung session check never delays connecting', () {
    fakeAsync((async) {
      final h = Harness(async, authDelay: const Duration(minutes: 5))
        ..conn.start();
      h.flush();
      expect(h.transports, hasLength(1));
      h.live();
      h.t.serverClose(1006);
      async.elapse(const Duration(seconds: 1));
      expect(h.transports, hasLength(2));
    });
  });

  test('a hung handshake times out and retries', () {
    fakeAsync((async) {
      final h = Harness(async)..conn.start();
      async.elapse(const Duration(seconds: 10));
      expect(h.transports.first.closed, isTrue);
      expect(h.transports.first.closeReason, 'handshake timeout');
      expect(h.status, LinkStatus.reconnecting);
    });
  });

  test('a late rejection from the session check signs out', () {
    fakeAsync((async) {
      final h = Harness(
        async,
        auth: AuthCheck.rejected,
        authDelay: const Duration(seconds: 3),
      )..conn.start();
      h.live();
      async.elapse(const Duration(seconds: 3));
      expect(h.status, LinkStatus.unauthorized);
      expect(h.t.closed, isTrue);
      async.elapse(const Duration(minutes: 1));
      expect(h.transports, hasLength(1));
    });
  });

  test('reconnect drops the socket and joins again', () {
    fakeAsync((async) {
      final h = Harness(async)..conn.start();
      h.live(seq: 5);
      h.conn
        ..forgetSnapshot()
        ..reconnect();
      h.flush();
      expect(h.transports.first.closeReason, 'user changed');
      expect(h.transports, hasLength(2));
      expect(h.openAndJoin().lastSeq, Int64.ZERO);
    });
  });

  test('repeated wakeups during a probe do not stack deadlines', () {
    fakeAsync((async) {
      final h = Harness(async)..conn.start();
      h.live(seq: 5);
      h.t.answer = null;
      h.wakeups.add(null);
      h.flush();
      async.elapse(const Duration(seconds: 3));
      h.wakeups.add(null);
      h.flush();
      expect(h.t.sent.where((c) => c.hasPing()), hasLength(1));
      async.elapse(const Duration(seconds: 2));
      expect(h.transports.first.closed, isTrue);
    });
  });

  test('a wakeup retries immediately', () {
    fakeAsync((async) {
      final h = Harness(async)..conn.start();
      h.live();
      h.t.serverClose(1006);
      h.flush();
      for (var i = 0; i < 6; i++) {
        h.wakeups.add(null);
        h.flush();
        h.t.serverClose(1006);
        h.flush();
      }
      expect(h.transports, hasLength(7));
    });
  });

  test('commands resolve, fail, time out or disconnect', () {
    fakeAsync((async) {
      final h = Harness(async)..conn.start();
      expect(
        () => h.conn.send(Command(search: Search(query: 'x'))),
        throwsA(isA<Disconnected>()),
      );
      h.live();

      Result? ok;
      h.conn.send(Command(search: Search(query: 'x'))).then((r) => ok = r);
      h.flush();
      final search = h.t.sent.last;
      expect(search.hasSearch(), isTrue);
      h.t.pushResult(
        Result(commandId: search.id, search: SearchResult(total: 1)),
      );
      h.flush();
      expect(ok!.search.total, 1);

      Object? err;
      h.conn.send(Command(request: Request())).catchError((Object e) {
        err = e;
        return Result();
      });
      h.flush();
      h.t.pushResult(
        Result(
          commandId: h.t.sent.last.id,
          error: Error(code: ErrorCode.ERROR_CODE_QUOTA),
        ),
      );
      h.flush();
      expect(err, isA<CommandError>());

      h.conn.send(Command(request: Request())).catchError((Object e) {
        err = e;
        return Result();
      });
      h.flush();
      h.t.serverClose(1006);
      h.flush();
      expect(err, isA<Disconnected>());

      async.elapse(const Duration(seconds: 1));
      h.openAndJoin();
      h.joined(epoch: 'e1', seq: 5, resumed: true);
      h.conn.send(Command(request: Request())).catchError((Object e) {
        err = e;
        return Result();
      });
      async.elapse(const Duration(seconds: 16));
      expect(err, isA<CommandTimeout>());
    });
  });

  test('a command answered after a second is logged as slow', () {
    fakeAsync((async) {
      final logged = <String>[];
      final print = debugPrint;
      debugPrint = (m, {wrapWidth}) => logged.add(m ?? '');
      addTearDown(() => debugPrint = print);
      final h = Harness(async)..conn.start();
      h.live();

      for (final wait in [Duration.zero, const Duration(milliseconds: 1200)]) {
        h.conn.send(Command(browse: Browse()));
        h.flush();
        async.elapse(wait);
        h.t.pushResult(
          Result(commandId: h.t.sent.last.id, browse: BrowseResult()),
        );
        h.flush();
      }
      expect(logged.where((m) => m.contains('slow command')), [
        'kookbox: slow command browse: 1200ms',
      ]);
    });
  });

  test('dispose closes the socket and stops retrying', () {
    fakeAsync((async) {
      final h = Harness(async)..conn.start();
      h.live();
      final t = h.t;
      h.conn.dispose();
      expect(t.closed, isTrue);
      async.elapse(const Duration(minutes: 1));
      expect(h.transports, hasLength(1));
    });
  });

  test('the server clock offset comes from fresh events only', () {
    fakeAsync((async) {
      final h = Harness(async)..conn.start();
      h.live(seq: 5);
      expect(h.conn.view.serverOffsetMs, isNull);
      h.localNow = 1000;
      h.event(queueEvent(room, 6, [])..atUnixMs = Int64(5000));
      expect(h.conn.view.serverOffsetMs, 4000);
      expect(h.conn.view.serverNow(2000), 6000);
      h.localNow = 2000;
      h.event(queueEvent(room, 7, [])..atUnixMs = Int64(5500));
      expect(h.conn.view.serverOffsetMs, 4000, reason: 'a delayed sample');

      h.t.serverClose(1006);
      h.flush();
      async.elapse(const Duration(seconds: 1));
      h.localNow = 10000;
      h.openAndJoin();
      h.joined(epoch: 'e1', seq: 9, resumed: true);
      h.event(queueEvent(room, 8, [])..atUnixMs = Int64(6000));
      h.event(queueEvent(room, 9, [])..atUnixMs = Int64(7000));
      expect(h.conn.view.serverOffsetMs, 4000, reason: 'replays are stale');
      h.localNow = 11000;
      h.event(queueEvent(room, 10, [])..atUnixMs = Int64(13000));
      expect(h.conn.view.serverOffsetMs, 2000);
    });
  });

  test('a rating sticks only to the entry still playing', () {
    fakeAsync((async) {
      final h = Harness(async)..conn.start();
      h.openAndJoin();
      h.joined(epoch: 'e1', seq: 5);
      h.event(snapshotEvent(room, 5, now: entry('np')));
      h.conn.setMyRating('other', 3);
      expect(h.conn.view.room.myRating, isNull);
      h.conn.setMyRating('np', 2);
      expect(h.conn.view.room.myRating, 2);
      expect(h.conn.view.status, LinkStatus.live);
      h.event(
        Event(
          roomId: room,
          myRating: MyRating(entryId: 'np', stars: 3),
        ),
      );
      expect(h.conn.view.room.myRating, 3);
      h.event(
        Event(
          roomId: room,
          myRating: MyRating(entryId: 'np'),
        ),
      );
      expect(h.conn.view.room.myRating, isNull);
      h.event(
        Event(
          roomId: room,
          myRating: MyRating(entryId: 'old', stars: 1),
        ),
      );
      expect(h.conn.view.room.myRating, isNull);
    });
  });

  test('forgetting the snapshot rejoins with an empty cursor', () {
    fakeAsync((async) {
      final h = Harness(async)..conn.start();
      h.openAndJoin();
      h.joined(epoch: 'e1', seq: 5);
      h.event(snapshotEvent(room, 5, now: entry('np')));
      h.conn.setMyRating('np', 2);
      h.conn.forgetSnapshot();
      expect(h.conn.view.room.myRating, isNull, reason: 'not the new user');
      h.t.serverClose(1001);
      async.elapse(const Duration(seconds: 1));
      final join = h.openAndJoin();
      expect((join.epoch, join.lastSeq), ('', Int64.ZERO));
    });
  });
}
