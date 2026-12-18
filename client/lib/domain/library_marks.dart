import '../protocol/protocol.dart';
import '../state/room_state.dart';

const newFor = Duration(days: 7);

enum QueueMark { playing, requested }

String _key(TrackRef r) => '${r.source}/${r.id}';

/// What the room says about library rows: playing or requested, banned, new.
class LibraryMarks {
  LibraryMarks(RoomState room, this.serverNowMs)
    : _queued = {
        for (final e in room.queue)
          if (e.requestedByUserId.isNotEmpty)
            _key(e.track.ref): QueueMark.requested,
        if (room.nowPlaying case final np?)
          _key(np.track.ref): QueueMark.playing,
      },
      _bans = {
        for (final b in room.bans)
          if (b.target.whichTarget() == BanTarget_Target.track &&
              (!b.hasUntilUnixMs() || b.untilUnixMs.toInt() > serverNowMs))
            _key(b.target.track): b,
      };

  final int serverNowMs;
  final Map<String, QueueMark> _queued;
  final Map<String, BanInfo> _bans;

  QueueMark? queued(Track t) => _queued[_key(t.ref)];

  BanInfo? ban(Track t) => _bans[_key(t.ref)];

  bool isNew(int addedUnixMs) =>
      addedUnixMs > serverNowMs - newFor.inMilliseconds;

  /// When the next ban runs out, so the marks can be recomputed then.
  int? get nextExpiryMs {
    int? next;
    for (final b in _bans.values) {
      if (!b.hasUntilUnixMs()) continue;
      final at = b.untilUnixMs.toInt();
      if (next == null || at < next) next = at;
    }
    return next;
  }
}
