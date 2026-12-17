import 'dart:math';

import '../../protocol/protocol.dart';
import '../../state/room_state.dart';

class Heard {
  const Heard(this.entry, {this.elapsedMs});

  final QueueEntry? entry;

  /// Null when the position of the stream being heard is unknown.
  final int? elapsedMs;

  int get durationMs => entry?.track.durationMs ?? 0;
}

/// What a listener at [heardPosMs] on the room stream is hearing.
Heard heardAt(RoomState state, int? heardPosMs) {
  final timeline = state.timeline;
  if (heardPosMs == null || timeline.isEmpty) return Heard(state.nowPlaying);
  var i = timeline.lastIndexWhere((p) => p.atStreamPosMs <= heardPosMs);
  if (i < 0) return _at(state, timeline.first, timeline.first.atStreamPosMs);
  if (timeline[i].entry == null) {
    final playing = timeline.lastIndexWhere((p) => p.entry != null, i);
    if (playing < 0) return const Heard(null);
    final h = _at(state, timeline[playing], heardPosMs);
    if (h.durationMs == 0 || h.elapsedMs! >= h.durationMs) {
      return const Heard(null);
    }
    return h;
  }
  return _at(state, timeline[i], heardPosMs);
}

Heard _at(RoomState state, ProgressPoint p, int heardPosMs) {
  final now = state.nowPlaying;
  final entry = now != null && now.id == p.entry!.id ? now : p.entry!;
  var elapsed = p.elapsedMs + (p.running ? heardPosMs - p.atStreamPosMs : 0);
  final duration = entry.track.durationMs;
  elapsed = max(elapsed, 0);
  if (duration > 0) elapsed = min(elapsed, duration);
  return Heard(entry, elapsedMs: elapsed);
}
