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

Heard heardAt(RoomState state, int? heardPosMs) {
  final timeline = state.timeline;
  if (heardPosMs == null || timeline.isEmpty) return Heard(state.nowPlaying);
  final i = timeline.lastIndexWhere((p) => p.atStreamPosMs <= heardPosMs);
  final p = timeline[max(i, 0)];
  final entry = p.entry;
  if (entry == null) return const Heard(null);
  final now = state.nowPlaying;
  final shown = now != null && now.id == entry.id ? now : entry;
  final at = max(heardPosMs, p.atStreamPosMs);
  var elapsed = max(p.elapsedMs + (p.running ? at - p.atStreamPosMs : 0), 0);
  final duration = shown.track.durationMs;
  if (duration > 0) elapsed = min(elapsed, duration);
  return Heard(shown, elapsedMs: elapsed);
}
