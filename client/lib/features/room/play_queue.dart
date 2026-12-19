import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart' show OverflowBoxFit;
import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

import '../../domain/poll.dart';
import '../../domain/queue_timing.dart';
import '../../fx/fx_host.dart';
import '../../motion/choreographed_queue.dart';
import '../../motion/motion_scope.dart';
import '../../motion/queue_choreographer.dart';
import '../../net/room_connection.dart';
import '../../protocol/protocol.dart';
import '../../skin/common.dart';
import '../../skin/skin.dart';
import '../../skin/skin_scope.dart';
import '../../state/room_state.dart';
import '../../ui/size_reporter.dart';
import 'poll_slot.dart';
import 'queue_fx.dart';
import 'queue_menu.dart';
import 'queue_text.dart';
import 'queue_view.dart';
import 'room_shell.dart';
import 'room_dock.dart';
import 'vote_swipe.dart';

typedef LocalClock = int Function();

/// Whether [next] followed [prev] live; batched replays and resyncs don't.
bool liveStep(RoomView prev, RoomView next) =>
    prev.status == LinkStatus.live &&
    next.status == LinkStatus.live &&
    !next.replayed &&
    (next.room.seq - prev.room.seq).toInt() <= 1;

int _wallClock() => DateTime.now().millisecondsSinceEpoch;

class PlayQueue extends StatefulWidget {
  const PlayQueue({
    super.key,
    required this.view,
    required this.choreographer,
    required this.send,
    required this.onFind,
    this.onChart,
    this.self,
    this.canSkip = false,
    this.canModerateDedications = false,
    this.canVote = false,
    this.onRated,
    this.actorOf,
    this.padding = EdgeInsets.zero,
    this.clock = _wallClock,
    this.active = true,
  });

  final RoomView view;

  /// Fed every room state as it arrives, so live events keep their effects.
  final QueueChoreographer choreographer;
  final Future<Result> Function(Command) send;
  final ValueChanged<String> onFind;
  final ValueChanged<TrackRef>? onChart;
  final String? self;
  final bool canSkip, canVote, canModerateDedications;

  /// Records the listener's rating of the playing entry; null hides the stars.
  final void Function(String entryId, int stars)? onRated;

  final ActorData? Function(String userId)? actorOf;
  final EdgeInsets padding;
  final LocalClock clock;

  final bool active;

  @override
  State<PlayQueue> createState() => _PlayQueueState();
}

class _PlayQueueState extends State<PlayQueue>
    with SingleTickerProviderStateMixin, QueueFx {
  late final Ticker _ticker;
  final _scroll = ScrollController();
  final _slot = ValueNotifier<(double, double)?>(null);
  final _pinOffset = ValueNotifier<double>(0);
  final _pinnedNow = ValueNotifier<bool>(false);
  final _collapse = ValueNotifier<double>(0);
  final _commented = <String, double>{};
  var _extentsVersion = 0;
  final _progress = ValueNotifier<double>(0);
  final _skipping = <String>{};
  final _pending = <String, (String?, VoteChoice)>{};
  final _bursts = <(int, Offset, Color)>[];
  final _stackKey = GlobalKey();
  final _slotKeys = <String, GlobalKey>{};
  (String, int, int)? _rating;
  var _rateGen = 0;
  Timer? _deadline;
  var _burstId = 0;
  final _playingExtents = <String, double>{};
  static final _ended = ValueNotifier<double>(1);
  int? _second, _pollTick;

  RoomState get _room => widget.view.room;

  @override
  QueueChoreographer get fxChoreographer => widget.choreographer;

  @override
  bool get fxActive => widget.active;

  @override
  FxPoint? get fxCometSource =>
      FxPoint.of(_stackKey.currentContext, alignment: Alignment.topRight);

  @override
  Rect? get fxViewport => visibleRect(_stackKey.currentContext);

  int? get _serverNow => widget.view.serverNow(widget.clock());

  @override
  void initState() {
    super.initState();
    _ticker = createTicker((_) => _tick())..start();
    _scroll.addListener(_onScroll);
    _slot.addListener(_onScroll);
    fxListen();
  }

  @override
  void didUpdateWidget(PlayQueue old) {
    super.didUpdateWidget(old);
    fxListen();
    final next = widget.view;
    if (!identical(old.view.room, next.room) ||
        old.view.status != next.status) {
      _reconcile(next);
    }
    _tick(rebuild: false);
  }

  void _reconcile(RoomView next) {
    final entries = {
      for (final e in [?next.room.nowPlaying, ...next.room.queue]) e.id: e,
    };
    _skipping.retainAll(entries.keys);
    _commented.removeWhere((id, _) => entries[id]?.dedication.isEmpty ?? true);
    if (next.status != LinkStatus.live) {
      _pending.clear();
      return;
    }
    _pending.removeWhere((id, pending) {
      final e = entries[id];
      if (e == null) return true;
      if (!e.hasPoll()) return pending.$1 != null;
      if (pending.$1 != null && pending.$1 != pollIdentity(e.poll)) return true;
      return votedBy(e.poll, widget.self) != null || !pollRunning(e);
    });
  }

  @override
  void dispose() {
    fxDispose();
    _deadline?.cancel();
    _ticker.dispose();
    _scroll.dispose();
    _slot.dispose();
    _pinOffset.dispose();
    _pinnedNow.dispose();
    _collapse.dispose();
    _progress.dispose();
    super.dispose();
  }

  void _onScroll() {
    final at = (_scroll.hasClients ? _scroll.offset : 0.0) - widget.padding.top;
    _pinOffset.value = at;
    final (past, range) = switch (_slot.value) {
      (final top, final height) => (at - top, math.max(130.0, height - 90)),
      null => (0.0, 1.0),
    };
    _pinnedNow.value = _slot.value != null && past > 0;
    _collapse.value = (past / range).clamp(0.0, 1.0);
  }

  int? get _elapsed {
    final now = _serverNow;
    return now == null ? null : elapsedAt(_room, now);
  }

  void _tick({bool rebuild = true}) {
    final duration = _room.nowPlaying?.track.durationMs ?? 0;
    final elapsed = _elapsed;
    _progress.value = elapsed == null || duration <= 0 ? 0 : elapsed / duration;
    final second = elapsed == null ? null : elapsed ~/ 1000;
    if (second != _second) {
      _second = second;
      if (rebuild && mounted) setState(() {});
    }
    final now = _serverNow;
    final polling =
        now != null &&
        [?_room.nowPlaying, ..._room.queue].any(
          (e) => pollRunning(e) && e.poll.endsAtUnixMs.toInt() + 1000 > now,
        );
    if (polling) {
      final tick = now ~/ 250;
      if (tick != _pollTick) {
        _pollTick = tick;
        if (rebuild && mounted) setState(() {});
      }
    }
    final run = polling || (progressRunning(_room) && elapsed != null);
    if (run && !_ticker.isActive) _ticker.start();
    if (!run && _ticker.isActive) _ticker.stop();
  }

  String _clockText(int serverMs) {
    final local = serverMs - (widget.view.serverOffsetMs ?? 0);
    final time = TimeOfDay.fromDateTime(
      DateTime.fromMillisecondsSinceEpoch(local),
    );
    return MaterialLocalizations.of(context).formatTimeOfDay(
      time,
      alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
    );
  }

  VoteOptions _votes(QueueEntry e, {bool played = false}) => voteOptions(
    e,
    self: widget.self,
    canStart: widget.canVote,
    serverNowMs: _serverNow,
    played: played,
    skipping: _skipping.contains(e.id),
    quota: _room.policy['vote'],
    pending: _pending[e.id]?.$2,
  );

  Future<void> _vote(QueueEntry e, VoteChoice choice) async {
    final live = [
      ?_room.nowPlaying,
      ..._room.queue,
    ].where((q) => q.id == e.id).firstOrNull;
    if (live == null) return;
    final v = _votes(live);
    final allowed = choice == VoteChoice.VOTE_CHOICE_KEEP
        ? v.keep
        : v.skip || v.start;
    if (!allowed) return;
    final identity = live.hasPoll() ? pollIdentity(live.poll) : null;
    setState(() => _pending[e.id] = (identity, choice));
    final ok = await _command(
      Command(
        vote: Vote(entryId: e.id, choice: choice),
      ),
      'Could not vote on ${e.track.title}',
    );
    if (!ok && mounted && _pending[e.id]?.$1 == identity) {
      setState(() => _pending.remove(e.id));
    }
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

  Future<void> _run(QueueAction action, QueueEntry e) async {
    switch (action) {
      case QueueAction.info:
        return showTrackInfo(context, e.track, entry: e, self: widget.self);
      case QueueAction.find:
        widget.onFind(
          [e.track.artist, e.track.title].where((s) => s.isNotEmpty).join(' '),
        );
        return;
      case QueueAction.chart:
        widget.onChart?.call(e.track.ref);
        return;
      case QueueAction.skip:
        setState(() => _skipping.add(e.id));
        final ok = await _command(
          Command(skip: Skip(entryId: e.id)),
          'Could not skip ${e.track.title}',
        );
        if (!ok && mounted) setState(() => _skipping.remove(e.id));
      case QueueAction.voteKeep || QueueAction.voteSkip:
        final current = [
          ?_room.nowPlaying,
          ..._room.queue,
        ].where((q) => q.id == e.id).firstOrNull;
        if (current == null || !samePoll(current, e)) {
          _toast('The vote on ${e.track.title} changed; try again');
          return;
        }
        await _vote(
          current,
          action == QueueAction.voteKeep
              ? VoteChoice.VOTE_CHOICE_KEEP
              : VoteChoice.VOTE_CHOICE_SKIP,
        );
      case QueueAction.clearDedication:
        await _command(
          Command(clearDedication: ClearDedication(entryId: e.id)),
          'Could not remove the dedication on ${e.track.title}',
        );
    }
  }

  void _toast(String message) {
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger != null) toastVia(messenger, ToastData(message));
  }

  bool _allowed(String permission, bool fallback) =>
      _room.allows(permission, fallback: fallback);

  Future<bool> _command(Command cmd, String failure, {String? tag}) async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    String? error;
    try {
      await widget.send(cmd);
    } on CommandError catch (e) {
      error = e.error.detail.isEmpty ? e.toString() : e.error.detail;
    } catch (e) {
      error = '$e';
    }
    if (error != null && messenger != null && mounted) {
      toastVia(
        messenger,
        ToastData('$failure: $error', kind: ToastKind.error, tag: tag),
      );
    }
    return error == null;
  }

  void _menu(Offset at, QueueEntry e, TileRole role, List<String> notes) async {
    final played = role == TileRole.history;
    final actions = queueActions(
      played: played,
      canSkip: _allowed('skip', widget.canSkip),
      votes: _votes(e, played: played),
      canClearDedication:
          e.dedication.isNotEmpty &&
          (e.requestedByUserId == widget.self ||
              _allowed('moderate_dedications', widget.canModerateDedications)),
      chart: widget.onChart != null && e.track.ref.id.isNotEmpty,
    );
    final picked = await showQueueMenu(
      context,
      at,
      e,
      actions: actions,
      notes: notes,
    );
    if (picked != null && mounted) await _run(picked, e);
  }

  List<String> _notes(QueueEntry e, {String? dueAt}) =>
      entryNotes(e, dueAt: dueAt, self: widget.self, serverNowMs: _serverNow);

  Widget _polled(
    QueueEntry e, {
    required PollTileBuilder builder,
    bool effects = true,
  }) => PollSlot(
    key: effects ? _slotKey(e.id) : ValueKey('poll-${e.id}'),
    entry: e,
    serverNow: () => _serverNow,
    cue: widget.choreographer.cueFor(e.id),
    live: widget.choreographer.live,
    effects: effects,
    self: widget.self,
    votes: _votes(e),
    pending: _pending[e.id]?.$2,
    onVote: (choice) => _vote(e, choice),
    onWin: effects ? _burst : null,
    onKept: effects ? fxKept : null,
    builder: builder,
  );

  /// One slot per entry across roles and chrome changes, so cues are not lost.
  GlobalKey _slotKey(String id) {
    final key = _slotKeys.remove(id) ?? GlobalKey(debugLabel: 'poll-$id');
    _slotKeys[id] = key;
    while (_slotKeys.length > 200) {
      _slotKeys.remove(_slotKeys.keys.first);
    }
    return key;
  }

  void _watchDeadline(int? now) {
    _deadline?.cancel();
    if (now == null) return;
    final next = [
      for (final e in [?_room.nowPlaying, ..._room.queue])
        if (pollRunning(e) && e.poll.endsAtUnixMs.toInt() > now)
          e.poll.endsAtUnixMs.toInt(),
    ].fold<int?>(null, (a, b) => a == null || b < a ? b : a);
    if (next == null) return;
    _deadline = Timer(Duration(milliseconds: next - now + 1), () {
      if (mounted) setState(() {});
    });
  }

  Widget _playing(
    QueueEntry e, {
    bool effects = true,
    TilePart part = TilePart.full,
    double collapse = 0,
  }) => _polled(
    e,
    effects: effects,
    builder: (context, poll, failed) => ValueListenableBuilder<bool>(
      valueListenable: _pinnedNow,
      builder: (context, pinned, _) => _playingPart(
        e,
        part,
        pinned: pinned && effects,
        collapse: collapse,
        poll: poll,
        failed: failed,
      ),
    ),
  );

  Widget _playingPart(
    QueueEntry e,
    TilePart part, {
    bool pinned = false,
    double collapse = 0,
    PollData? poll,
    bool failed = false,
  }) {
    final current = _room.nowPlaying?.id == e.id;
    return context.skin.playingTile(
      context,
      PlayingData(
        entry: e,
        part: part,
        pinned: pinned,
        collapse: collapse,
        elapsedMs: current || _elapsed == null ? _elapsed : e.track.durationMs,
        progress: current ? _progress : _ended,
        poll: poll,
        voteFailed: failed,
        transport: _status(),
        rating: widget.onRated == null ? null : _ratingOf(e),
        onRate: widget.view.status == LinkStatus.live
            ? (stars) => _rate(e, stars)
            : null,
      ),
    );
  }

  Widget _layer(
    BuildContext context,
    QueueEntry e,
    TileRole role,
    TileLayer layer,
    bool pinned,
    double flash, {
    required Map<String, int> due,
  }) => switch ((layer, role)) {
    (TileLayer.surface, TileRole.playing) => _playingPart(
      e,
      TilePart.surface,
      pinned: pinned,
    ),
    (TileLayer.surface, _) => context.skin.queueTile(
      context,
      QueueTileData(
        entry: e,
        role: role,
        flash: flash,
        part: TilePart.surface,
        roomy: role == TileRole.queued,
      ),
    ),
    (TileLayer.extras, _) => _polled(
      e,
      effects: false,
      builder: (context, poll, failed) =>
          _playingPart(e, TilePart.extras, poll: poll, failed: failed),
    ),
    (TileLayer.content, _) => _tile(
      context,
      e,
      role,
      0,
      due: due,
      part: TilePart.content,
    ),
    (TileLayer.ghost, _) => _tile(
      context,
      e,
      role,
      0,
      due: due,
      part: TilePart.content,
      live: false,
      collapse: pinned ? _collapse.value : 0,
    ),
  };

  int _ratingOf(QueueEntry e) => switch (_rating) {
    (final id, _, final stars) when id == e.id => stars,
    _ => _room.nowPlaying?.id == e.id ? _room.myRating ?? 0 : 0,
  };

  Future<void> _rate(QueueEntry e, int stars) async {
    final gen = ++_rateGen;
    final onRated = widget.onRated;
    setState(() => _rating = (e.id, gen, stars));
    Result? res;
    Object? failed;
    try {
      res = await widget.send(
        Command(
          rate: Rate(stars: stars, track: e.track.ref, nowPlaying: e.track.ref),
        ),
      );
    } on CommandError catch (err) {
      failed = err.error.detail.isEmpty ? err : err.error.detail;
    } catch (err) {
      failed = err;
    }
    if (res != null && res.rate.hasNowPlayingRating()) {
      onRated?.call(e.id, res.rate.nowPlayingRating);
    }
    if (!mounted) return;
    if (failed != null) _toast('Could not rate ${e.track.title}: $failed');
    if (_rating?.$2 == gen) setState(() => _rating = null);
  }

  TransportData _status() =>
      pauseStatus(_room, self: widget.self, actorOf: widget.actorOf);

  Widget _tile(
    BuildContext context,
    QueueEntry e,
    TileRole role,
    double flash, {
    required Map<String, int> due,
    TilePart part = TilePart.full,
    bool live = true,
    double collapse = 0,
  }) {
    if (role == TileRole.playing && live) {
      return ValueListenableBuilder<double>(
        valueListenable: _collapse,
        builder: (context, c, _) => _tileBody(
          context,
          e,
          role,
          flash,
          due: due,
          part: part,
          live: live,
          collapse: c,
        ),
      );
    }
    return _tileBody(
      context,
      e,
      role,
      flash,
      due: due,
      part: part,
      live: live,
      collapse: collapse,
    );
  }

  Widget _tileBody(
    BuildContext context,
    QueueEntry e,
    TileRole role,
    double flash, {
    required Map<String, int> due,
    required TilePart part,
    required bool live,
    required double collapse,
  }) {
    final skin = context.skin;
    final List<String> notes;
    Widget child;
    switch (role) {
      case TileRole.history:
        final played = _room.played
            .where((p) => p.entry.id == e.id)
            .firstOrNull;
        final (detail, note) = played == null
            ? ('played', 'Played')
            : playedText(played, self: widget.self);
        notes = [note];
        child = _polled(
          e,
          effects: live,
          builder: (context, _, _) => skin.queueTile(
            context,
            QueueTileData(
              entry: e,
              role: role,
              flash: flash,
              detail: detail,
              part: part,
            ),
          ),
        );
      case TileRole.playing:
        notes = _notes(e);
        child = _playing(e, effects: live, part: part, collapse: collapse);
      case TileRole.queued:
        final at = due[e.id];
        final clock = at == null ? null : _clockText(at);
        notes = _notes(e, dueAt: clock);
        final i = widget.choreographer.view.queue.indexWhere(
          (q) => q.id == e.id,
        );
        child = _polled(
          e,
          effects: live,
          builder: (context, poll, failed) => skin.queueTile(
            context,
            QueueTileData(
              entry: e,
              role: role,
              flash: flash,
              part: part,
              position: i < 0 ? null : i + 1,
              detail: e.track.durationMs > 0
                  ? formatClock(e.track.durationMs)
                  : null,
              skipping: _skipping.contains(e.id),
              poll: poll,
              voteFailed: failed,
              avatarAnchor: live ? fxAvatar(e.id) : null,
              roomy: true,
            ),
          ),
        );
    }
    if (!live) {
      return IgnorePointer(
        child: ExcludeSemantics(
          child: OverflowBox(
            alignment: Alignment.topCenter,
            minHeight: 0,
            maxHeight: double.infinity,
            child: child,
          ),
        ),
      );
    }
    final v = role == TileRole.history || widget.view.status != LinkStatus.live
        ? VoteOptions.none
        : _votes(e);
    child = VoteSwipe(
      key: ValueKey('swipe-${e.id}'),
      keep: v.keep,
      skip: v.skip || v.start,
      target: e.hasPoll() ? pollIdentity(e.poll) : null,
      onVote: (choice) => _vote(e, choice),
      child: child,
    );
    final chrome = QueueTileChrome(
      key: ValueKey('chrome-${e.id}'),
      notes: notes,
      moreAlignment: role == TileRole.playing || e.dedication.isNotEmpty
          ? Alignment.topRight
          : Alignment.centerRight,
      quiet: pollRunning(e),
      onMenu: (at) => _menu(at, e, role, notes),
      child: OverflowBox(
        alignment: Alignment.topCenter,
        minHeight: 0,
        maxHeight: double.infinity,
        fit: collapse > 0 ? OverflowBoxFit.deferToChild : OverflowBoxFit.max,
        child: role == TileRole.queued && e.dedication.isNotEmpty
            ? SizeReporter(onHeight: (h) => _sized(e.id, h), child: child)
            : child,
      ),
    );
    if (role != TileRole.playing) return chrome;
    return topAligned(
      collapse,
      GestureDetector(
        key: const Key('now-playing-strip'),
        behavior: HitTestBehavior.translucent,
        onTap: collapse <= 0
            ? null
            : () => _scroll.animateTo(
                0,
                duration: MotionScope.of(context).profile.standard,
                curve: MotionScope.of(context).profile.move,
              ),
        child: chrome,
      ),
    );
  }

  void _sized(String id, double height) {
    if (!mounted) return;
    final was = _commented[id];
    if (was != null && (was - height).abs() <= .5) return;
    setState(() {
      _commented[id] = height;
      _extentsVersion++;
    });
  }

  @override
  Widget build(BuildContext context) {
    final skin = context.skin;
    final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
    final now = _serverNow;
    _watchDeadline(now);
    final due = now == null ? const <String, int>{} : dueTimes(_room, now);
    final nowPlaying = _room.nowPlaying;
    final empty = _room.queue.where((e) => e.id != nowPlaying?.id).isEmpty;
    final queued = skin.roomQueuedExtent * scale;
    final polled = queued + skin.pollControlsExtent * scale;
    return Stack(
      key: _stackKey,
      children: [
        NotificationListener<ScrollMetricsNotification>(
          onNotification: (_) {
            _onScroll();
            return false;
          },
          child: ClipRect(
            clipper: _PinClip(_pinnedNow, skin.pinnedTopInset),
            child: ListView(
              controller: _scroll,
              padding: widget.padding,
              children: [
                if (nowPlaying == null)
                  NowPlaying(
                    entry: null,
                    transport: _room.paused ? _status() : null,
                  ),
                ChoreographedQueue(
                  choreographer: widget.choreographer,
                  historyLimit: playedLimit,
                  gap: 0,
                  historyExtent: skin.tileExtent(TileRole.history) * scale,
                  queuedExtent: queued,
                  playingExtent: skin.tileExtent(TileRole.playing) * scale,
                  extentOf: (e, role) => role == TileRole.history
                      ? null
                      : role == TileRole.playing
                      ? _playingExtents[e.id]
                      : e.dedication.isNotEmpty && _commented[e.id] != null
                      ? _commented[e.id]
                      : pollRunning(e)
                      ? polled
                      : null,
                  extentsVersion: _extentsVersion,
                  queueHeader: _UpNext(empty: empty),
                  queueHeaderExtent: (empty ? 88 : 40) * scale,
                  playingSlot: _slot,
                  pinOffset: _pinOffset,
                  builder: (context, e, role, flash) =>
                      _tile(context, e, role, flash, due: due),
                  layerBuilder: (context, e, role, layer, pinned, flash) =>
                      _layer(context, e, role, layer, pinned, flash, due: due),
                ),
              ],
            ),
          ),
        ),
        if (nowPlaying != null) _measure(nowPlaying),
        if (_room.queue.where((e) => e.id != nowPlaying?.id).firstOrNull
            case final next?)
          _measure(next),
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
              final was = _playingExtents[e.id];
              if (was != null && (h - was).abs() <= .5) return;
              setState(() {
                _playingExtents[e.id] = h;
                _playingExtents.removeWhere(
                  (id, _) =>
                      id != _room.nowPlaying?.id &&
                      !_room.queue.any((q) => q.id == id),
                );
                _extentsVersion++;
              });
            },
            child: _playing(e, effects: false),
          ),
        ),
      ),
    ),
  );
}

class _UpNext extends StatelessWidget {
  const _UpNext({required this.empty});

  final bool empty;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    mainAxisSize: MainAxisSize.min,
    children: [
      const SectionLabel('Up next'),
      if (empty) const ListTile(dense: true, title: Text('The queue is empty')),
    ],
  );
}

class _PinClip extends CustomClipper<Rect> {
  _PinClip(this.pinned, this.inset) : super(reclip: pinned);

  final ValueListenable<bool> pinned;
  final double inset;

  @override
  Rect getClip(Size size) => Rect.fromLTRB(
    0,
    pinned.value ? math.min(inset, size.height) : 0,
    size.width,
    size.height,
  );

  @override
  bool shouldReclip(_PinClip old) => old.pinned != pinned || old.inset != inset;
}
