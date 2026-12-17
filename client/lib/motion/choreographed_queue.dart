import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../domain/choreography.dart';
import '../protocol/protocol.dart';
import 'motion_profile.dart';
import 'motion_scope.dart';
import 'retarget.dart';

enum TileRole { history, playing, queued }

typedef QueueTileBuilder = Widget Function(
  BuildContext context,
  QueueEntry entry,
  TileRole role,
  double flash,
);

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
  _Tile(this.entry, this.role, MotionContext m, double y, double height)
    : y = Retarget(y, clock: m.clock, codec: const DoubleVector()),
      height = Retarget(height, clock: m.clock, codec: const DoubleVector()),
      opacity = Retarget(0.0, clock: m.clock, codec: const DoubleVector()),
      scale = Retarget(1.0, clock: m.clock, codec: const DoubleVector()),
      flash = Retarget(0.0, clock: m.clock, codec: const DoubleVector()),
      floor = height;

  QueueEntry entry;
  TileRole role;
  bool exiting = false;

  /// Inserted ahead of existing tiles and still growing into its gap.
  bool opening = false;
  Poll? flashPoll;
  double floor;
  int exitToken = 0;
  final Retarget<double> y, height, opacity, scale, flash;

  Iterable<Retarget<double>> get all => [y, height, opacity, scale, flash];

  void dispose() {
    for (final r in all) {
      r.dispose();
    }
  }
}

class _ChoreographedQueueState extends State<ChoreographedQueue> {
  final _tiles = <String, _Tile>{};
  final _history = <String>[];

  /// Live tile ids in layout order, as last placed.
  var _order = const <String>[];
  late MotionContext _motion;
  Retarget<double>? _total;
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
      _reconcile();
    }
  }

  @override
  void dispose() {
    _total?.dispose();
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

  void _reconcile() =>
      _apply(Choreography(widget.choreographer.view, const []));

  void _rebind() {
    for (final t in _tiles.values) {
      t.dispose();
    }
    _tiles.clear();
    _history.clear();
    _total?.dispose();
    _total = null;
    _apply(Choreography(widget.choreographer.view, const []), initial: true);
  }

  void _reduceNow() {
    final total = _total;
    total?.jumpTo(total.target);
    for (final MapEntry(key: id, value: t) in _tiles.entries.toList()) {
      t.flash.jumpTo(0);
      t.scale.jumpTo(1);
      if (t.exiting) {
        t.y.stop();
        t.height.stop();
        t.opacity.stop();
        t.exiting = false;
        _exit(t, id);
      } else {
        t.y.jumpTo(t.y.target);
        t.height.jumpTo(t.height.target);
      }
    }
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

  _Tile _create(QueueEntry e, TileRole role, double y) {
    final t = _Tile(e, role, _motion, y, _extent(role));
    for (final r in t.all) {
      r.addListener(_changed);
    }
    return _tiles[e.id] = t;
  }

  void _apply(Choreography c, {bool initial = false}) {
    final view = c.view;
    final reduced = _p.reduced;
    final ops = initial ? const <MotionOp>[] : c.ops;

    final byId = {
      for (final e in [?view.nowPlaying, ...view.queue]) e.id: e,
    };
    // An insertion stops clamping once it and the tile below have settled,
    // so later reorders move it freely.
    final settling = _successors();
    for (final MapEntry(key: id, value: t) in _tiles.entries) {
      if (!t.opening || t.y.isAnimating || t.height.isAnimating) continue;
      if (settling[id]?.y.isAnimating ?? false) continue;
      t.opening = false;
    }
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

    final targets = <String, (double, TileRole, QueueEntry?)>{};
    var y = 0.0;
    void place(String id, TileRole role, QueueEntry? e) {
      targets[id] = (y, role, e);
      y += _extent(role) + widget.gap;
    }

    for (final id in _history) {
      place(id, TileRole.history, null);
    }
    if (view.nowPlaying != null) {
      place(view.nowPlaying!.id, TileRole.playing, view.nowPlaying);
    }
    for (final e in view.queue) {
      place(e.id, TileRole.queued, e);
    }

    // An entry inserted ahead of existing tiles starts as a sliver at the
    // current top of the tile it displaces and shows only as much as the
    // gap above its successor has opened (see [_shown]).
    final order = _order = targets.keys.toList();
    final successors = List<_Tile?>.filled(order.length, null);
    _Tile? next;
    for (var i = order.length - 1; i >= 0; i--) {
      successors[i] = next;
      next = _tiles[order[i]] ?? next;
    }
    _Tile? above;
    var index = -1;
    for (final MapEntry(key: id, value: (ty, role, entry)) in targets.entries) {
      index++;
      var t = _tiles[id];
      if (t == null) {
        final animated = !initial && !_p.reduced;
        final successor = animated ? successors[index] : null;
        final displacing = successor != null;
        final clear = !animated
            ? ty
            : successor != null
            ? successor.y.value
            : above == null
            ? ty
            : math.max(ty, above.y.value + above.height.value + widget.gap);
        t = above = _create(entry!, role, clear);
        if (clear != ty) {
          t.y.animateTo(ty, duration: _p.standard, curve: _p.move);
        }
        if (displacing) {
          t.opening = true;
          t.height.jumpTo(0);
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
      above = t;
      if (t.exiting) {
        t.exiting = false;
        t.exitToken++;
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
        ty,
        promoted: promoted && !initial,
        historical: c.opFor<PromoteOp>(id)?.historical ?? true,
      );
    }
    _resize(math.max(0, y - widget.gap), jump: initial);
  }

  void _resize(double total, {required bool jump}) {
    final r = _total ??= Retarget(
      total,
      clock: _motion.clock,
      codec: const DoubleVector(),
    )..addListener(_changed);
    if (jump || _p.reduced) {
      r.jumpTo(total);
    } else if (r.target != total) {
      r.animateTo(total, duration: _p.standard, curve: _p.move);
    }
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

  /// The live tile below each live tile, in layout order.
  Map<String, _Tile> _successors() {
    final next = <String, _Tile>{};
    _Tile? below;
    for (final id in _order.reversed) {
      final t = _tiles[id];
      if (t == null || t.exiting) continue;
      if (below != null) next[id] = below;
      below = t;
    }
    return next;
  }

  /// How much of [t] shows. An inserted tile shows only as much as the gap
  /// opening above its successor allows, so it never overlaps the tiles it
  /// displaces however insertions are timed against their moves.
  double _shown(_Tile t, _Tile? next) {
    final h = math.max(0.0, t.height.value);
    if (!t.opening || next == null) return h;
    return h.clamp(0.0, math.max(0.0, next.y.value - widget.gap - t.y.value));
  }

  void _settle(
    _Tile t,
    double ty, {
    required bool promoted,
    required bool historical,
  }) {
    final p = _p;
    final h = _extent(t.role), o = _opacityOf(t.role);
    t.floor = math.min(t.floor, h);
    if (p.reduced) {
      t.y.jumpTo(ty);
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
    if (t.y.target != ty) {
      t.y.animateTo(ty, duration: p.standard, curve: p.move);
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

  void _exit(
    _Tile t,
    String id, {
    bool votedOff = false,
    bool historical = false,
  }) {
    if (t.exiting) return;
    if (t.opening) {
      // Leave from the size it shows, not the size it was growing towards.
      t.height.jumpTo(_shown(t, _successors()[id]));
      t.opening = false;
    }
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
      t.y.stop();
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
      t.dispose();
      _changed();
    });
  }

  @override
  Widget build(BuildContext context) {
    final tiles = [
      ..._tiles.entries.where((e) => e.value.exiting),
      ..._tiles.entries.where((e) => !e.value.exiting),
    ];
    final next = _successors();
    return SizedBox(
      height: math.max(0, _total?.value ?? 0),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          for (final MapEntry(key: id, value: t) in tiles)
            Positioned(
              key: ValueKey('tile-$id'),
              top: t.y.value,
              left: 0,
              right: 0,
              height: _shown(t, next[id]),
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
