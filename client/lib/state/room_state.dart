import 'dart:math';

import 'package:fixnum/fixnum.dart';

import '../protocol/protocol.dart';

class ResyncRequired implements Exception {
  ResyncRequired(this.reason);

  final String reason;

  @override
  String toString() => 'ResyncRequired: $reason';
}

/// Where the stream was in [entry] at [atStreamPosMs]; null [entry] means idle.
class ProgressPoint {
  const ProgressPoint({
    required this.entry,
    required this.atStreamPosMs,
    this.elapsedMs = 0,
    this.running = true,
    this.atUnixMs = 0,
  });

  final QueueEntry? entry;
  final int atStreamPosMs;
  final int elapsedMs;
  final bool running;

  /// Server time when the stream was at [atStreamPosMs]; 0 if unknown.
  final int atUnixMs;
}

enum Ending { played, skipped, votedOff, banned, failed }

class PlayedEntry {
  const PlayedEntry(
    this.entry, {
    this.elapsedMs,
    this.ending = Ending.played,
    this.byUserId = '',
    this.byName = '',
  });

  final QueueEntry entry;
  final int? elapsedMs;
  final Ending ending;
  final String byUserId, byName;
}

const playedLimit = 2;

const timelineHistoryMs = 60000;

class RoomState {
  RoomState({
    required this.roomId,
    this.epoch = '',
    Int64? seq,
    this.nowPlaying,
    this.nowPlayingStartsAtStreamPosMs,
    List<QueueEntry> queue = const [],
    this.paused = false,
    this.pausedBy,
    this.pausedByName,
    this.volume,
    this.stalled = false,
    this.held = '',
    this.noAudioStream = false,
    this.outputLatencyMs = 0,
    List<BanInfo> bans = const [],
    Map<String, PermissionWindow> policy = const {},
    List<ProgressPoint> timeline = const [],
    this.progress,
    List<PlayedEntry> played = const [],
    this.myRating,
    this.theme,
    Map<String, PresentUser> present = const {},
  }) : seq = seq ?? Int64.ZERO,
       present = Map.unmodifiable(present),
       queue = List.unmodifiable(queue),
       timeline = List.unmodifiable(timeline),
       played = List.unmodifiable(played),
       bans = List.unmodifiable(bans),
       policy = Map.unmodifiable(policy);

  final String roomId;
  final String epoch;
  final Int64 seq;
  final QueueEntry? nowPlaying;
  final Int64? nowPlayingStartsAtStreamPosMs;
  final List<QueueEntry> queue;
  final bool paused;

  /// Who paused the room, when that pause was seen live; a snapshot clears it.
  final String? pausedBy;
  final String? pausedByName;
  final int? volume;
  final bool stalled;

  /// Why the next track is waiting for its player, or empty.
  final String held;
  final bool noAudioStream;

  /// How far the room's speakers run behind the stream, or 0.
  final int outputLatencyMs;
  final List<BanInfo> bans;

  /// The user's quota windows by permission name; empty until the server sends them.
  final Map<String, PermissionWindow> policy;

  /// Whether the quota window allows [permission] now, or [fallback] when the server sent none for it.
  bool allows(String permission, {required bool fallback}) {
    final w = policy[permission];
    if (w == null) return fallback;
    return w.allowed && (!w.limited || w.remaining > 0);
  }

  /// What the room stream carried, by stream position, for listeners who hear it late.
  final List<ProgressPoint> timeline;

  /// The room's latest progress report for its playing entry, on the stream or off it.
  final ProgressPoint? progress;

  /// The last tracks to leave the playing slot, oldest first.
  final List<PlayedEntry> played;

  final int? myRating;
  final ResolvedTheme? theme;

  /// Users connected to the room, or within their reconnect grace, by id.
  final Map<String, PresentUser> present;

  bool get hasSnapshot => epoch.isNotEmpty;

  RoomState withMyRating(int? stars) => _with(myRating: () => stars);

  RoomState _with({
    Int64? seq,
    List<QueueEntry>? queue,
    QueueEntry? Function()? nowPlaying,
    Int64? Function()? startsAt,
    bool? paused,
    String? Function()? pausedBy,
    String? Function()? pausedByName,
    int? volume,
    bool? stalled,
    String? held,
    List<BanInfo>? bans,
    Map<String, PermissionWindow>? policy,
    List<ProgressPoint>? timeline,
    ProgressPoint? Function()? progress,
    List<PlayedEntry>? played,
    int? Function()? myRating,
    ResolvedTheme? theme,
    Map<String, PresentUser>? present,
  }) => RoomState(
    roomId: roomId,
    epoch: epoch,
    seq: seq ?? this.seq,
    nowPlaying: nowPlaying != null ? nowPlaying() : this.nowPlaying,
    nowPlayingStartsAtStreamPosMs: startsAt != null
        ? startsAt()
        : nowPlayingStartsAtStreamPosMs,
    queue: queue ?? this.queue,
    paused: paused ?? this.paused,
    pausedBy: pausedBy != null ? pausedBy() : this.pausedBy,
    pausedByName: pausedByName != null ? pausedByName() : this.pausedByName,
    volume: volume ?? this.volume,
    stalled: stalled ?? this.stalled,
    held: held ?? this.held,
    noAudioStream: noAudioStream,
    outputLatencyMs: outputLatencyMs,
    bans: bans ?? this.bans,
    policy: policy ?? this.policy,
    timeline: timeline ?? this.timeline,
    progress: progress != null ? progress() : this.progress,
    played: played ?? this.played,
    myRating: myRating != null ? myRating() : this.myRating,
    theme: theme ?? this.theme,
    present: present ?? this.present,
  );
}

/// How far into [RoomState.nowPlaying] the room stream was at server time [atUnixMs].
int? elapsedAt(RoomState state, int atUnixMs) {
  final now = state.nowPlaying;
  final p = _currentProgress(state);
  if (now == null || p == null) return null;
  final run = p.running ? max(atUnixMs - p.atUnixMs, 0) : 0;
  final elapsed = p.elapsedMs + run;
  final duration = now.track.durationMs;
  return duration > 0 ? min(elapsed, duration) : elapsed;
}

bool progressRunning(RoomState state) {
  final now = state.nowPlaying;
  if (now == null || state.paused || state.stalled) return false;
  return _currentProgress(state)?.running ?? false;
}

/// Whether a track is playing that listeners to the room stream can't hear.
bool playingOffStream(RoomState state) =>
    state.nowPlayingStartsAtStreamPosMs == null && progressRunning(state);

ProgressPoint? _currentProgress(RoomState state) {
  final p = state.progress;
  final now = state.nowPlaying;
  return p != null && now != null && p.entry?.id == now.id && p.atUnixMs > 0
      ? p
      : null;
}

ProgressPoint _progressPoint(QueueEntry? entry, Progress g) => ProgressPoint(
  entry: entry,
  atStreamPosMs: g.atStreamPosMs.toInt(),
  elapsedMs: g.elapsedMs,
  running: g.running,
  atUnixMs: g.atUnixMs.toInt(),
);

List<PlayedEntry> _retire(RoomState state, TrackChanged t) {
  final old = state.nowPlaying;
  if (old == null || !t.hasPrevious() || t.previous.entryId != old.id) {
    return state.played;
  }
  return _retired(state.played, old, t.previous);
}

List<PlayedEntry> _retired(
  List<PlayedEntry> history,
  QueueEntry old,
  TrackEnding p,
) {
  final ending = switch (p.reason) {
    QueueChangeReason.QUEUE_CHANGE_REASON_TRACK_SKIPPED => Ending.skipped,
    QueueChangeReason.QUEUE_CHANGE_REASON_TRACK_VOTED => Ending.votedOff,
    QueueChangeReason.QUEUE_CHANGE_REASON_TRACK_BANNED => Ending.banned,
    QueueChangeReason.QUEUE_CHANGE_REASON_TRACK_ERRORED => Ending.failed,
    _ => Ending.played,
  };
  final played = [
    ...history.where((e) => e.entry.id != old.id),
    PlayedEntry(
      old,
      elapsedMs: p.hasElapsedMs() ? p.elapsedMs : null,
      ending: ending,
      byUserId: p.byUserId,
      byName: p.byName,
    ),
  ];
  return played.sublist(max(played.length - playedLimit, 0));
}

List<ProgressPoint> _appendPoint(
  List<ProgressPoint> timeline,
  ProgressPoint p,
) {
  final kept = [
    for (final q in timeline)
      if (q.atStreamPosMs < p.atStreamPosMs ||
          q.atStreamPosMs == p.atStreamPosMs && q.entry?.id != p.entry?.id)
        q,
  ];
  final cutoff = p.atStreamPosMs - timelineHistoryMs;
  final first = kept.lastIndexWhere((q) => q.atStreamPosMs <= cutoff);
  return [...kept.skip(max(first, 0)), p];
}

List<ProgressPoint> _seedTimeline(RoomState old, Snapshot s) {
  if (!s.hasNowPlaying()) {
    final last = old.timeline.lastOrNull?.entry;
    if (old.epoch == s.epoch &&
        last != null &&
        s.idle.hasEnding() &&
        last.id == s.idle.ending.entryId) {
      final idle = s.idle;
      final entry = idle.hasEntry() ? idle.entry : last;
      var timeline = _withEntries(old.timeline, {entry.id: entry});
      if (idle.hasProgress()) {
        timeline = _appendPoint(timeline, _progressPoint(entry, idle.progress));
      }
      return _appendPoint(
        timeline,
        ProgressPoint(entry: null, atStreamPosMs: idle.atStreamPosMs.toInt()),
      );
    }
    final known =
        old.epoch == s.epoch && old.timeline.lastOrNull?.entry == null;
    return known && old.timeline.isNotEmpty
        ? old.timeline
        : const [ProgressPoint(entry: null, atStreamPosMs: 0)];
  }
  if (!s.hasNowPlayingStartsAtStreamPosMs()) return const [];
  final start = s.nowPlayingStartsAtStreamPosMs.toInt();
  var timeline = old.epoch == s.epoch ? old.timeline : const <ProgressPoint>[];
  final known = timeline.any((p) => p.entry?.id == s.nowPlaying.id);
  if (!known) {
    timeline = _appendPoint(
      timeline,
      ProgressPoint(entry: s.nowPlaying, atStreamPosMs: start),
    );
  }
  if (s.hasNowPlayingProgress()) {
    timeline = _appendPoint(
      timeline,
      _progressPoint(s.nowPlaying, s.nowPlayingProgress),
    );
  }
  return timeline;
}

List<PlayedEntry> _snapshotPlayed(RoomState old, Snapshot s, Set<String> live) {
  if (old.epoch != s.epoch) return const [];
  final kept = [...old.played.where((p) => !live.contains(p.entry.id))];
  final gone = old.nowPlaying;
  final idle = s.idle;
  if (gone == null || !idle.hasEnding() || gone.id != idle.ending.entryId) {
    return kept;
  }
  return _retired(kept, idle.hasEntry() ? idle.entry : gone, idle.ending);
}

/// Events at or below the current seq are ignored.
RoomState applyEvent(RoomState state, Event event) {
  if (event.roomId != state.roomId) {
    throw ResyncRequired('event for room ${event.roomId}');
  }
  if (requiresResync(event)) throw ResyncRequired('unknown event variant');
  event.freeze();

  if (event.whichBody() == Event_Body.policyWindow) {
    if (!state.hasSnapshot) return state;
    return state._with(
      policy: {for (final w in event.policyWindow.windows) w.permission: w},
    );
  }

  if (event.whichBody()
      case Event_Body.memberChanged ||
          Event_Body.roomEventsChanged ||
          Event_Body.musicAdded ||
          Event_Body.tagsChanged) {
    return state;
  }

  if (event.whichBody() == Event_Body.myRating) {
    final r = event.myRating;
    if (state.nowPlaying?.id != r.entryId) return state;
    return state.withMyRating(r.hasStars() ? r.stars : null);
  }

  if (event.whichBody() == Event_Body.progressChanged) {
    if (!state.hasSnapshot) return state;
    final c = event.progressChanged;
    final at = c.progress.atStreamPosMs.toInt();
    final i = state.timeline.lastIndexWhere((p) => p.entry?.id == c.entryId);
    final onTimeline = i >= 0 && at >= state.timeline.last.atStreamPosMs;
    final now = state.nowPlaying;
    final current = now != null && now.id == c.entryId && (onTimeline || i < 0);
    if (!onTimeline && !current) return state;
    return state._with(
      timeline: onTimeline
          ? _appendPoint(
              state.timeline,
              _progressPoint(state.timeline[i].entry, c.progress),
            )
          : null,
      progress: current ? () => _progressPoint(now, c.progress) : null,
    );
  }

  if (event.whichBody() == Event_Body.snapshot) {
    final s = event.snapshot;
    final np = s.hasNowPlaying() ? s.nowPlaying : null;
    final live = {?np?.id, for (final e in s.queue) e.id};
    return RoomState(
      roomId: state.roomId,
      epoch: s.epoch,
      seq: event.seq,
      nowPlaying: s.hasNowPlaying() ? s.nowPlaying : null,
      nowPlayingStartsAtStreamPosMs:
          s.hasNowPlaying() && s.hasNowPlayingStartsAtStreamPosMs()
          ? s.nowPlayingStartsAtStreamPosMs
          : null,
      queue: s.queue,
      paused: s.paused,
      volume: s.hasVolume() ? s.volume : null,
      stalled: s.stalled,
      held: s.held,
      noAudioStream: s.noAudioStream,
      outputLatencyMs: s.outputLatencyMs,
      bans: s.bans,
      policy: state.policy,
      timeline: _seedTimeline(state, s),
      progress: np != null && s.hasNowPlayingProgress()
          ? _progressPoint(np, s.nowPlayingProgress)
          : null,
      played: _snapshotPlayed(state, s, live),
      myRating: np != null && s.hasNowPlayingMyRating()
          ? s.nowPlayingMyRating
          : null,
      theme: s.hasTheme() ? s.theme : null,
      present: {for (final p in s.present) p.userId: p},
    );
  }

  if (!state.hasSnapshot) throw ResyncRequired('event before snapshot');
  if (event.seq <= state.seq) return state;
  if (event.seq != state.seq + 1) {
    throw ResyncRequired('gap: have ${state.seq}, got ${event.seq}');
  }

  switch (event.whichBody()) {
    case Event_Body.trackChanged:
      final t = event.trackChanged;
      final entry = t.hasEntry() ? t.entry : null;
      final at = t.hasStartsAtStreamPosMs() ? t.startsAtStreamPosMs : null;
      return state._with(
        seq: event.seq,
        nowPlaying: () => entry,
        played: _retire(state, t),
        myRating: () => entry != null && t.hasMyRating() ? t.myRating : null,
        startsAt: () => entry != null ? at : null,
        progress: () => entry != null && state.progress?.entry?.id == entry.id
            ? state.progress
            : null,
        timeline: at == null
            ? const []
            : _appendPoint(
                state.timeline,
                ProgressPoint(entry: entry, atStreamPosMs: at.toInt()),
              ),
      );
    case Event_Body.queueChanged:
      final ops = event.queueChanged.ops;
      final nowId = state.nowPlaying?.id;
      bool updatesNow(QueueOp op) =>
          op.whichOp() == QueueOp_Op.update && op.update.entry.id == nowId;
      final now = ops.where(updatesNow).lastOrNull;
      return state._with(
        seq: event.seq,
        queue: applyQueueOps(state.queue, [
          for (final op in ops)
            if (!updatesNow(op)) op,
        ]),
        nowPlaying: now == null ? null : () => now.update.entry,
        timeline: _updateTimeline(state.timeline, ops),
      );
    case Event_Body.pollStarted:
      final p = event.pollStarted;
      return _withPoll(state, event.seq, p.entryId, (_) => p.poll);
    case Event_Body.pollVote:
      final v = event.pollVote;
      return _withPoll(state, event.seq, v.entryId, (poll) {
        if (poll == null) throw ResyncRequired('vote without a poll');
        return poll.rebuild((b) {
          if (v.choice == VoteChoice.VOTE_CHOICE_KEEP) {
            b.keepUserIds.add(v.userId);
          } else {
            b.skipUserIds.add(v.userId);
          }
        });
      });
    case Event_Body.pollEnded:
      final p = event.pollEnded;
      return _withPoll(state, event.seq, p.entryId, (_) => p.poll);
    case Event_Body.pollCancelled:
      return _withPoll(
        state,
        event.seq,
        event.pollCancelled.entryId,
        (_) => null,
      );
    case Event_Body.transportChanged:
      final t = event.transportChanged;
      return state._with(
        seq: event.seq,
        paused: t.paused,
        pausedBy: () => t.paused && t.byUserId.isNotEmpty ? t.byUserId : null,
        pausedByName: () =>
            t.paused && t.byUserId.isNotEmpty && t.byName.isNotEmpty
            ? t.byName
            : null,
      );
    case Event_Body.volumeChanged:
      return state._with(seq: event.seq, volume: event.volumeChanged.volume);
    case Event_Body.themeChanged:
      return state._with(seq: event.seq, theme: event.themeChanged.theme);
    case Event_Body.presenceChanged:
      final p = event.presenceChanged;
      final present = {...state.present};
      if (p.online) {
        present[p.user.userId] = p.user;
      } else {
        present.remove(p.user.userId);
      }
      return state._with(seq: event.seq, present: present);
    case Event_Body.stallChanged:
      return state._with(seq: event.seq, stalled: event.stallChanged.stalled);
    case Event_Body.heldChanged:
      return state._with(seq: event.seq, held: event.heldChanged.reason);
    case Event_Body.banned:
      final ban = event.banned.ban;
      return state._with(
        seq: event.seq,
        bans: [
          ...state.bans.where((b) => !sameBanTarget(b.target, ban.target)),
          ban,
        ],
      );
    case Event_Body.unbanned:
      final target = event.unbanned.target;
      return state._with(
        seq: event.seq,
        bans: [...state.bans.where((b) => !sameBanTarget(b.target, target))],
      );
    default:
      throw ResyncRequired('unexpected ${event.whichBody()}');
  }
}

bool sameBanTarget(BanTarget a, BanTarget b) => switch (a.whichTarget()) {
  BanTarget_Target.userId =>
    b.whichTarget() == BanTarget_Target.userId && a.userId == b.userId,
  BanTarget_Target.track =>
    b.whichTarget() == BanTarget_Target.track &&
        a.track.source == b.track.source &&
        a.track.id == b.track.id,
  BanTarget_Target.notSet => false,
};

RoomState _withPoll(
  RoomState state,
  Int64 seq,
  String entryId,
  Poll? Function(Poll? current) update,
) {
  QueueEntry patch(QueueEntry e) {
    final poll = update(e.hasPoll() ? e.poll : null);
    return e.rebuild((b) => poll == null ? b.clearPoll() : b.poll = poll);
  }

  final now = state.nowPlaying;
  if (now != null && now.id == entryId) {
    return state._with(seq: seq, nowPlaying: () => patch(now));
  }
  final i = state.queue.indexWhere((e) => e.id == entryId);
  if (i < 0) return state._with(seq: seq);
  final queue = List.of(state.queue);
  queue[i] = patch(queue[i]);
  return state._with(seq: seq, queue: queue);
}

List<ProgressPoint> _updateTimeline(
  List<ProgressPoint> timeline,
  List<QueueOp> ops,
) {
  return _withEntries(timeline, {
    for (final op in ops)
      if (op.whichOp() == QueueOp_Op.update)
        op.update.entry.id: op.update.entry,
  });
}

List<ProgressPoint> _withEntries(
  List<ProgressPoint> timeline,
  Map<String, QueueEntry> updated,
) {
  if (!timeline.any((p) => updated.containsKey(p.entry?.id))) return timeline;
  return [
    for (final p in timeline)
      if (updated[p.entry?.id] case final e?)
        ProgressPoint(
          entry: e,
          atStreamPosMs: p.atStreamPosMs,
          elapsedMs: p.elapsedMs,
          running: p.running,
          atUnixMs: p.atUnixMs,
        )
      else
        p,
  ];
}

List<QueueEntry> applyQueueOps(List<QueueEntry> queue, List<QueueOp> ops) {
  final out = List.of(queue);
  int indexOf(String id) {
    final i = out.indexWhere((e) => e.id == id);
    if (i < 0) throw ResyncRequired('unknown entry $id');
    return i;
  }

  for (final op in ops) {
    switch (op.whichOp()) {
      case QueueOp_Op.insert:
        final index = op.insert.index;
        if (index > out.length) throw ResyncRequired('insert at $index');
        if (out.any((e) => e.id == op.insert.entry.id)) {
          throw ResyncRequired('duplicate entry ${op.insert.entry.id}');
        }
        out.insert(index, op.insert.entry);
      case QueueOp_Op.remove:
        out.removeAt(indexOf(op.remove.entryId));
      case QueueOp_Op.move:
        final entry = out.removeAt(indexOf(op.move.entryId));
        final to = op.move.toIndex;
        if (to > out.length) throw ResyncRequired('move to $to');
        out.insert(to, entry);
      case QueueOp_Op.update:
        out[indexOf(op.update.entry.id)] = op.update.entry;
      case QueueOp_Op.notSet:
        throw ResyncRequired('unknown queue op');
    }
  }
  return out;
}
