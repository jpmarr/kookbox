import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

import '../../state/room_state.dart';
import '../../skin/skin.dart';
import '../../skin/skin_scope.dart';
import 'heard.dart';
import 'speaker.dart';
import '../../ui/ambient_art.dart';

class HeardNowPlaying extends StatefulWidget {
  const HeardNowPlaying({
    super.key,
    required this.room,
    required this.speaker,
    this.onShown,
  });

  final RoomState room;
  final Speaker speaker;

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
    widget.speaker.anchored.addListener(_anchoredChanged);
    if (widget.speaker.anchored.value) _ticker.start();
  }

  @override
  void didUpdateWidget(HeardNowPlaying old) {
    super.didUpdateWidget(old);
    if (old.speaker != widget.speaker) {
      old.speaker.anchored.removeListener(_anchoredChanged);
      widget.speaker.anchored.addListener(_anchoredChanged);
    }
    _setTicker();
    _accept(_resolve());
  }

  @override
  void dispose() {
    widget.speaker.anchored.removeListener(_anchoredChanged);
    _ticker.dispose();
    _progress.dispose();
    super.dispose();
  }

  Heard _resolve() => heardAt(widget.room, widget.speaker.heardPosMs());

  void _setTicker() {
    if (widget.speaker.anchored.value) {
      if (!_ticker.isActive) _ticker.start();
    } else if (_ticker.isActive) {
      _ticker.stop();
    }
  }

  void _anchoredChanged() {
    _setTicker();
    _tick();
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

  void _accept(Heard h) {
    final changed = h.entry?.id != _heard.entry?.id;
    _heard = h;
    final d = h.durationMs;
    _progress.value = d > 0 ? (h.elapsedMs ?? 0) / d : 0;
    if (changed && widget.onShown != null) {
      final id = h.entry?.id;
      SchedulerBinding.instance.addPostFrameCallback((_) {
        if (mounted && _heard.entry?.id == id) widget.onShown?.call(id);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final h = _heard;
    return AmbientArtSync(
      url: h.entry?.track.artUrl,
      child: context.skin.displayHero(
        context,
        HeroData(
          entry: h.entry,
          elapsedMs: h.elapsedMs,
          durationMs: h.durationMs,
          progress: _progress,
        ),
      ),
    );
  }
}
