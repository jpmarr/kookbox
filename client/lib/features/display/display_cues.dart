import '../../fx/sound_cues.dart';
import '../../net/room_connection.dart';
import '../../protocol/protocol.dart';
import '../../skin/skin.dart';
import '../../theme/core_tokens.dart';
import '../../theme/server_theme.dart';

class DisplayCues {
  DisplayCues(this.player, this.skins);

  final SoundCuePlayer player;
  final Map<String, Skin> skins;
  final _seenEvents = <String>{};
  final _armedTracks = <String>[];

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
      if (ev?.whichBody() == Event_Body.snapshot) _armedTracks.clear();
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
        _armedTracks.add(ev.trackChanged.entry.id);
        if (_armedTracks.length > 4) _armedTracks.removeAt(0);
      case Event_Body.themeChanged
          when activeEvent.isNotEmpty && _seenEvents.add(activeEvent):
        _fire(SoundSlot.event, theme);
      default:
        if (activeEvent.isNotEmpty) _seenEvents.add(activeEvent);
    }
  }

  /// Plays an armed track cue once the room hears that entry.
  void onHeard(String? entryId, ResolvedTheme? theme) {
    final i = entryId == null ? -1 : _armedTracks.indexOf(entryId);
    if (i < 0) return;
    _armedTracks.removeRange(0, i + 1);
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
