import '../state/room_state.dart';
import 'choreography.dart';

/// Server times at which each upcoming entry should start; empty when unknowable.
Map<String, int> dueTimes(RoomState state, int serverNowMs) {
  final now = state.nowPlaying;
  if (now == null || !progressRunning(state)) return const {};
  final elapsed = elapsedAt(state, serverNowMs);
  final duration = now.track.durationMs;
  if (elapsed == null || duration <= 0) return const {};
  var at = serverNowMs + duration - elapsed;
  final due = <String, int>{};
  for (final e in QueueView.of(state).queue) {
    due[e.id] = at;
    final d = e.track.durationMs;
    if (d <= 0) break;
    at += d;
  }
  return due;
}

String formatMinutes(int ms) {
  final s = (ms / 1000).round();
  return s < 60 ? '${s}s' : '${s ~/ 60}m';
}
