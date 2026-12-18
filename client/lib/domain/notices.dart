import '../protocol/protocol.dart';
import '../state/room_state.dart';

class TextRun {
  const TextRun(this.text, {this.strong = false});

  final String text;
  final bool strong;

  @override
  bool operator ==(Object other) =>
      other is TextRun && other.text == text && other.strong == strong;

  @override
  int get hashCode => Object.hash(text, strong);

  @override
  String toString() => strong ? '**$text**' : text;
}

String plainText(List<TextRun> runs) => runs.map((r) => r.text).join();

enum NoticeKind { info, error, vote }

enum NoticeTopic { request, vote, skip, newMusic, presence }

enum StatusGlyph { play, pause, volume, stall }

sealed class Notice {
  const Notice();
}

class ToastNotice extends Notice {
  const ToastNotice(
    this.runs, {
    this.kind = NoticeKind.info,
    this.detail,
    this.actorId,
    this.actorName,
    this.actorAvatar,
    this.vote,
    this.tag,
    this.topic,
  });

  final List<TextRun> runs;
  final NoticeKind kind;
  final String? detail;
  final String? actorId;
  final String? actorName;
  final String? actorAvatar;

  /// The entry whose running poll this toast offers a vote on.
  final QueueEntry? vote;

  final String? tag;

  final NoticeTopic? topic;

  @override
  String toString() => 'Toast(${runs.join()}, $kind, $detail)';
}

class StatusNotice extends Notice {
  const StatusNotice(this.glyph, {this.label, this.actorId, this.actorName});

  final StatusGlyph glyph;
  final String? label;
  final String? actorId;
  final String? actorName;

  @override
  String toString() => 'Status($glyph, $label, $actorId)';
}

class RetractNotice extends Notice {
  const RetractNotice(this.tag);

  final String tag;

  @override
  String toString() => 'Retract($tag)';
}

bool toastAllowed(ToastNotice n, Set<NoticeTopic> muted) {
  final topic = n.topic;
  if (topic == null || n.kind == NoticeKind.error || n.vote != null) {
    return true;
  }
  return !muted.contains(topic);
}

String pollTag(String entryId) => 'poll:$entryId';

String dedicationTag(String entryId) => 'dedication:$entryId';

class NoticeContext {
  const NoticeContext({
    required this.self,
    required this.serverNowMs,
    this.names = const {},
  });

  final String? self;
  final int serverNowMs;

  final Map<String, String> names;

  String nameOf(String userId, [String fallback = '']) {
    if (userId.isEmpty) return 'Someone';
    if (userId == self) return 'You';
    final known = names[userId]?.trim() ?? '';
    if (known.isNotEmpty) return known;
    if (fallback.trim().isNotEmpty) return fallback.trim();
    return 'Someone';
  }
}

bool canJoinVote(QueueEntry e, RoomState state, NoticeContext ctx) {
  final self = ctx.self;
  if (self == null || e.locked || !e.hasPoll()) return false;
  final p = e.poll;
  if (p.outcome != PollOutcome.POLL_OUTCOME_UNSPECIFIED) return false;
  if (p.endsAtUnixMs.toInt() <= ctx.serverNowMs) return false;
  if (p.keepUserIds.contains(self) || p.skipUserIds.contains(self)) {
    return false;
  }
  return !bannedNow(state, self, ctx.serverNowMs);
}

bool bannedNow(RoomState state, String userId, int serverNowMs) =>
    activeBan(state, userId, serverNowMs) != null;

BanInfo? activeBan(RoomState state, String userId, int serverNowMs) {
  for (final b in state.bans) {
    if (b.target.whichTarget() != BanTarget_Target.userId) continue;
    if (b.target.userId != userId) continue;
    if (b.hasUntilUnixMs() && b.untilUnixMs.toInt() <= serverNowMs) continue;
    return b;
  }
  return null;
}

QueueEntry? _entry(RoomState s, String id) {
  if (s.nowPlaying?.id == id) return s.nowPlaying;
  for (final e in s.queue) {
    if (e.id == id) return e;
  }
  for (final p in s.played) {
    if (p.entry.id == id) return p.entry;
  }
  return null;
}

Track? _track(RoomState s, TrackRef ref) {
  for (final e in [
    ?s.nowPlaying,
    ...s.queue,
    ...s.played.map((p) => p.entry),
  ]) {
    final r = e.track.ref;
    if (r.source == ref.source && r.id == ref.id) return e.track;
  }
  return null;
}

TextRun _title(QueueEntry? e) => TextRun(
  e == null || e.track.title.isEmpty ? 'a track' : e.track.title,
  strong: e != null && e.track.title.isNotEmpty,
);

String _tally(Poll p) => '${p.keepUserIds.length}–${p.skipUserIds.length}';

List<Notice> noticesFor(RoomState before, Event event, NoticeContext ctx) {
  switch (event.whichBody()) {
    case Event_Body.queueChanged:
      return _queueNotices(before, event.queueChanged, ctx);
    case Event_Body.trackChanged:
      final t = event.trackChanged;
      if (!t.hasPrevious()) return const [];
      final p = t.previous;
      final old = _entry(before, p.entryId);
      return switch (p.reason) {
        QueueChangeReason.QUEUE_CHANGE_REASON_TRACK_SKIPPED => [
          ToastNotice(
            [
              TextRun(ctx.nameOf(p.byUserId, p.byName), strong: true),
              const TextRun(' skipped '),
              _title(old),
            ],
            actorId: p.byUserId,
            actorName: ctx.nameOf(p.byUserId, p.byName),
            topic: NoticeTopic.skip,
          ),
        ],
        QueueChangeReason.QUEUE_CHANGE_REASON_TRACK_ERRORED => [
          _failed(old, p.entryId),
        ],
        _ => const [],
      };
    case Event_Body.pollStarted:
      final p = event.pollStarted;
      final e = _entry(before, p.entryId);
      if (e == null || p.poll.startedByUserId == ctx.self) return const [];
      final started = e.deepCopy()..poll = p.poll;
      final starter = ctx.nameOf(p.poll.startedByUserId, p.poll.startedByName);
      final runs = [
        TextRun(starter, strong: true),
        const TextRun(' wants to skip '),
        _title(e),
      ];
      final offer = canJoinVote(started, before, ctx);
      return [
        ToastNotice(
          runs,
          kind: NoticeKind.vote,
          detail: offer ? 'Keep it or skip it?' : null,
          actorId: p.poll.startedByUserId,
          actorName: starter,
          vote: offer ? started : null,
          tag: pollTag(p.entryId),
          topic: NoticeTopic.vote,
        ),
      ];
    case Event_Body.pollVote:
      final v = event.pollVote;
      return v.userId == ctx.self
          ? [RetractNotice(pollTag(v.entryId))]
          : const [];
    case Event_Body.pollCancelled:
      return [RetractNotice(pollTag(event.pollCancelled.entryId))];
    case Event_Body.pollEnded:
      final p = event.pollEnded;
      final e = _entry(before, p.entryId);
      final tally = _tally(p.poll);
      final (verb, detail) = switch (p.poll.outcome) {
        PollOutcome.POLL_OUTCOME_VOTED_OFF => (' was voted off', tally),
        PollOutcome.POLL_OUTCOME_TIED => (' stays', 'Tied $tally'),
        _ => (' stays', tally),
      };
      return [
        RetractNotice(pollTag(p.entryId)),
        ToastNotice(
          [_title(e), TextRun(verb)],
          kind: NoticeKind.vote,
          detail: detail,
          tag: '${pollTag(p.entryId)}:end',
          topic: NoticeTopic.vote,
        ),
      ];
    case Event_Body.banned:
      final ban = event.banned.ban;
      return [
        _ban(
          before,
          ban.target,
          ban.targetName,
          ban.byUserId,
          ban.byName,
          true,
          ctx,
        ),
      ];
    case Event_Body.unbanned:
      final u = event.unbanned;
      if (u.byUserId.isEmpty) return const [];
      return [
        _ban(before, u.target, u.targetName, u.byUserId, u.byName, false, ctx),
      ];
    case Event_Body.transportChanged:
      final t = event.transportChanged;
      return [
        StatusNotice(
          t.paused ? StatusGlyph.pause : StatusGlyph.play,
          label: t.via.isEmpty ? null : _via(t.via),
          actorId: t.byUserId,
          actorName: _nonEmpty(t.byName),
        ),
      ];
    case Event_Body.volumeChanged:
      final v = event.volumeChanged;
      return [
        StatusNotice(
          StatusGlyph.volume,
          label: v.via.isEmpty
              ? '${v.volume} %'
              : '${v.volume} % ${_via(v.via)}',
          actorId: v.byUserId,
          actorName: _nonEmpty(v.byName),
        ),
      ];
    case Event_Body.presenceChanged:
      return _presence(before, event.presenceChanged, ctx);
    case Event_Body.musicAdded:
      return [_musicAdded(event.musicAdded)];
    case Event_Body.stallChanged:
      return event.stallChanged.stalled
          ? const [StatusNotice(StatusGlyph.stall, label: 'Buffering…')]
          : const [];
    default:
      return const [];
  }
}

ToastNotice _failed(QueueEntry? e, String entryId) => ToastNotice(
  [const TextRun("Couldn't play "), _title(e)],
  kind: NoticeKind.error,
  tag: 'failed:$entryId',
);

List<Notice> _queueNotices(
  RoomState before,
  QueueChanged q,
  NoticeContext ctx,
) {
  final removed = [
    for (final op in q.ops)
      if (op.whichOp() == QueueOp_Op.remove)
        (op.remove.entryId, _entry(before, op.remove.entryId)),
  ];
  switch (q.reason) {
    case QueueChangeReason.QUEUE_CHANGE_REASON_TRACK_ERRORED:
      return [for (final (id, e) in removed) _failed(e, id)];
    case QueueChangeReason.QUEUE_CHANGE_REASON_UPCOMING_TRACK_SKIPPED:
      final name = ctx.nameOf(q.byUserId, q.byName);
      return [
        for (final (_, e) in removed)
          ToastNotice(
            [
              TextRun(name, strong: true),
              const TextRun(' skipped '),
              _title(e),
            ],
            actorId: q.byUserId,
            actorName: name,
            topic: NoticeTopic.skip,
          ),
      ];
    case QueueChangeReason.QUEUE_CHANGE_REASON_DEDICATION_CLEARED:
      final name = ctx.nameOf(q.byUserId, q.byName);
      final cleared = [
        for (final op in q.ops)
          if (op.whichOp() == QueueOp_Op.update) op.update.entry,
      ];
      return [
        for (final e in cleared) RetractNotice(dedicationTag(e.id)),
        if (q.byUserId != ctx.self)
          for (final e in cleared)
            ToastNotice(
              [
                TextRun(name, strong: true),
                const TextRun(' removed the dedication on '),
                _title(e),
              ],
              actorId: q.byUserId,
              actorName: name,
              topic: NoticeTopic.request,
            ),
      ];
    default:
  }
  final byRequester = <String, List<QueueEntry>>{};
  for (final op in q.ops) {
    if (op.whichOp() != QueueOp_Op.insert) continue;
    final e = op.insert.entry;
    if (e.requestedByUserId.isEmpty || e.requestedByUserId == ctx.self) {
      continue;
    }
    (byRequester[e.requestedByUserId] ??= []).add(e);
  }
  return [
    for (final MapEntry(key: user, value: entries) in byRequester.entries)
      _request(user, entries, ctx),
  ];
}

ToastNotice _request(String user, List<QueueEntry> entries, NoticeContext ctx) {
  final first = entries.first;
  final name = ctx.nameOf(user, first.requestedByName);
  final forMe = ctx.self != null && first.dedicatedToUserId == ctx.self;
  final head = [
    TextRun(name, strong: true),
    TextRun(forMe ? ' dedicated ' : ' requested '),
  ];
  final tail = forMe ? const [TextRun(' to you')] : const <TextRun>[];
  final dedication = _dedicationLine(first, ctx);
  final topic = forMe ? null : NoticeTopic.request;
  if (entries.length == 1) {
    return ToastNotice(
      [...head, _title(first), ...tail],
      detail: dedication ?? _nonEmpty(first.track.artist),
      actorId: user,
      actorName: name,
      tag: dedication == null ? null : dedicationTag(first.id),
      topic: topic,
    );
  }
  final albums = {for (final e in entries) e.track.album};
  final album = albums.length == 1 ? _nonEmpty(albums.single) : null;
  return ToastNotice(
    [
      ...head,
      TextRun('${entries.length} tracks'),
      if (album != null) ...[
        const TextRun(' from '),
        TextRun(album, strong: true),
      ],
      ...tail,
    ],
    detail: dedication,
    tag: dedication == null ? null : dedicationTag(first.id),
    actorId: user,
    actorName: name,
    topic: topic,
  );
}

String? _nonEmpty(String s) => s.trim().isEmpty ? null : s.trim();

String? _dedicationLine(QueueEntry e, NoticeContext ctx) {
  final text = _nonEmpty(e.dedication);
  if (text == null) return null;
  final to = e.dedicatedToUserId;
  if (to.isEmpty || to == ctx.self) return '“$text”';
  return '“$text” — for ${ctx.nameOf(to, e.dedicatedToName)}';
}

ToastNotice _ban(
  RoomState before,
  BanTarget target,
  String targetName,
  String byUserId,
  String byName,
  bool banned,
  NoticeContext ctx,
) {
  final by = ctx.nameOf(byUserId, byName);
  final verb = banned ? ' banned ' : ' unbanned ';
  final TextRun what;
  var mine = false;
  switch (target.whichTarget()) {
    case BanTarget_Target.userId:
      mine = target.userId == ctx.self;
      what = TextRun(
        mine ? 'you' : ctx.nameOf(target.userId, targetName),
        strong: !mine,
      );
    case BanTarget_Target.track:
      final t = _track(before, target.track);
      what = t == null || t.title.isEmpty
          ? const TextRun('a track')
          : TextRun(t.title, strong: true);
    case BanTarget_Target.notSet:
      what = const TextRun('something');
  }
  return ToastNotice(
    [TextRun(by, strong: true), TextRun(verb), what],
    kind: mine && banned ? NoticeKind.error : NoticeKind.info,
    actorId: byUserId,
    actorName: by,
  );
}

List<Notice> _presence(RoomState before, PresenceChanged p, NoticeContext ctx) {
  final u = p.user;
  final id = u.userId;
  final was = before.present.containsKey(id);
  if (id.isEmpty || id == ctx.self || p.online == was) return const [];
  final name = ctx.nameOf(id, u.name);
  return [
    ToastNotice(
      [
        TextRun(name, strong: true),
        TextRun(p.online ? ' connected' : ' disconnected'),
      ],
      actorId: id,
      actorName: name,
      actorAvatar: _nonEmpty(u.avatar),
      tag: presenceTag(id, online: p.online),
      topic: NoticeTopic.presence,
    ),
  ];
}

String presenceTag(String userId, {required bool online}) =>
    'presence:$userId:${online ? 'on' : 'off'}';

ToastNotice _musicAdded(MusicAdded m) {
  final n = m.tracks;
  final count = TextRun(n == 1 ? '1 track' : '$n tracks', strong: true);
  final album = _nonEmpty(m.album);
  final artist = _nonEmpty(m.artist);
  return ToastNotice(
    [
      const TextRun('New music: '),
      count,
      if (album != null) ...[
        const TextRun(' from '),
        TextRun(album, strong: true),
      ] else if (artist != null) ...[
        const TextRun(' by '),
        TextRun(artist, strong: true),
      ],
    ],
    detail: album != null ? artist : null,
    tag: 'music-added',
    topic: NoticeTopic.newMusic,
  );
}

String _via(String via) => 'in ${via[0].toUpperCase()}${via.substring(1)}';
