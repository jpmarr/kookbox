import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

import '../../state/room_state.dart';
import '../../ui/ambient_art.dart';
import 'heard.dart';
import 'speaker.dart';

typedef HeardBuilder = Widget Function(
  BuildContext context,
  Heard heard,
  ValueListenable<double> progress,
);

/// Follows what the speaker is playing out, or the server's clock without it.
class HeardNowPlaying extends StatefulWidget {
  const HeardNowPlaying({
    super.key,
    required this.room,
    required this.speaker,
    required this.serverNow,
    required this.builder,
    this.onShown,
  });

  final RoomState room;
  final Speaker speaker;
  final int? Function() serverNow;
  final HeardBuilder builder;

  /// Called after the frame that first shows a different entry.
  final void Function(String? entryId)? onShown;

  @override
  State<HeardNowPlaying> createState() => _HeardNowPlayingState();
}

class _HeardNowPlayingState extends State<HeardNowPlaying>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker((_) => _tick());
  final _progress = ValueNotifier<double>(0);
  late Heard _heard;

  @override
  void initState() {
    super.initState();
    _heard = _resolve();
    _accept(_heard, announce: false);
    widget.speaker.anchored.addListener(_anchoredChanged);
    _setTicker();
  }

  @override
  void didUpdateWidget(HeardNowPlaying old) {
    super.didUpdateWidget(old);
    if (old.speaker != widget.speaker) {
      old.speaker.anchored.removeListener(_anchoredChanged);
      widget.speaker.anchored.addListener(_anchoredChanged);
    }
    _accept(_resolve());
    _setTicker();
  }

  @override
  void dispose() {
    widget.speaker.anchored.removeListener(_anchoredChanged);
    _ticker.dispose();
    _progress.dispose();
    super.dispose();
  }

  Heard _resolve() {
    final now = widget.serverNow();
    final pos = widget.speaker.heardPosMs() ?? speakersPosMs(widget.room, now);
    if (pos != null && widget.room.timeline.isNotEmpty) {
      return heardAt(widget.room, pos);
    }
    final room = widget.room;
    final elapsed = now == null ? null : elapsedAt(room, now);
    return Heard(
      room.nowPlaying,
      elapsedMs: elapsed,
      moving: elapsed != null && progressRunning(room),
    );
  }

  void _setTicker() {
    final run = widget.speaker.anchored.value || _heard.moving;
    if (run && !_ticker.isActive) _ticker.start();
    if (!run && _ticker.isActive) _ticker.stop();
  }

  void _anchoredChanged() {
    _tick();
    _setTicker();
  }

  void _tick() {
    final h = _resolve();
    if (_differs(h)) {
      setState(() => _accept(h));
    } else {
      _accept(h);
    }
    if (!h.moving && _ticker.isActive) _ticker.stop();
  }

  bool _differs(Heard h) =>
      h.entry?.id != _heard.entry?.id ||
      h.entry != _heard.entry ||
      (h.elapsedMs == null) != (_heard.elapsedMs == null) ||
      (h.elapsedMs ?? 0) ~/ 1000 != (_heard.elapsedMs ?? 0) ~/ 1000;

  void _accept(Heard h, {bool announce = true}) {
    final changed = h.entry?.id != _heard.entry?.id;
    _heard = h;
    final d = h.durationMs;
    _progress.value = d > 0 ? (h.elapsedMs ?? 0) / d : 0;
    if (announce && changed && widget.onShown != null) {
      final id = h.entry?.id;
      SchedulerBinding.instance.addPostFrameCallback((_) {
        if (mounted && _heard.entry?.id == id) widget.onShown?.call(id);
      });
    }
  }

  @override
  Widget build(BuildContext context) => AmbientArtSync(
    url: _heard.entry?.track.artUrl,
    child: widget.builder(context, _heard, _progress),
  );
}
