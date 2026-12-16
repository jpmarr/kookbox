import 'package:fixnum/fixnum.dart';

import '../protocol/protocol.dart';

class ResyncRequired implements Exception {
  ResyncRequired(this.reason);

  final String reason;

  @override
  String toString() => 'ResyncRequired: $reason';
}

class RoomState {
  RoomState({
    required this.roomId,
    this.epoch = '',
    Int64? seq,
    this.nowPlaying,
    this.nowPlayingStartsAtStreamPosMs,
    List<QueueEntry> queue = const [],
  }) : seq = seq ?? Int64.ZERO,
       queue = List.unmodifiable(queue);

  final String roomId;
  final String epoch;
  final Int64 seq;
  final QueueEntry? nowPlaying;
  final Int64? nowPlayingStartsAtStreamPosMs;
  final List<QueueEntry> queue;

  bool get hasSnapshot => epoch.isNotEmpty;

  RoomState _with({
    Int64? seq,
    List<QueueEntry>? queue,
    QueueEntry? Function()? nowPlaying,
    Int64? Function()? startsAt,
  }) => RoomState(
    roomId: roomId,
    epoch: epoch,
    seq: seq ?? this.seq,
    nowPlaying: nowPlaying != null ? nowPlaying() : this.nowPlaying,
    nowPlayingStartsAtStreamPosMs: startsAt != null
        ? startsAt()
        : nowPlayingStartsAtStreamPosMs,
    queue: queue ?? this.queue,
  );
}

/// Events at or below the current seq are ignored.
RoomState applyEvent(RoomState state, Event event) {
  if (event.roomId != state.roomId) {
    throw ResyncRequired('event for room ${event.roomId}');
  }
  if (requiresResync(event)) throw ResyncRequired('unknown event variant');
  event.freeze();

  if (event.whichBody() == Event_Body.snapshot) {
    final s = event.snapshot;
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
      return state._with(
        seq: event.seq,
        nowPlaying: () => entry,
        startsAt: () => entry != null && t.hasStartsAtStreamPosMs()
            ? t.startsAtStreamPosMs
            : null,
      );
    case Event_Body.queueChanged:
      return state._with(
        seq: event.seq,
        queue: applyQueueOps(state.queue, event.queueChanged.ops),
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
    default:
      throw ResyncRequired('unexpected ${event.whichBody()}');
  }
}

/// Poll events for an entry that has already left are ignored.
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
