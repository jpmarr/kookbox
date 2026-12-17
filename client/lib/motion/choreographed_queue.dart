import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../domain/choreography.dart';
import '../protocol/protocol.dart';
import 'motion_profile.dart';
import 'motion_scope.dart';
import 'queue_choreographer.dart';
import 'retarget.dart';

enum TileRole { history, playing, queued }

typedef QueueTileBuilder = Widget Function(
  BuildContext context,
  QueueEntry entry,
  TileRole role,
  double flash,
);

/// The room queue as one animated column: history, now playing, queued.
///
/// Layout is a flow: each tile sits below the animated heights (and gaps)
/// of the tiles above it, so insertions grow into place and removals
/// collapse, pushing their neighbours along without ever overlapping them,
/// however events are timed. Anything that would make a tile jump (a
/// reorder, a tile leaving the flow) is absorbed into a per-tile offset that
/// eases back to zero (FLIP); tiles that move together share that offset.
class ChoreographedQueue extends StatefulWidget {
  const ChoreographedQueue({
    super.key,
    required this.choreographer,
    required this.builder,
    this.queuedExtent = 64,
    this.playingExtent = 96,
    this.historyExtent = 35,
    this.historyLimit = 3,
    this.gap = 6,
  });

  final QueueChoreographer choreographer;
  final QueueTileBuilder builder;
  final double queuedExtent, playingExtent, historyExtent, gap;
  final int historyLimit;

  @override
  State<ChoreographedQueue> createState() => _ChoreographedQueueState();
}

class _Tile {
  _Tile(this.entry, this.role, MotionContext m, double height, this.floor)
    : offset = Retarget(0.0, clock: m.clock, codec: const DoubleVector()),
      height = Retarget(height, clock: m.clock, codec: const DoubleVector()),
      opacity = Retarget(0.0, clock: m.clock, codec: const DoubleVector()),
      scale = Retarget(1.0, clock: m.clock, codec: const DoubleVector()),
      flash = Retarget(0.0, clock: m.clock, codec: const DoubleVector());

  QueueEntry entry;
  TileRole role;
  bool exiting = false;

  /// Set for a tile leaving out of the flow (a fade-only exit): it stays
  /// here while it fades and the tiles below close over it.
  double? fixedTop;
  Poll? flashPoll;

  /// The height the content lays out at, so it never squashes while the
  /// tile grows or collapses (it is clipped instead).
  double floor;
  int exitToken = 0;
  final Retarget<double> offset, height, opacity, scale, flash;

  Iterable<Retarget<double>> get all => [offset, height, opacity, scale, flash];

  void dispose() {
    for (final r in all) {
      r.dispose();
    }
  }
}

class _ChoreographedQueueState extends State<ChoreographedQueue> {
  final _tiles = <String, _Tile>{};
  final _history = <String>[];

  /// Tile ids in flow order: live tiles in layout order, with tiles
  /// collapsing in place kept after the tile they followed.
  var _flow = <String>[];

  /// Tops as they were when the current [_apply] began.
  Map<String, double>? _before;

  /// Tops as last built.
  Map<String, double> _drawn = const {};
  late MotionContext _motion;
  bool _started = false;

  MotionProfile get _p => _motion.profile;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final wasReduced = _started && _p.reduced;
    final oldClock = _started ? _motion.clock : null;
    _motion = MotionScope.of(context);
    if (_started && !identical(oldClock, _motion.clock)) {
      _rebind();
    } else if (!_started) {
      _started = true;
      widget.choreographer.addListener(_onPush);
      _apply(widget.choreographer.current, initial: true);
    } else if (_p.reduced && !wasReduced) {
      _reduceNow();
    }
  }

  @override
  void didUpdateWidget(ChoreographedQueue old) {
    super.didUpdateWidget(old);
    if (!identical(old.choreographer, widget.choreographer)) {
      old.choreographer.removeListener(_onPush);
      widget.choreographer.addListener(_onPush);
      _history.clear();
      _reconcile();
    } else if (old.queuedExtent != widget.queuedExtent ||
        old.playingExtent != widget.playingExtent ||
        old.historyExtent != widget.historyExtent ||
        old.historyLimit != widget.historyLimit ||
        old.gap != widget.gap) {
      // New extents and gap already apply, so start from what was drawn.
      _reconcile(from: _drawn);
    }
  }

  @override
  void dispose() {
    widget.choreographer.removeListener(_onPush);
    for (final t in _tiles.values) {
      t.dispose();
    }
    super.dispose();
  }

  void _onPush() {
    _apply(widget.choreographer.current);
    _changed();
  }

  void _reconcile({Map<String, double>? from}) =>
      _apply(Choreography(widget.choreographer.view, const []), from: from);

  void _rebind() {
    for (final t in _tiles.values) {
      t.dispose();
    }
    _tiles.clear();
    _history.clear();
    _flow = [];
    _apply(Choreography(widget.choreographer.view, const []), initial: true);
  }

  void _reduceNow() {
    final tops = _tops();
    for (final MapEntry(key: id, value: t) in _tiles.entries.toList()) {
      t.flash.jumpTo(0);
      t.scale.jumpTo(1);
      t.offset.jumpTo(0);
      if (t.exiting) {
        t.height.stop();
        t.opacity.stop();
        t.exiting = false;
        _exit(t, id, top: tops[id]);
      } else {
        t.height.jumpTo(t.height.target);
      }
    }
    _flow.removeWhere((id) => _tiles[id]?.fixedTop != null);
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  double _extent(TileRole role) => switch (role) {
    TileRole.history => widget.historyExtent,
    TileRole.playing => widget.playingExtent,
    TileRole.queued => widget.queuedExtent,
  };

  double _contentExtent(_Tile t) => math.max(t.floor, t.height.value);

  double _opacityOf(TileRole role) => role == TileRole.history ? .5 : 1;

  /// The room a tile takes in the flow. Its gap scales with its height, so
  /// a tile growing from or collapsing to nothing opens or closes its gap
  /// smoothly too.
  double _span(_Tile t) {
    final h = math.max(0.0, t.height.value);
    return h + widget.gap * (h / _extent(t.role)).clamp(0.0, 1.0);
  }

  /// The height of the flow itself, without movement offsets or tiles
  /// fading out of it, so reorders never change the scroll extent.
  double _flowExtent() {
    var y = 0.0, trailing = 0.0;
    for (final id in _flow) {
      final t = _tiles[id];
      if (t == null || t.fixedTop != null) continue;
      final h = math.max(0.0, t.height.value);
      y += _span(t);
      trailing = _span(t) - h;
    }
    return y - trailing;
  }

  /// Every tile's top as it is drawn now.
  Map<String, double> _tops() {
    final tops = <String, double>{};
    var y = 0.0;
    for (final id in _flow) {
      final t = _tiles[id];
      if (t == null || t.fixedTop != null) continue;
      tops[id] = y + t.offset.value;
      y += _span(t);
    }
    for (final MapEntry(key: id, value: t) in _tiles.entries) {
      if (t.fixedTop case final top?) tops[id] = top;
    }
    return tops;
  }

  _Tile _create(QueueEntry e, TileRole role, double height) {
    final t = _Tile(e, role, _motion, height, _extent(role));
    for (final r in t.all) {
      r.addListener(_changed);
    }
    return _tiles[e.id] = t;
  }

  void _apply(
    Choreography c, {
    bool initial = false,
    Map<String, double>? from,
  }) {
    final before = _before = from ?? _tops();
    try {
      _place(c, initial: initial);
    } finally {
      _before = null;
    }
    // Keep every tile where it is drawn now, then ease away the difference
    // its new place in the flow makes.
    final after = _tops();
    final fresh = <_Tile>[];
    for (final id in _flow) {
      final t = _tiles[id]!;
      final from = before[id];
      if (t.fixedTop != null) continue;
      if (from == null) {
        fresh.add(t);
        continue;
      }
      if (initial || _p.reduced) {
        t.offset.jumpTo(0);
        fresh.clear();
        continue;
      }
      final d = from - after[id]!;
      if (d.abs() >= 1e-6) {
        t.offset.jumpTo(t.offset.value + d);
        t.offset.animateTo(0, duration: _p.standard, curve: _p.move);
      }
      // New tiles just above move with the tile they precede, so a gap
      // opening among tiles that shift together opens where they are.
      for (final n in fresh) {
        n.offset.jumpTo(t.offset.value);
        n.offset.animateTo(0, duration: _p.standard, curve: _p.move);
      }
      fresh.clear();
    }
  }

  void _place(Choreography c, {required bool initial}) {
    final view = c.view;
    final reduced = _p.reduced;
    final ops = initial ? const <MotionOp>[] : c.ops;

    final byId = {
      for (final e in [?view.nowPlaying, ...view.queue]) e.id: e,
    };
    for (final op in ops) {
      final t = _tiles[op.id];
      switch (op) {
        case RetireOp() when t != null && !t.exiting:
          t.role = TileRole.history;
          if (reduced) {
            t.scale.jumpTo(1);
          } else {
            t.scale
              ..stop()
              ..animateTo(1, duration: _p.standard, curve: _p.move);
          }
          _history.add(op.id);
          if (op.votedOff && !reduced) _flash(t, 1);
        case PromoteOp() when t != null && !t.exiting:
          t.role = TileRole.playing;
        case PollEndedOp() when t != null && !reduced:
          t.entry = byId[op.id] ?? t.entry;
          _flash(t, op.votedOff ? 1 : .35);
        case CollapseOp() when t != null:
          _exit(t, op.id, votedOff: op.votedOff, historical: op.historical);
        default:
      }
    }

    final reconciling =
        !initial && (ops.isEmpty || ops.any((o) => o.historical));
    while (_history.length > widget.historyLimit) {
      final id = _history.removeAt(0);
      final t = _tiles[id];
      if (t != null) _exit(t, id, historical: reconciling);
    }
    final live = {
      ...?(view.nowPlaying == null ? null : [view.nowPlaying!.id]),
      for (final e in view.queue) e.id,
    };
    _history.removeWhere((id) => live.contains(id));
    for (final MapEntry(key: id, value: t) in _tiles.entries.toList()) {
      if (t.exiting || live.contains(id) || _history.contains(id)) continue;
      _exit(t, id, historical: reconciling);
    }

    final layout = <(String, TileRole, QueueEntry?)>[
      for (final id in _history) (id, TileRole.history, null),
      if (view.nowPlaying case final np?) (np.id, TileRole.playing, np),
      for (final e in view.queue) (e.id, TileRole.queued, e),
    ];
    _flow = _reflow([for (final (id, _, _) in layout) id]);

    final animated = !initial && !reduced;
    for (final (id, role, entry) in layout) {
      var t = _tiles[id];
      if (t == null) {
        t = _create(entry!, role, animated ? 0 : _extent(role));
        if (animated) {
          t.height.animateTo(
            _extent(role),
            duration: _p.standard,
            curve: _p.move,
          );
        }
        _enter(
          t,
          initial: initial,
          historical: c.opFor<MotionOp>(id)?.historical ?? true,
        );
        continue;
      }
      if (t.exiting) {
        t.exiting = false;
        t.exitToken++;
        t.fixedTop = null;
        t.floor = _extent(role);
        t.scale.animateTo(1, duration: _p.standard, curve: _p.move);
      }
      if (entry != null) {
        t.entry = entry;
        final flashed = t.flashPoll;
        if (flashed != null && (!entry.hasPoll() || entry.poll != flashed)) {
          t.flashPoll = null;
          t.flash.jumpTo(0);
        }
      }
      final promoted = t.role != role || c.opFor<PromoteOp>(id) != null;
      t.role = role;
      _settle(
        t,
        promoted: promoted && !initial,
        historical: c.opFor<PromoteOp>(id)?.historical ?? true,
      );
    }
  }

  /// The flow for live tiles in [order]: each tile collapsing in place
  /// stays after the live tile it followed.
  List<String> _reflow(List<String> order) {
    final live = order.toSet();
    final trailing = <String?, List<String>>{};
    String? anchor;
    for (final id in _flow) {
      final t = _tiles[id];
      if (t == null) continue;
      if (live.contains(id)) {
        anchor = id;
      } else if (t.exiting && t.fixedTop == null) {
        (trailing[anchor] ??= []).add(id);
      }
    }
    return [
      ...?trailing[null],
      for (final id in order) ...[id, ...?trailing[id]],
    ];
  }

  void _enter(_Tile t, {required bool initial, required bool historical}) {
    final target = _opacityOf(t.role);
    if (initial) {
      t.opacity.jumpTo(target);
      return;
    }
    t.opacity.animateTo(
      target,
      duration: _p.reduced ? _p.fade : _p.standard,
      curve: _p.fadeCurve,
      keepVelocity: false,
    );
    if (_p.reduced || historical) return;
    t.scale.jumpTo(.6);
    t.scale.animateTo(1, duration: _p.standard, curve: _p.enter);
  }

  void _settle(_Tile t, {required bool promoted, required bool historical}) {
    final p = _p;
    final h = _extent(t.role), o = _opacityOf(t.role);
    t.floor = math.min(t.floor, h);
    if (p.reduced) {
      t.height.jumpTo(h);
      t.scale.jumpTo(1);
      if (t.opacity.target != o) {
        t.opacity.animateTo(
          o,
          duration: p.fade,
          curve: p.fadeCurve,
          keepVelocity: false,
        );
      }
      return;
    }
    if (t.opacity.target != o) {
      t.opacity.animateTo(o, duration: p.standard, curve: p.fadeCurve);
    }
    if (t.height.target == h) return;
    final grows = t.role == TileRole.playing;
    final done = t.height.animateTo(h, duration: p.standard, curve: p.move);
    if (!promoted || historical || !grows) return;
    final gen = t.height.generation;
    done.then((ok) {
      if (!ok || t.exiting || t.role != TileRole.playing) return;
      if (t.height.generation != gen) return;
      final s = t.scale;
      s.animateTo(1.06, duration: p.toggle, curve: p.promote).then((ok) {
        if (ok &&
            !t.exiting &&
            t.role == TileRole.playing &&
            s.target == 1.06) {
          s.animateTo(1, duration: p.standard, curve: p.settle);
        }
      });
    });
  }

  void _flash(_Tile t, double amount) {
    t.flashPoll = t.entry.hasPoll() ? t.entry.poll : null;
    final f = t.flash;
    f.animateTo(amount, duration: _p.toggle, curve: _p.fadeCurve).then((ok) {
      if (ok && f.target == amount) {
        f.animateTo(0, duration: _p.poll, curve: _p.fadeCurve);
      }
    });
  }

  /// Removes a tile: live removals collapse in the flow; fade-only ones
  /// (reduced motion, reconciling a snapshot) leave the flow and fade where
  /// they are drawn, at [top] or the top they had when the pass began.
  void _exit(
    _Tile t,
    String id, {
    bool votedOff = false,
    bool historical = false,
    double? top,
  }) {
    if (t.exiting) return;
    t.exiting = true;
    final token = ++t.exitToken;
    _history.remove(id);
    final p = _p;
    final fadeOnly = p.reduced || historical;
    final duration = fadeOnly ? p.fade : (votedOff ? p.poll : p.standard);
    if (votedOff && !p.reduced) _flash(t, 1);
    final faded = t.opacity.animateTo(
      0,
      duration: duration,
      curve: p.fadeCurve,
      keepVelocity: !fadeOnly,
    );
    final Future<bool> gone;
    if (fadeOnly) {
      t.fixedTop = top ?? (_before ?? _tops())[id] ?? 0;
      t.offset.stop();
      t.height.stop();
      t.scale.stop();
      gone = faded;
    } else {
      t.scale.animateTo(.9, duration: duration, curve: p.move);
      gone = t.height.animateTo(0, duration: duration, curve: p.move);
    }
    gone.then((_) {
      if (!mounted || !t.exiting || t.exitToken != token) return;
      if (!identical(_tiles[id], t)) return;
      _tiles.remove(id);
      _flow.remove(id);
      t.dispose();
      _changed();
    });
  }

  @override
  Widget build(BuildContext context) {
    final tops = _drawn = _tops();
    final extent = _flowExtent();
    final tiles = [
      ..._tiles.entries.where((e) => e.value.exiting),
      ..._tiles.entries.where((e) => !e.value.exiting),
    ];
    return SizedBox(
      height: extent,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          for (final MapEntry(key: id, value: t) in tiles)
            Positioned(
              key: ValueKey('tile-$id'),
              top: tops[id],
              left: 0,
              right: 0,
              height: math.max(0, t.height.value),
              child: IgnorePointer(
                ignoring: t.exiting || t.opacity.value < .5,
                child: Opacity(
                  opacity: t.opacity.value.clamp(0, 1),
                  child: Transform.scale(
                    scale: math.max(0, t.scale.value),
                    child: ClipRect(
                      child: OverflowBox(
                        alignment: Alignment.topCenter,
                        minHeight: 0,
                        maxHeight: _contentExtent(t),
                        child: SizedBox(
                          height: _contentExtent(t),
                          child: widget.builder(
                            context,
                            t.entry,
                            t.role,
                            t.flash.value.clamp(0, 1),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
