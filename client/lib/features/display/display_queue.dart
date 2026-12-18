import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../../domain/poll.dart';
import '../../domain/queue_timing.dart';
import '../../fx/fx_host.dart';
import '../../motion/choreographed_queue.dart';
import '../../motion/queue_choreographer.dart';
import '../../net/room_connection.dart';
import '../../protocol/protocol.dart';
import '../../skin/skin.dart';
import '../../skin/skin_scope.dart';
import '../../ui/size_reporter.dart';
import '../room/poll_slot.dart';
import '../room/queue_fx.dart';
import '../room/queue_text.dart';
import '../room/room_shell.dart';

/// Played, playing and up next as the speaker's listeners hear them.
class DisplayQueue extends StatefulWidget {
  const DisplayQueue({
    super.key,
    required this.view,
    required this.choreographer,
    required this.elapsedMs,
    required this.progress,
    required this.serverNow,
    this.timeOf,
  });

  final RoomView view;
  final QueueChoreographer choreographer;
  final int? elapsedMs;
  final ValueListenable<double> progress;
  final int? Function() serverNow;

  /// Formats a server time as a local clock time.
  final String Function(int serverMs)? timeOf;

  @override
  State<DisplayQueue> createState() => _DisplayQueueState();
}

class _DisplayQueueState extends State<DisplayQueue> with QueueFx {
  final _bursts = <(int, Offset, Color)>[];
  final _stackKey = GlobalKey();
  final _slotKeys = <String, GlobalKey>{};
  var _burstId = 0;
  double? _heroExtent;

  @override
  QueueChoreographer get fxChoreographer => widget.choreographer;

  @override
  FxPoint? get fxCometSource =>
      FxPoint.of(_stackKey.currentContext, alignment: Alignment.topRight);

  @override
  Rect? get fxViewport => visibleRect(_stackKey.currentContext);

  @override
  void initState() {
    super.initState();
    fxListen();
  }

  @override
  void didUpdateWidget(DisplayQueue old) {
    super.didUpdateWidget(old);
    fxListen();
  }

  @override
  void dispose() {
    fxDispose();
    super.dispose();
  }

  void _burst(FxPoint at) => fxBurst(at, _widgetBurst);

  void _widgetBurst(Offset globalCentre) {
    final stack = _stackKey.currentContext?.findRenderObject() as RenderBox?;
    if (stack == null || !mounted) return;
    final centre = stack.globalToLocal(globalCentre);
    final t = context.tokens;
    setState(
      () => _bursts.add((
        ++_burstId,
        centre,
        context.skin.voteColour(t, keep: false),
      )),
    );
  }

  GlobalKey _slotKey(String id) {
    final key = _slotKeys.remove(id) ?? GlobalKey(debugLabel: 'poll-$id');
    _slotKeys[id] = key;
    if (_slotKeys.length > 100) {
      final v = widget.choreographer.view;
      final shown = {
        for (final q in [?v.nowPlaying, ...v.queue, ...v.history]) q.id,
      };
      _slotKeys.removeWhere((k, _) => !shown.contains(k));
    }
    return key;
  }

  Widget _polled(
    QueueEntry e,
    Widget Function(BuildContext, PollData?, bool) builder, {
    bool effects = true,
  }) => PollSlot(
    key: effects ? _slotKey(e.id) : ValueKey('poll-${e.id}'),
    entry: e,
    serverNow: widget.serverNow,
    cue: widget.choreographer.cueFor(e.id),
    live: widget.choreographer.live,
    effects: effects,
    onWin: effects ? _burst : null,
    onKept: effects ? fxKept : null,
    builder: (context, poll, failed) =>
        builder(context, spectatorPoll(poll), failed),
  );

  Widget _hero(QueueEntry e, {bool effects = true}) => _polled(
    e,
    effects: effects,
    (context, poll, failed) => Padding(
      padding: const EdgeInsets.fromLTRB(14, 6, 14, 10),
      child: context.skin.displayHero(
        context,
        HeroData(
          entry: e,
          elapsedMs: widget.elapsedMs,
          durationMs: e.track.durationMs,
          progress: widget.progress,
          poll: poll,
          voteFailed: failed,
        ),
      ),
    ),
  );

  Widget _tile(
    BuildContext context,
    QueueEntry e,
    TileRole role,
    double flash,
    Map<String, int> due,
  ) {
    final skin = context.skin;
    final Widget child;
    switch (role) {
      case TileRole.history:
        final played = widget.view.room.played
            .where((p) => p.entry.id == e.id)
            .firstOrNull;
        child = skin.queueTile(
          context,
          QueueTileData(
            entry: e,
            role: role,
            flash: flash,
            detail: played == null ? 'played' : playedText(played).$1,
          ),
        );
      case TileRole.playing:
        child = _hero(e);
      case TileRole.queued:
        final at = due[e.id];
        final clock = at == null ? null : widget.timeOf?.call(at);
        child = _polled(
          e,
          (context, poll, failed) => skin.queueTile(
            context,
            QueueTileData(
              entry: e,
              role: role,
              flash: flash,
              detail: clock == null ? null : '~$clock',
              poll: poll,
              voteFailed: failed,
              avatarAnchor: fxAvatar(e.id),
            ),
          ),
        );
    }
    return OverflowBox(
      alignment: Alignment.topCenter,
      minHeight: 0,
      maxHeight: double.infinity,
      child: child,
    );
  }

  @override
  Widget build(BuildContext context) {
    final skin = context.skin;
    final now = widget.serverNow();
    final due = now == null
        ? const <String, int>{}
        : dueTimes(widget.view.room, now);
    final hero = widget.choreographer.view.nowPlaying;
    final empty = widget.choreographer.view.queue.isEmpty;
    return Stack(
      key: _stackKey,
      clipBehavior: Clip.none,
      children: [
        ChoreographedQueue(
          choreographer: widget.choreographer,
          historyLimit: 1,
          gap: 4,
          historyExtent: skin.tileExtent(TileRole.history),
          queuedExtent: skin.tileExtent(TileRole.queued),
          extentOf: (e, role) => role == TileRole.queued && pollRunning(e)
              ? skin.tileExtent(TileRole.queued) + skin.spectatorPollExtent
              : null,
          playingExtent: _heroExtent ?? 220,
          queueHeader: SectionLabel(
            empty ? 'Up next · nothing queued' : 'Up next',
          ),
          queueHeaderExtent: 40,
          builder: (context, e, role, flash) =>
              _tile(context, e, role, flash, due),
        ),
        if (hero != null)
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: Offstage(
              child: TickerMode(
                enabled: false,
                child: SizeReporter(
                  onHeight: (h) {
                    if (_heroExtent == null || (h - _heroExtent!).abs() > .5) {
                      setState(() => _heroExtent = h);
                    }
                  },
                  child: _hero(hero, effects: false),
                ),
              ),
            ),
          ),
        for (final (id, at, colour) in _bursts)
          Positioned(
            key: ValueKey('burst-$id'),
            left: at.dx - 70,
            top: at.dy - 70,
            width: 140,
            height: 140,
            child: IgnorePointer(
              child: skin.pollBurst(
                context,
                colour,
                onDone: () {
                  if (mounted) {
                    setState(() => _bursts.removeWhere((b) => b.$1 == id));
                  }
                },
              ),
            ),
          ),
      ],
    );
  }
}

/// A display can't vote, so its pies carry no vote controls.
PollData? spectatorPoll(PollData? p) => p == null || p.controls == null
    ? p
    : PollData(
        keep: p.keep,
        skip: p.skip,
        remaining: p.remaining,
        phase: p.phase,
        presence: p.presence,
        animate: p.animate,
        anchor: p.anchor,
      );

/// The entry whose running poll the display features: the playing one first.
QueueEntry? featuredPoll(QueueEntry? playing, Iterable<QueueEntry> queue) {
  for (final e in [?playing, ...queue]) {
    if (pollRunning(e)) return e;
  }
  return null;
}
