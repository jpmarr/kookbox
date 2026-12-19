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
  final _heroExtents = <String, double>{};
  final _ended = ValueNotifier<double>(1);
  var _burstId = 0;
  var _extentsVersion = 0;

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
    _ended.dispose();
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

  Widget _hero(
    QueueEntry e, {
    bool effects = true,
    TilePart part = TilePart.full,
  }) => _polled(
    e,
    effects: effects,
    (context, poll, failed) => _heroPart(e, part, poll: poll, failed: failed),
  );

  Widget _heroPart(
    QueueEntry e,
    TilePart part, {
    PollData? poll,
    bool failed = false,
  }) {
    final elapsed = widget.elapsedMs;
    final current = widget.choreographer.view.nowPlaying?.id == e.id;
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 6, 14, 10),
      child: context.skin.displayHero(
        context,
        HeroData(
          entry: e,
          part: part,
          elapsedMs: current || elapsed == null ? elapsed : e.track.durationMs,
          durationMs: e.track.durationMs,
          progress: current ? widget.progress : _ended,
          poll: poll,
          voteFailed: failed,
        ),
      ),
    );
  }

  Widget _layer(
    BuildContext context,
    QueueEntry e,
    TileRole role,
    TileLayer layer,
    double flash,
    Map<String, int> due,
  ) => switch ((layer, role)) {
    (TileLayer.surface, TileRole.playing) => _heroPart(e, TilePart.surface),
    (TileLayer.surface, _) => context.skin.queueTile(
      context,
      QueueTileData(entry: e, role: role, flash: flash, part: TilePart.surface),
    ),
    (TileLayer.extras, _) => _heroPart(e, TilePart.extras),
    (TileLayer.content, _) => _tile(
      context,
      e,
      role,
      0,
      due,
      part: TilePart.content,
    ),
    (TileLayer.ghost, _) => _tile(
      context,
      e,
      role,
      0,
      due,
      part: TilePart.content,
      live: false,
    ),
  };

  Widget _tile(
    BuildContext context,
    QueueEntry e,
    TileRole role,
    double flash,
    Map<String, int> due, {
    TilePart part = TilePart.full,
    bool live = true,
  }) {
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
            part: part,
            detail: played == null ? 'played' : playedText(played).$1,
          ),
        );
      case TileRole.playing:
        child = _hero(e, effects: live, part: part);
      case TileRole.queued:
        final at = due[e.id];
        final clock = at == null ? null : widget.timeOf?.call(at);
        child = _polled(
          e,
          effects: live,
          (context, poll, failed) => skin.queueTile(
            context,
            QueueTileData(
              entry: e,
              role: role,
              flash: flash,
              part: part,
              detail: clock == null ? null : '~$clock',
              poll: poll,
              voteFailed: failed,
              avatarAnchor: live ? fxAvatar(e.id) : null,
            ),
          ),
        );
    }
    final box = OverflowBox(
      alignment: Alignment.topCenter,
      minHeight: 0,
      maxHeight: double.infinity,
      child: child,
    );
    return live ? box : IgnorePointer(child: ExcludeSemantics(child: box));
  }

  @override
  Widget build(BuildContext context) {
    final skin = context.skin;
    final now = widget.serverNow();
    final due = now == null
        ? const <String, int>{}
        : dueTimes(widget.view.room, now);
    final hero = widget.choreographer.view.nowPlaying;
    final next = widget.choreographer.view.queue.firstOrNull;
    final empty = next == null;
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
          extentOf: (e, role) => switch (role) {
            TileRole.playing => _heroExtents[e.id],
            TileRole.queued when pollRunning(e) =>
              skin.tileExtent(TileRole.queued) + skin.spectatorPollExtent,
            _ => null,
          },
          extentsVersion: _extentsVersion,
          playingExtent: 220,
          queueHeader: SectionLabel(
            empty ? 'Up next · nothing queued' : 'Up next',
          ),
          queueHeaderExtent: 40,
          builder: (context, e, role, flash) =>
              _tile(context, e, role, flash, due),
          layerBuilder: (context, e, role, layer, _, flash) =>
              _layer(context, e, role, layer, flash, due),
        ),
        if (hero != null) _measure(hero),
        if (next != null) _measure(next),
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

  Widget _measure(QueueEntry e) => Positioned(
    key: ValueKey('measure-${e.id}'),
    top: 0,
    left: 0,
    right: 0,
    child: Offstage(
      child: ExcludeFocus(
        child: TickerMode(
          enabled: false,
          child: SizeReporter(
            onHeight: (h) {
              final was = _heroExtents[e.id];
              if (was != null && (h - was).abs() <= .5) return;
              final v = widget.choreographer.view;
              setState(() {
                _heroExtents[e.id] = h;
                _heroExtents.removeWhere(
                  (id, _) =>
                      id != v.nowPlaying?.id && !v.queue.any((q) => q.id == id),
                );
                _extentsVersion++;
              });
            },
            child: _hero(e, effects: false),
          ),
        ),
      ),
    ),
  );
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
