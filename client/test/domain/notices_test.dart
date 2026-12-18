import 'package:fixnum/fixnum.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kookbox_client/domain/notices.dart';
import 'package:kookbox_client/protocol/protocol.dart';
import 'package:kookbox_client/state/room_state.dart';

import '../support/fakes.dart';

const now = 1000000;
const me = 'u_me';

RoomState room({
  QueueEntry? playing,
  List<QueueEntry> queue = const [],
  List<BanInfo> bans = const [],
}) => RoomState(
  roomId: 'main',
  epoch: 'e1',
  nowPlaying: playing,
  queue: queue,
  bans: bans,
);

const ctx = NoticeContext(
  self: me,
  serverNowMs: now,
  names: {'u_ali': 'Ali', 'u_sam': 'Sam'},
);

List<Notice> notices(RoomState before, Event e) => noticesFor(before, e, ctx);

String text(Notice n) => switch (n) {
  ToastNotice() => n.runs.join(),
  StatusNotice() => '${n.glyph.name} ${n.label ?? ''} ${n.actorId}'.trim(),
  RetractNotice() => 'retract ${n.tag}',
};

List<String> texts(List<Notice> ns) => ns.map(text).toList();

Event queueChanged(
  QueueChangeReason reason,
  List<QueueOp> ops, {
  String by = '',
}) => Event(
  roomId: 'main',
  seq: Int64(2),
  queueChanged: QueueChanged(reason: reason, byUserId: by, ops: ops),
);

Poll poll({
  String by = 'u_sam',
  List<String> keep = const [],
  List<String> skip = const [],
  int endsAt = now + 30000,
  PollOutcome outcome = PollOutcome.POLL_OUTCOME_UNSPECIFIED,
}) => Poll(
  startedByUserId: by,
  endsAtUnixMs: Int64(endsAt),
  durationMs: 30000,
  keepUserIds: keep,
  skipUserIds: skip,
  outcome: outcome,
);

Event ev(void Function(Event) set) {
  final e = Event(roomId: 'main', seq: Int64(2));
  set(e);
  return e;
}

void main() {
  group('requests', () {
    test('a request names the requester and the track', () {
      final e = entry('a', title: 'Dreams', by: 'u_ali');
      final ns = notices(
        room(),
        queueChanged(QueueChangeReason.QUEUE_CHANGE_REASON_TRACK_REQUESTED, [
          insertOp(0, e),
        ]),
      );
      expect(texts(ns), ['**Ali** requested **Dreams**']);
      final t = ns.single as ToastNotice;
      expect(t.actorId, 'u_ali');
      expect(t.detail, 'Artist');
    });

    test('a dedication replaces the artist as the detail', () {
      final e = entry('a', title: 'Dreams', by: 'u_ali')
        ..dedication = 'for Sam';
      final t =
          notices(
                room(),
                queueChanged(
                  QueueChangeReason.QUEUE_CHANGE_REASON_TRACK_REQUESTED,
                  [insertOp(0, e)],
                ),
              ).single
              as ToastNotice;
      expect(t.detail, '“for Sam”');
    });

    test('an album request is one toast', () {
      final tracks = [
        for (final id in ['a', 'b', 'c'])
          entry(id, by: 'u_ali')..track.album = 'Rumours',
      ];
      final ns = notices(
        room(),
        queueChanged(QueueChangeReason.QUEUE_CHANGE_REASON_TRACK_REQUESTED, [
          for (final (i, e) in tracks.indexed) insertOp(i, e),
        ]),
      );
      expect(texts(ns), ['**Ali** requested 3 tracks from **Rumours**']);
      final dedicated = notices(
        room(),
        queueChanged(QueueChangeReason.QUEUE_CHANGE_REASON_TRACK_REQUESTED, [
          for (final (i, e) in tracks.indexed)
            insertOp(i, e.deepCopy()..dedication = 'for Sam'),
        ]),
      );
      expect((dedicated.single as ToastNotice).detail, '“for Sam”');
    });

    test('own requests, fillers and separators are silent', () {
      final ns = notices(
        room(queue: [entry('f')]),
        queueChanged(
          QueueChangeReason.QUEUE_CHANGE_REASON_UPCOMING_REPLACED_WITH_REQUEST,
          [removeOp('f'), insertOp(0, entry('sep'))],
        ),
      );
      expect(ns, isEmpty);
      expect(
        notices(
          room(),
          queueChanged(QueueChangeReason.QUEUE_CHANGE_REASON_TRACK_REQUESTED, [
            insertOp(0, entry('mine', by: me)),
          ]),
        ),
        isEmpty,
      );
    });

    test('an unknown requester falls back to the name on the entry', () {
      final e = entry('a', title: 'Dreams', by: 'u_new')
        ..requestedByName = 'Newbie';
      expect(
        texts(
          notices(
            room(),
            queueChanged(
              QueueChangeReason.QUEUE_CHANGE_REASON_TRACK_REQUESTED,
              [insertOp(0, e)],
            ),
          ),
        ),
        ['**Newbie** requested **Dreams**'],
      );
    });
  });

  group('dedications', () {
    Event requested(QueueEntry e) => queueChanged(
      QueueChangeReason.QUEUE_CHANGE_REASON_TRACK_REQUESTED,
      [insertOp(0, e)],
    );

    test('others see who it is for', () {
      final e = entry('a', title: 'Dreams', by: 'u_ali')
        ..dedication = 'happy birthday'
        ..dedicatedToUserId = 'u_sam';
      final t = notices(room(), requested(e)).single as ToastNotice;
      expect(text(t), '**Ali** requested **Dreams**');
      expect(t.tag, dedicationTag('a'));
      expect(t.detail, '“happy birthday” — for Sam');
    });

    test('the recipient gets one toast saying it is for them', () {
      final e = entry('a', title: 'Dreams', by: 'u_ali')
        ..dedication = 'happy birthday'
        ..dedicatedToUserId = me;
      final ns = notices(room(), requested(e));
      expect(texts(ns), ['**Ali** dedicated **Dreams** to you']);
      expect((ns.single as ToastNotice).detail, '“happy birthday”');
    });

    test('a removed dedication names who removed it, except to them', () {
      final e = entry('a', title: 'Dreams', by: 'u_ali');
      Event cleared(String by) => queueChanged(
        QueueChangeReason.QUEUE_CHANGE_REASON_DEDICATION_CLEARED,
        [QueueOp(update: QueueUpdate(entry: e))],
        by: by,
      );
      expect(texts(notices(room(queue: [e]), cleared('u_sam'))), [
        'retract dedication:a',
        '**Sam** removed the dedication on **Dreams**',
      ]);
      expect(texts(notices(room(queue: [e]), cleared(me))), [
        'retract dedication:a',
      ]);
    });
  });

  test('a profile refresh says nothing', () {
    final e = entry('a', title: 'Dreams', by: 'u_ali');
    final restyled = e.deepCopy()..requestedByAvatar = 'mic:pink';
    expect(
      notices(
        room(queue: [e]),
        queueChanged(QueueChangeReason.QUEUE_CHANGE_REASON_UNSPECIFIED, [
          QueueOp(update: QueueUpdate(entry: restyled)),
        ]),
      ),
      isEmpty,
    );
  });

  group('skips and failures', () {
    test('skipping an upcoming track names who did it', () {
      final ns = notices(
        room(queue: [entry('a', title: 'Dreams')]),
        queueChanged(
          QueueChangeReason.QUEUE_CHANGE_REASON_UPCOMING_TRACK_SKIPPED,
          [removeOp('a')],
          by: 'u_sam',
        ),
      );
      expect(texts(ns), ['**Sam** skipped **Dreams**']);
    });

    test('skipping the playing track comes from TrackChanged.previous', () {
      final ns = notices(
        room(playing: entry('np', title: 'Teardrop')),
        ev(
          (e) => e.trackChanged = TrackChanged(
            previous: TrackEnding(
              entryId: 'np',
              reason: QueueChangeReason.QUEUE_CHANGE_REASON_TRACK_SKIPPED,
              byUserId: me,
            ),
          ),
        ),
      );
      expect(texts(ns), ['**You** skipped **Teardrop**']);
    });

    test('voted-off and banned removals leave it to the outcome events', () {
      for (final reason in [
        QueueChangeReason.QUEUE_CHANGE_REASON_TRACK_VOTED,
        QueueChangeReason.QUEUE_CHANGE_REASON_TRACK_BANNED,
      ]) {
        expect(
          notices(
            room(playing: entry('np')),
            ev(
              (e) => e.trackChanged = TrackChanged(
                previous: TrackEnding(entryId: 'np', reason: reason),
              ),
            ),
          ),
          isEmpty,
        );
      }
      expect(
        notices(
          room(queue: [entry('a')]),
          queueChanged(
            QueueChangeReason.QUEUE_CHANGE_REASON_UPCOMING_TRACK_VOTED,
            [removeOp('a')],
          ),
        ),
        isEmpty,
      );
    });

    test('a track that fails, playing or upcoming, is an error', () {
      final playing = notices(
        room(playing: entry('np', title: 'Teardrop')),
        ev(
          (e) => e.trackChanged = TrackChanged(
            previous: TrackEnding(
              entryId: 'np',
              reason: QueueChangeReason.QUEUE_CHANGE_REASON_TRACK_ERRORED,
            ),
          ),
        ),
      );
      final upcoming = notices(
        room(queue: [entry('a', title: 'Dreams')]),
        queueChanged(QueueChangeReason.QUEUE_CHANGE_REASON_TRACK_ERRORED, [
          removeOp('a'),
        ]),
      );
      expect(texts(playing), ["Couldn't play **Teardrop**"]);
      expect(texts(upcoming), ["Couldn't play **Dreams**"]);
      expect((upcoming.single as ToastNotice).kind, NoticeKind.error);
      expect((upcoming.single as ToastNotice).tag, 'failed:a');
    });
  });

  group('polls', () {
    final target = entry('a', title: 'Dreams', by: 'u_ali');

    Event started(Poll p) =>
        ev((e) => e.pollStarted = PollStarted(entryId: 'a', poll: p));

    test('a poll someone else starts offers me a vote', () {
      final t =
          notices(room(queue: [target]), started(poll(keep: ['u_ali']))).single
              as ToastNotice;
      expect(t.runs.join(), '**Sam** wants to skip **Dreams**');
      expect(t.kind, NoticeKind.vote);
      expect(t.vote?.id, 'a');
      expect(t.tag, pollTag('a'));
    });

    test(
      'no vote is offered when I already voted, it is locked, or I am banned',
      () {
        ToastNotice one(RoomState r, Poll p) =>
            notices(r, started(p)).single as ToastNotice;
        expect(one(room(queue: [target]), poll(keep: [me])).vote, isNull);
        expect(
          one(room(queue: [target.deepCopy()..locked = true]), poll()).vote,
          isNull,
        );
        expect(
          one(
            room(
              queue: [target],
              bans: [BanInfo(target: BanTarget(userId: me))],
            ),
            poll(),
          ).vote,
          isNull,
        );
        expect(one(room(queue: [target]), poll(endsAt: now - 1)).vote, isNull);
      },
    );

    test('my own poll is silent', () {
      expect(notices(room(queue: [target]), started(poll(by: me))), isEmpty);
    });

    test('my vote, from any device, retracts the offer', () {
      expect(
        texts(
          notices(
            room(queue: [target]),
            ev((e) => e.pollVote = PollVote(entryId: 'a', userId: me)),
          ),
        ),
        ['retract poll:a'],
      );
      expect(
        notices(
          room(queue: [target]),
          ev((e) => e.pollVote = PollVote(entryId: 'a', userId: 'u_ali')),
        ),
        isEmpty,
      );
    });

    test('the result retracts the offer and announces the outcome', () {
      Event ended(PollOutcome o, List<String> keep, List<String> skip) => ev(
        (e) => e.pollEnded = PollEnded(
          entryId: 'a',
          poll: poll(outcome: o, keep: keep, skip: skip),
        ),
      );
      final off = notices(
        room(queue: [target]),
        ended(PollOutcome.POLL_OUTCOME_VOTED_OFF, ['u_ali'], ['u_sam', me]),
      );
      expect(texts(off), ['retract poll:a', '**Dreams** was voted off']);
      expect((off[1] as ToastNotice).detail, '1–2');
      final tied = notices(
        room(queue: [target]),
        ended(PollOutcome.POLL_OUTCOME_TIED, ['u_ali'], ['u_sam']),
      );
      expect(texts(tied).last, '**Dreams** stays');
      expect((tied.last as ToastNotice).detail, 'Tied 1–1');
    });

    test('a cancelled poll retracts the offer', () {
      expect(
        texts(
          notices(
            room(queue: [target]),
            ev((e) => e.pollCancelled = PollCancelled(entryId: 'a')),
          ),
        ),
        ['retract poll:a'],
      );
    });
  });

  group('bans', () {
    test('a track ban names the track when it is known', () {
      final ns = notices(
        room(queue: [entry('a', title: 'Dreams')]),
        ev(
          (e) => e.banned = Banned(
            ban: BanInfo(
              target: BanTarget(
                track: TrackRef(source: 'local', id: 'a'),
              ),
              byUserId: 'u_sam',
            ),
          ),
        ),
      );
      expect(texts(ns), ['**Sam** banned **Dreams**']);
    });

    test('a ban on me is an error; an unknown track is "a track"', () {
      final mine =
          notices(
                room(),
                ev(
                  (e) => e.banned = Banned(
                    ban: BanInfo(
                      target: BanTarget(userId: me),
                      byUserId: 'u_sam',
                    ),
                  ),
                ),
              ).single
              as ToastNotice;
      expect(mine.runs.join(), '**Sam** banned you');
      expect(mine.kind, NoticeKind.error);
      expect(
        texts(
          notices(
            room(),
            ev(
              (e) => e.unbanned = Unbanned(
                target: BanTarget(
                  track: TrackRef(source: 'local', id: 'zz'),
                ),
                byUserId: 'u_ali',
              ),
            ),
          ),
        ),
        ['**Ali** unbanned a track'],
      );
    });

    test('an expired ban is silent', () {
      expect(
        notices(
          room(),
          ev((e) => e.unbanned = Unbanned(target: BanTarget(userId: 'u_ali'))),
        ),
        isEmpty,
      );
    });
  });

  group('status', () {
    test('transport, volume and stalls flash a glyph with the actor', () {
      expect(
        texts(
          notices(
            room(),
            ev(
              (e) => e.transportChanged = TransportChanged(
                paused: true,
                byUserId: 'u_sam',
              ),
            ),
          ),
        ),
        ['pause  u_sam'],
      );
      expect(
        texts(
          notices(
            room(),
            ev(
              (e) => e.volumeChanged = VolumeChanged(volume: 40, byUserId: me),
            ),
          ),
        ),
        ['volume 40 % u_me'],
      );
      expect(
        texts(
          notices(
            room(),
            ev(
              (e) => e.transportChanged = TransportChanged(
                paused: true,
                via: 'spotify',
              ),
            ),
          ),
        ),
        ['pause in Spotify'],
      );
      expect(
        texts(
          notices(
            room(),
            ev(
              (e) =>
                  e.volumeChanged = VolumeChanged(volume: 25, via: 'spotify'),
            ),
          ),
        ),
        ['volume 25 % in Spotify'],
      );
      expect(
        texts(
          notices(
            room(),
            ev((e) => e.stallChanged = StallChanged(stalled: true)),
          ),
        ),
        ['stall Buffering… null'],
      );
      expect(
        notices(
          room(),
          ev((e) => e.stallChanged = StallChanged(stalled: false)),
        ),
        isEmpty,
      );
    });
  });

  test('names: me, then members, then the event, then "Someone"', () {
    expect(ctx.nameOf(me), 'You');
    expect(ctx.nameOf('u_ali', 'Other'), 'Ali');
    expect(ctx.nameOf('u_x', 'Xan'), 'Xan');
    expect(ctx.nameOf('u_x'), 'Someone');
    expect(ctx.nameOf(''), 'Someone');
  });

  group('presence', () {
    Event presence(
      String id,
      bool online, {
      String name = '',
      String avatar = '',
    }) => ev(
      (e) => e.presenceChanged = PresenceChanged(
        user: PresentUser(userId: id, name: name, avatar: avatar),
        online: online,
      ),
    );
    RoomState withPresent(List<String> ids) => RoomState(
      roomId: 'main',
      epoch: 'e1',
      present: {for (final id in ids) id: PresentUser(userId: id)},
    );

    test('arrivals and departures name the user and carry the avatar', () {
      final on = notices(
        withPresent([]),
        presence('u_kim', true, name: 'Kim', avatar: 'star:kim'),
      );
      expect(texts(on), ['**Kim** connected']);
      final t = on.single as ToastNotice;
      expect(t.actorAvatar, 'star:kim');
      expect(t.tag, presenceTag('u_kim', online: true));

      final off = notices(withPresent(['u_ali']), presence('u_ali', false));
      expect(texts(off), ['**Ali** disconnected']);
      expect((off.single as ToastNotice).tag, isNot(t.tag));
    });

    test('profile updates and my own presence are silent', () {
      expect(notices(withPresent(['u_ali']), presence('u_ali', true)), isEmpty);
      expect(notices(withPresent([]), presence(me, true)), isEmpty);
      expect(notices(withPresent([]), presence('u_kim', false)), isEmpty);
    });
  });

  group('new music', () {
    List<String> said(MusicAdded m) =>
        texts(notices(room(), ev((e) => e.musicAdded = m)));

    test('names the album, else the artist, else just the count', () {
      final album =
          notices(
                room(),
                ev(
                  (e) => e.musicAdded = MusicAdded(
                    tracks: 12,
                    album: 'Parklife',
                    artist: 'Blur',
                  ),
                ),
              ).single
              as ToastNotice;
      expect(album.runs.join(), 'New music: **12 tracks** from **Parklife**');
      expect(album.detail, 'Blur');
      expect(album.actorId, isNull);
      expect(said(MusicAdded(tracks: 3, artist: 'Blur')), [
        'New music: **3 tracks** by **Blur**',
      ]);
      expect(said(MusicAdded(tracks: 1)), ['New music: **1 track**']);
    });
  });

  group('names from the event', () {
    test('every actor-bearing event falls back to its own name', () {
      const stranger = 'u_gone';
      final skip = notices(
        room(queue: [entry('a', title: 'Dreams')]),
        ev(
          (e) => e.queueChanged = QueueChanged(
            reason:
                QueueChangeReason.QUEUE_CHANGE_REASON_UPCOMING_TRACK_SKIPPED,
            byUserId: stranger,
            byName: 'Gone',
            ops: [QueueOp(remove: QueueRemove(entryId: 'a'))],
          ),
        ),
      );
      expect(texts(skip), ['**Gone** skipped **Dreams**']);

      final started = notices(
        room(queue: [entry('a', title: 'Dreams')]),
        ev(
          (e) => e.pollStarted = PollStarted(
            entryId: 'a',
            poll: poll(by: stranger)..startedByName = 'Gone',
          ),
        ),
      );
      expect(texts(started).single, startsWith('**Gone** wants to skip'));

      final banned = notices(
        room(),
        ev(
          (e) => e.banned = Banned(
            ban: BanInfo(
              target: BanTarget(userId: 'u_ali'),
              byUserId: stranger,
              byName: 'Gone',
            ),
          ),
        ),
      );
      expect(texts(banned), ['**Gone** banned **Ali**']);

      final unbanned = notices(
        room(),
        ev(
          (e) => e.unbanned = Unbanned(
            target: BanTarget(userId: 'u_ali'),
            byUserId: stranger,
            byName: 'Gone',
          ),
        ),
      );
      expect(texts(unbanned), ['**Gone** unbanned **Ali**']);

      final paused =
          notices(
                room(),
                ev(
                  (e) => e.transportChanged = TransportChanged(
                    paused: true,
                    byUserId: stranger,
                    byName: 'Gone',
                  ),
                ),
              ).single
              as StatusNotice;
      expect(paused.actorName, 'Gone');
      final volume =
          notices(
                room(),
                ev(
                  (e) => e.volumeChanged = VolumeChanged(
                    volume: 40,
                    byUserId: stranger,
                    byName: 'Gone',
                  ),
                ),
              ).single
              as StatusNotice;
      expect(volume.actorName, 'Gone');
    });
  });

  group('topics', () {
    ToastNotice toast(RoomState before, Event e) =>
        notices(before, e).whereType<ToastNotice>().single;

    final dreams = entry('a', title: 'Dreams', by: 'u_ali');
    Event requested(QueueEntry e) => queueChanged(
      QueueChangeReason.QUEUE_CHANGE_REASON_TRACK_REQUESTED,
      [insertOp(0, e)],
    );

    test('each kind of toast belongs to its legacy checklist topic', () {
      expect(toast(room(), requested(dreams)).topic, NoticeTopic.request);
      expect(
        toast(
          room(queue: [dreams]),
          queueChanged(
            QueueChangeReason.QUEUE_CHANGE_REASON_DEDICATION_CLEARED,
            [QueueOp(update: QueueUpdate(entry: dreams))],
            by: 'u_sam',
          ),
        ).topic,
        NoticeTopic.request,
      );
      expect(
        toast(
          room(queue: [dreams]),
          queueChanged(
            QueueChangeReason.QUEUE_CHANGE_REASON_UPCOMING_TRACK_SKIPPED,
            [removeOp('a')],
            by: 'u_sam',
          ),
        ).topic,
        NoticeTopic.skip,
      );
      expect(
        toast(
          room(playing: dreams),
          ev(
            (e) => e.trackChanged = TrackChanged(
              previous: TrackEnding(
                entryId: 'a',
                reason: QueueChangeReason.QUEUE_CHANGE_REASON_TRACK_SKIPPED,
                byUserId: 'u_sam',
              ),
            ),
          ),
        ).topic,
        NoticeTopic.skip,
      );
      expect(
        toast(
          room(playing: dreams),
          ev((e) => e.pollStarted = PollStarted(entryId: 'a', poll: poll())),
        ).topic,
        NoticeTopic.vote,
      );
      expect(
        toast(
          room(playing: dreams),
          ev(
            (e) => e.pollEnded = PollEnded(
              entryId: 'a',
              poll: poll(outcome: PollOutcome.POLL_OUTCOME_VOTED_OFF),
            ),
          ),
        ).topic,
        NoticeTopic.vote,
      );
      expect(
        toast(room(), ev((e) => e.musicAdded = MusicAdded(tracks: 2))).topic,
        NoticeTopic.newMusic,
      );
      expect(
        toast(
          room(),
          ev(
            (e) => e.presenceChanged = PresenceChanged(
              user: PresentUser(userId: 'u_kim'),
              online: true,
            ),
          ),
        ).topic,
        NoticeTopic.presence,
      );
    });

    test('dedications to me, failures and bans have no topic', () {
      final forMe = entry('b', title: 'Dreams', by: 'u_ali')
        ..dedication = 'hi'
        ..dedicatedToUserId = me;
      expect(toast(room(), requested(forMe)).topic, isNull);
      expect(
        toast(
          room(queue: [dreams]),
          queueChanged(QueueChangeReason.QUEUE_CHANGE_REASON_TRACK_ERRORED, [
            removeOp('a'),
          ]),
        ).topic,
        isNull,
      );
      expect(
        toast(
          room(),
          ev(
            (e) => e.banned = Banned(
              ban: BanInfo(
                target: BanTarget(userId: 'u_ali'),
                byUserId: 'u_sam',
              ),
            ),
          ),
        ).topic,
        isNull,
      );
    });

    test('a muted topic is hidden unless it is an error or offers a vote', () {
      const muted = {NoticeTopic.vote, NoticeTopic.presence};
      expect(toastAllowed(const ToastNotice([]), muted), isTrue);
      expect(
        toastAllowed(const ToastNotice([], topic: NoticeTopic.request), muted),
        isTrue,
      );
      expect(
        toastAllowed(const ToastNotice([], topic: NoticeTopic.presence), muted),
        isFalse,
      );
      expect(
        toastAllowed(
          const ToastNotice([], topic: NoticeTopic.vote, kind: NoticeKind.vote),
          muted,
        ),
        isFalse,
      );
      expect(
        toastAllowed(
          ToastNotice([], topic: NoticeTopic.vote, vote: dreams),
          muted,
        ),
        isTrue,
      );
      expect(
        toastAllowed(
          const ToastNotice(
            [],
            topic: NoticeTopic.presence,
            kind: NoticeKind.error,
          ),
          muted,
        ),
        isTrue,
      );
    });
  });

  test('a ban names its target from the event when nobody knows them', () {
    final banned = notices(
      room(),
      ev(
        (e) => e.banned = Banned(
          ban: BanInfo(
            target: BanTarget(userId: 'u_gone'),
            targetName: 'Gone',
            byUserId: 'u_sam',
          ),
        ),
      ),
    );
    expect(texts(banned), ['**Sam** banned **Gone**']);
    final unbanned = notices(
      room(),
      ev(
        (e) => e.unbanned = Unbanned(
          target: BanTarget(userId: 'u_gone'),
          targetName: 'Gone',
          byUserId: 'u_sam',
        ),
      ),
    );
    expect(texts(unbanned), ['**Sam** unbanned **Gone**']);
    final self = notices(
      room(),
      ev(
        (e) => e.banned = Banned(
          ban: BanInfo(
            target: BanTarget(userId: me),
            targetName: 'Me',
            byUserId: 'u_sam',
          ),
        ),
      ),
    );
    expect(texts(self), ['**Sam** banned you']);
  });
}
