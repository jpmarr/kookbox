import '../../fx/sound_cues.dart';
import '../../net/room_connection.dart';
import '../../protocol/protocol.dart';
import '../../skin/skin.dart';
import '../../theme/core_tokens.dart';
import '../../theme/server_theme.dart';

/// Turns live room events into sound cues; replays, snapshots and catch-up stay silent.
class DisplayCues {
  DisplayCues(this.player, this.skins);

  final SoundCuePlayer player;
  final Map<String, Skin> skins;
  final _seenEvents = <String>{};
  String? _armedTrack;

  /// Marks the event already active when the page opens as heard.
  void seed(RoomView view) {
    final active = view.room.theme?.activeEventId ?? '';
    if (active.isNotEmpty) _seenEvents.add(active);
  }

  void onView(RoomView view) {
    final ev = view.event;
    final theme = view.room.theme;
    final activeEvent = theme?.activeEventId ?? '';
    final fresh =
        view.status == LinkStatus.live &&
        !view.replayed &&
        ev != null &&
        ev.whichBody() != Event_Body.snapshot;
    if (!fresh) {
      if (activeEvent.isNotEmpty) _seenEvents.add(activeEvent);
      if (ev?.whichBody() == Event_Body.snapshot) _armedTrack = null;
      return;
    }
    switch (ev.whichBody()) {
      case Event_Body.queueChanged
          when ev.queueChanged.ops.isNotEmpty &&
              _requestReasons.contains(ev.queueChanged.reason):
        _fire(SoundSlot.request, theme);
      case Event_Body.pollStarted:
        _fire(SoundSlot.pollStart, theme);
      case Event_Body.pollEnded:
        _fire(SoundSlot.pollEnd, theme);
      case Event_Body.trackChanged when ev.trackChanged.entry.id.isNotEmpty:
        _armedTrack = ev.trackChanged.entry.id;
      case Event_Body.themeChanged
          when activeEvent.isNotEmpty && _seenEvents.add(activeEvent):
        _fire(SoundSlot.event, theme);
      default:
        if (activeEvent.isNotEmpty) _seenEvents.add(activeEvent);
    }
  }

  /// The entry the room hears now; plays the track cue once it reaches the announced track.
  void onHeard(String? entryId, ResolvedTheme? theme) {
    if (entryId == null || entryId != _armedTrack) return;
    _armedTrack = null;
    _fire(SoundSlot.track, theme);
  }

  void _fire(SoundSlot slot, ResolvedTheme? theme) {
    if (theme == null) return;
    player.play(slot, themeFromProto(theme, skins).tokens);
  }
}

const _requestReasons = {
  QueueChangeReason.QUEUE_CHANGE_REASON_TRACK_REQUESTED,
  QueueChangeReason.QUEUE_CHANGE_REASON_UPCOMING_REPLACED_WITH_REQUEST,
};
