import 'dart:math';

import '../../domain/choreography.dart';
import '../../protocol/protocol.dart';
import '../../state/room_state.dart';

class Heard {
  const Heard(this.entry, {this.elapsedMs, this.moving = false});

  final QueueEntry? entry;

  /// Null when the position of the stream being heard is unknown.
  final int? elapsedMs;

  /// False when nothing will change until the room sends more.
  final bool moving;

  int get durationMs => entry?.track.durationMs ?? 0;
}

Heard heardAt(RoomState state, int? heardPosMs) {
  final timeline = state.timeline;
  if (heardPosMs == null || timeline.isEmpty) return Heard(state.nowPlaying);
  final i = max(
    timeline.lastIndexWhere((p) => p.atStreamPosMs <= heardPosMs),
    0,
  );
  final p = timeline[i];
  final next = i + 1 < timeline.length ? timeline[i + 1] : null;
  final pending = next != null && next.atStreamPosMs > heardPosMs;
  final entry = p.entry;
  if (entry == null) return Heard(null, moving: pending);
  final now = state.nowPlaying;
  final shown = now != null && now.id == entry.id ? now : entry;
  final at = max(heardPosMs, p.atStreamPosMs);
  var elapsed = max(p.elapsedMs + (p.running ? at - p.atStreamPosMs : 0), 0);
  if (next != null && next.entry?.id == entry.id) {
    final ahead = next.atStreamPosMs - at;
    elapsed = min(max(elapsed, next.elapsedMs - ahead), next.elapsedMs);
  }
  final duration = shown.track.durationMs;
  if (duration > 0) elapsed = min(elapsed, duration);
  final advancing = p.running && duration > 0 && elapsed < duration;
  return Heard(shown, elapsedMs: elapsed, moving: advancing || pending);
}

/// Where the room's own speakers are in the stream at server time [nowMs], when they lag it.
int? speakersPosMs(RoomState state, int? nowMs) {
  if (nowMs == null || state.outputLatencyMs == 0) return null;
  for (final p in state.timeline.reversed) {
    if (p.atUnixMs > 0) {
      return p.atStreamPosMs + nowMs - p.atUnixMs - state.outputLatencyMs;
    }
  }
  return null;
}

/// The room as the speaker's listeners hear it: [heard] plays, and whatever
/// the server has started since is still to come.
QueueView heardView(RoomState state, QueueEntry? heard) {
  final server = state.nowPlaying;
  final played = [for (final p in state.played) p.entry];
  var history = played, unheard = <QueueEntry>[];
  if (heard == null) {
    unheard = [?server];
  } else if (heard.id != server?.id) {
    final i = played.indexWhere((e) => e.id == heard.id);
    history = i < 0 ? [] : played.sublist(0, i);
    unheard = [...played.sublist(i + 1), ?server];
  }
  final ids = {for (final e in unheard) e.id};
  return QueueView(
    state.epoch,
    heard,
    [...unheard, ...state.queue.where((e) => !ids.contains(e.id))],
    history: [
      for (final e in history)
        if (e.id != heard?.id) e,
    ],
  );
}
