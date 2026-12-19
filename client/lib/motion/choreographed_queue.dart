import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../domain/choreography.dart';
import '../protocol/protocol.dart';
import 'content_morph.dart';
import 'easing.dart';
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

/// [ghost] is [content] drawn only for show: no effects, input or semantics.
enum TileLayer { surface, content, ghost, extras }

typedef QueueLayerBuilder = Widget Function(
  BuildContext context,
  QueueEntry entry,
  TileRole role,
  TileLayer layer,
  bool pinned,
  double flash,
);

/// Tiles flow below the animated heights above them; jumps (reorders, tiles
/// leaving the flow) ease out through per-tile offsets (FLIP).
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
    this.queueHeader,
    this.queueHeaderExtent = 0,
    this.playingSlot,
    this.extentOf,
    this.extentsVersion = 0,
    this.pinOffset,
    this.pinLimit = double.infinity,
    this.layerBuilder,
  });

  final QueueChoreographer choreographer;
  final QueueTileBuilder builder;
  final double queuedExtent, playingExtent, historyExtent, gap;
  final int historyLimit;

  /// Sits in the flow above the first queued tile, or at the end without one.
  final Widget? queueHeader;
  final double queueHeaderExtent;

  /// Receives the playing tile's top and height in the flow after each frame.
  final ValueNotifier<(double, double)?>? playingSlot;

  /// Overrides the role's extent for one entry; read again whenever it changes.
  final double? Function(QueueEntry entry, TileRole role)? extentOf;

  /// Bump when [extentOf] answers differently without a room change.
  final int extentsVersion;

  /// The scroll position relative to the queue's top; the playing tile sticks there.
  final ValueListenable<double>? pinOffset;

  /// How much of a pinned tile stays in view; a taller tile scrolls its top away.
  final double pinLimit;

  /// Enables the track-change morph under a still now-playing frame.
  final QueueLayerBuilder? layerBuilder;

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

  /// Where a fade-only exit stays while the flow closes over it.
  double? fixedTop;
  Poll? flashPoll;

  /// Content layout height: the tile clips rather than squashes.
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

class _Geometry {
  const _Geometry(this.tops, this.heights, this.headerTop, this.extent);

  final Map<String, double> tops, heights;
  final double headerTop, extent;
}

class _Advance {
  _Advance({
    required this.from,
    required this.to,
    required this.start,
    required this.end,
    required this.u,
    required this.reduced,
    required this.leaving,
    (double, double)? slot,
  }) : slot = slot ?? (start.tops[from]!, start.heights[from]!) {
    if (reduced) return;
    playing.partner = played..partner = playing;
    queued.partner = promoted..partner = queued;
  }

  final String from, to;
  _Geometry start;
  final (double, double) slot;
  _Geometry end;
  final Retarget<double> u;
  final bool reduced;
  Set<String> leaving;
  final late = <String>{};
  final playing = MorphGroup(), played = MorphGroup();
  final queued = MorphGroup(), promoted = MorphGroup();
}

class _Extras {
  const _Extras(this.entry, this.height, this.opacity);

  final QueueEntry entry;
  final double height, opacity;
}

double _seg(double u, double a, double b) =>
    ((u - a) / (b - a)).clamp(0.0, 1.0);

double _lerp(double a, double b, double t) => a + (b - a) * t;

class _ChoreographedQueueState extends State<ChoreographedQueue> {
  final _tiles = <String, _Tile>{};
  final _history = <String>[];

  /// Collapsing tiles stay after the live tile they followed.
  var _flow = <String>[];

  Map<String, double>? _before;

  Map<String, double> _drawn = const {};
  late MotionContext _motion;
  bool _started = false;
  _Advance? _adv;
  bool _advancing = false;
  _Geometry? _visible;
  (double, double)? _frameDrawn;
  Map<String, double> _leaveTops = const {};

  MotionProfile get _p => _motion.profile;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final wasReduced = _started && _p.reduced;
    final oldClock = _started ? _motion.clock : null;
    final next = MotionScope.of(context);
    if (_started && next != _motion) _commit();
    _motion = next;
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
      _commit();
      old.choreographer.removeListener(_onPush);
      widget.choreographer.addListener(_onPush);
      _history.clear();
      _reconcile();
    } else if (old.queuedExtent != widget.queuedExtent ||
        old.playingExtent != widget.playingExtent ||
        old.historyExtent != widget.historyExtent ||
        old.historyLimit != widget.historyLimit ||
        old.gap != widget.gap ||
        old.queueHeaderExtent != widget.queueHeaderExtent ||
        old.extentsVersion != widget.extentsVersion) {
      if (_adv case final adv?) {
        _land();
        _retarget(adv, _visible ?? adv.start);
        return;
      }
      // The new extents already apply; start from what was drawn.
      _reconcile(from: _drawn);
    }
  }

  @override
  void dispose() {
    widget.choreographer.removeListener(_onPush);
    _adv?.u.dispose();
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

  double _extent(TileRole role, QueueEntry entry) =>
      widget.extentOf?.call(entry, role) ??
      switch (role) {
        TileRole.history => widget.historyExtent,
        TileRole.playing => widget.playingExtent,
        TileRole.queued => widget.queuedExtent,
      };

  double _contentExtent(_Tile t) => math.max(t.floor, t.height.value);

  /// The gap scales with height, so it opens and closes with the tile.
  double _span(_Tile t) {
    final h = math.max(0.0, t.height.value);
    return h + widget.gap * (h / _extent(t.role, t.entry)).clamp(0.0, 1.0);
  }

  double get _headerExtent =>
      widget.queueHeader == null ? 0 : widget.queueHeaderExtent;

  /// Ignores offsets and fading tiles, so reorders keep the scroll extent.
  double _flowExtent() {
    var y = 0.0, trailing = 0.0;
    var header = false;
    for (final id in _flow) {
      final t = _tiles[id];
      if (t == null || t.fixedTop != null) continue;
      if (!header && t.role == TileRole.queued) {
        header = true;
        y += _headerExtent;
      }
      final h = math.max(0.0, t.height.value);
      y += _span(t);
      trailing = _span(t) - h;
    }
    return header ? y - trailing : y - trailing + _headerExtent;
  }

  double _headerTop = 0;

  Map<String, double> _tops() {
    final tops = <String, double>{};
    var y = 0.0;
    double? header;
    for (final id in _flow) {
      final t = _tiles[id];
      if (t == null || t.fixedTop != null) continue;
      if (header == null && t.role == TileRole.queued) {
        header = y;
        y += _headerExtent;
      }
      tops[id] = y + t.offset.value;
      y += _span(t);
    }
    _headerTop = header ?? y;
    for (final MapEntry(key: id, value: t) in _tiles.entries) {
      if (t.fixedTop case final top?) tops[id] = top;
    }
    return tops;
  }

  void _publishSlot(Map<String, double> tops) {
    (double, double)? next;
    for (final MapEntry(key: id, value: t) in _tiles.entries) {
      if (t.role == TileRole.playing && !t.exiting && tops[id] != null) {
        next = (tops[id]!, math.max(0, t.height.value));
      }
    }
    _publish(next);
  }

  void _publishFrame(double top, double height) => _publish((top, height));

  void _publish((double, double)? next) {
    final slot = widget.playingSlot;
    if (slot == null) return;
    if (slot.value == next) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) slot.value = next;
    });
  }

  _Tile _create(QueueEntry e, TileRole role, double height) {
    final t = _Tile(e, role, _motion, height, _extent(role, e));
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
    if (_adv case final adv? when !initial && _absorbs(adv, c)) {
      return _absorb(adv, c);
    }
    final visible = _adv == null ? null : _visible;
    final frame = _frameDrawn;
    _commit();
    if (!initial && widget.layerBuilder != null) {
      if (_advanceIn(c) case (final from, final to)) {
        final drawn = visible != null && visible.tops.containsKey(to);
        return _startAdvance(
          c,
          from,
          to,
          drawn ? visible : _drawnGeometry(),
          frame,
        );
      }
    }
    final before = _before = from ?? visible?.tops ?? _tops();
    try {
      _place(c, initial: initial);
    } finally {
      _before = null;
    }
    // FLIP: keep each tile where it is drawn, then ease out the difference.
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
      // New tiles move with the tile they precede.
      for (final n in fresh) {
        n.offset.jumpTo(t.offset.value);
        n.offset.animateTo(0, duration: _p.standard, curve: _p.move);
      }
      fresh.clear();
    }
  }

  (String, String)? _advanceIn(Choreography c) {
    final retire = c.ops.whereType<RetireOp>().firstOrNull;
    final promote = c.ops.whereType<PromoteOp>().firstOrNull;
    if (retire == null || promote == null) return null;
    if (retire.historical || promote.historical) return null;
    final from = _tiles[retire.id], to = _tiles[promote.id];
    if (from == null || from.exiting || from.role != TileRole.playing) {
      return null;
    }
    if (to == null || to.exiting || to.role != TileRole.queued) return null;
    final history = c.view.history;
    final kept = history.skip(
      math.max(0, history.length - widget.historyLimit),
    );
    if (!kept.any((e) => e.id == retire.id)) return null;
    if (c.view.nowPlaying?.id != promote.id) return null;
    return (retire.id, promote.id);
  }

  /// Whether [c] keeps the same track change, so it can run on.
  bool _absorbs(_Advance adv, Choreography c) {
    if (c.ops.any((o) => o is RetireOp || o is PromoteOp || o.historical)) {
      return false;
    }
    final history = c.view.history;
    return c.view.nowPlaying?.id == adv.to &&
        history
            .skip(math.max(0, history.length - widget.historyLimit))
            .any((e) => e.id == adv.from);
  }

  /// Queue edits mid-change: tiles carry on from where they are drawn.
  void _absorb(_Advance adv, Choreography c) {
    final visible = _visible ?? adv.start;
    final before = _tiles.keys.toSet();
    _leaveTops = visible.tops;
    _advancing = true;
    try {
      _place(c, initial: false);
    } finally {
      _advancing = false;
      _leaveTops = const {};
    }
    _land();
    for (final MapEntry(key: id, value: t) in _tiles.entries) {
      if (before.contains(id) || t.exiting) continue;
      adv.late.add(id);
      t.opacity
        ..jumpTo(0)
        ..animateTo(1, duration: _p.standard, curve: _p.fadeCurve);
    }
    adv.leaving = {
      for (final MapEntry(key: id, value: t) in _tiles.entries)
        if (t.exiting) id,
    };
    _retarget(adv, visible);
  }

  /// Moves the end layout, re-basing the start so no tile jumps.
  void _retarget(_Advance adv, _Geometry visible) {
    final end = adv.end = _endGeometry();
    final g = adv.reduced ? 1.0 : adv.u.value.clamp(0.0, 1.0);
    double rebase(double now, double to) =>
        g >= 1 ? to : (now - g * to) / (1 - g);
    final s = adv.start;
    double? bottom;
    for (final id in _flow) {
      final to = end.tops[id];
      if (to == null) continue;
      final h = end.heights[id]!;
      if (!s.tops.containsKey(id)) {
        final now = bottom == null ? to : bottom + widget.gap;
        s.tops[id] = rebase(now, to);
        s.heights[id] = rebase(0, h);
        bottom = now;
        continue;
      }
      final now = visible.tops[id];
      if (now == null) continue;
      final height = visible.heights[id]!;
      s.tops[id] = rebase(now, to);
      if (id != adv.from && id != adv.to) s.heights[id] = rebase(height, h);
      bottom = now + height;
    }
    adv.start = _Geometry(
      s.tops,
      s.heights,
      s.headerTop,
      rebase(visible.extent, end.extent),
    );
  }

  _Geometry _drawnGeometry() {
    final tops = _tops();
    return _Geometry(
      tops,
      {for (final id in tops.keys) id: math.max(0.0, _tiles[id]!.height.value)},
      _headerTop,
      _flowExtent(),
    );
  }

  _Geometry _endGeometry() {
    final tops = <String, double>{}, heights = <String, double>{};
    var y = 0.0;
    double? header;
    for (final id in _flow) {
      final t = _tiles[id];
      if (t == null || t.exiting) continue;
      if (header == null && t.role == TileRole.queued) {
        header = y;
        y += _headerExtent;
      }
      final h = _extent(t.role, t.entry);
      tops[id] = y;
      heights[id] = h;
      y += h + widget.gap;
    }
    if (header == null) {
      header = y;
      y += _headerExtent;
    }
    if (tops.isNotEmpty) y -= widget.gap;
    return _Geometry(tops, heights, header, y);
  }

  void _startAdvance(
    Choreography c,
    String from,
    String to,
    _Geometry start,
    (double, double)? slot,
  ) {
    _leaveTops = start.tops;
    _advancing = true;
    try {
      _place(c, initial: false);
    } finally {
      _advancing = false;
      _leaveTops = const {};
    }
    _land();
    final leaving = {
      for (final MapEntry(key: id, value: t) in _tiles.entries)
        if (t.exiting) id,
    };
    final u = Retarget(0.0, clock: _motion.clock, codec: const DoubleVector())
      ..addListener(_changed);
    final adv = _adv = _Advance(
      from: from,
      to: to,
      start: start,
      end: _endGeometry(),
      u: u,
      reduced: _p.reduced,
      leaving: leaving,
      slot: slot,
    );
    u.animateTo(1, duration: _p.advance).then((ok) {
      if (ok && identical(_adv, adv)) {
        _commit();
        _changed();
      }
    });
  }

  /// Puts every staying tile at its final size, so only the advance moves.
  void _land() {
    for (final MapEntry(key: id, value: t) in _tiles.entries) {
      if (t.exiting) {
        t.offset.stop();
        t.scale.stop();
        continue;
      }
      final h = _extent(t.role, t.entry);
      t.offset.jumpTo(0);
      t.scale.jumpTo(1);
      t.height.jumpTo(h);
      if (!(_adv?.late.contains(id) ?? false)) t.opacity.jumpTo(1);
      t.floor = h;
      t.fixedTop = null;
    }
  }

  void _commit() {
    final adv = _adv;
    if (adv == null) return;
    _adv = null;
    _visible = null;
    _frameDrawn = null;
    adv.u.dispose();
    for (final id in adv.leaving) {
      final t = _tiles[id];
      if (t == null || !t.exiting) continue;
      _tiles.remove(id);
      _flow.remove(id);
      t.dispose();
    }
  }

  void _place(Choreography c, {required bool initial}) {
    final view = c.view;
    final reduced = _p.reduced;
    final ops = initial ? const <MotionOp>[] : c.ops;

    final byId = {
      for (final e in [...view.history, ?view.nowPlaying, ...view.queue])
        e.id: e,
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
    final history = view.history.sublist(
      math.max(view.history.length - widget.historyLimit, 0),
    );
    _history
      ..clear()
      ..addAll(history.map((e) => e.id));
    final live = {
      ...?(view.nowPlaying == null ? null : [view.nowPlaying!.id]),
      for (final e in view.queue) e.id,
    };
    for (final MapEntry(key: id, value: t) in _tiles.entries.toList()) {
      if (t.exiting || live.contains(id) || _history.contains(id)) continue;
      _exit(t, id, historical: reconciling);
    }

    final layout = <(String, TileRole, QueueEntry)>[
      for (final e in history) (e.id, TileRole.history, e),
      if (view.nowPlaying case final np?) (np.id, TileRole.playing, np),
      for (final e in view.queue) (e.id, TileRole.queued, e),
    ];
    _flow = _reflow([for (final (id, _, _) in layout) id]);

    final animated = !initial && !reduced;
    for (final (id, role, entry) in layout) {
      var t = _tiles[id];
      if (t == null) {
        t = _create(entry, role, animated ? 0 : _extent(role, entry));
        if (animated) {
          t.height.animateTo(
            _extent(role, entry),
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
        t.floor = _extent(role, entry);
        t.scale.animateTo(1, duration: _p.standard, curve: _p.move);
      }
      if (role != TileRole.history) {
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
    if (initial) {
      t.opacity.jumpTo(1);
      return;
    }
    t.opacity.animateTo(
      1,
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
    final h = _extent(t.role, t.entry);
    t.floor = math.min(t.floor, h);
    if (p.reduced) {
      t.height.jumpTo(h);
      t.scale.jumpTo(1);
      if (t.opacity.target != 1) {
        t.opacity.animateTo(
          1,
          duration: p.fade,
          curve: p.fadeCurve,
          keepVelocity: false,
        );
      }
      return;
    }
    if (t.opacity.target != 1) {
      t.opacity.animateTo(1, duration: p.standard, curve: p.fadeCurve);
    }
    if (t.height.target == h) return;
    final grows = t.role == TileRole.playing;
    final done = t.height.animateTo(h, duration: p.standard, curve: p.move);
    if (!promoted || historical || !grows || widget.layerBuilder != null) {
      return;
    }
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
    double? top,
  }) {
    if (t.exiting) return;
    t.exiting = true;
    final token = ++t.exitToken;
    _history.remove(id);
    if (_advancing) {
      if (votedOff && !_p.reduced) _flash(t, 1);
      t.fixedTop = _leaveTops[id] ?? 0;
      final shrink = _p.reduced ? Duration.zero : _p.advance;
      t.height.animateTo(0, duration: shrink);
      t.opacity.animateTo(0, duration: _p.advance, keepVelocity: false);
      return;
    }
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
    if (_adv case final adv?) return _buildAdvance(context, adv);
    final tops = _drawn = _tops();
    final extent = _flowExtent();
    _publishSlot(tops);
    final header = widget.queueHeader;
    bool pins(_Tile t) =>
        widget.pinOffset != null && t.role == TileRole.playing && !t.exiting;
    final tiles = [
      ..._tiles.entries.where((e) => e.value.exiting),
      ..._tiles.entries.where((e) => !e.value.exiting && !pins(e.value)),
      ..._tiles.entries.where((e) => pins(e.value)),
    ];
    return SizedBox(
      height: extent,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          if (header != null)
            Positioned(
              key: const ValueKey('queue-header'),
              top: _headerTop,
              left: 0,
              right: 0,
              height: _headerExtent,
              child: ClipRect(
                child: OverflowBox(
                  alignment: Alignment.topCenter,
                  minHeight: 0,
                  maxHeight: double.infinity,
                  child: header,
                ),
              ),
            ),
          for (final MapEntry(key: id, value: t) in tiles)
            _tile(
              context,
              id,
              t,
              top: tops[id],
              height: math.max(0, t.height.value),
              opacity: t.opacity.value,
              clip: t.exiting || t.height.isAnimating,
              pinned: pins(t),
              extent: extent,
            ),
        ],
      ),
    );
  }

  Widget _tile(
    BuildContext context,
    String id,
    _Tile t, {
    required double? top,
    required double height,
    required double opacity,
    required bool clip,
    required bool pinned,
    required double extent,
  }) => Positioned(
    key: ValueKey('tile-$id'),
    top: top,
    left: 0,
    right: 0,
    height: height,
    child: _pinned(
      pinned,
      top: top ?? 0,
      height: height,
      extent: extent,
      child: IgnorePointer(
        ignoring: t.exiting || opacity < .5,
        child: Opacity(
          opacity: opacity.clamp(0, 1),
          child: Transform.scale(
            scale: math.max(0, t.scale.value),
            // Clip only while resizing, so a settled tile's glow shows.
            child: ClipRect(
              clipBehavior: clip ? Clip.hardEdge : Clip.none,
              child: _sized(
                _contentExtent(t),
                widget.builder(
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
  );

  static Widget _sized(double height, Widget child) => OverflowBox(
    alignment: Alignment.topCenter,
    minHeight: 0,
    maxHeight: height,
    child: SizedBox(height: height, child: child),
  );

  Widget _buildAdvance(BuildContext context, _Advance adv) {
    final p = _p;
    final timing = p.timing;
    final u = adv.u.value.clamp(0.0, 1.0);
    final g = adv.reduced ? 1.0 : u;
    final s = adv.start, e = adv.end;
    double top(String id) => switch ((s.tops[id], e.tops[id])) {
      _ when adv.leaving.contains(id) => _tiles[id]!.fixedTop ?? s.tops[id]!,
      (final a?, final b?) => _lerp(a, b, g),
      (null, final b?) => b,
      _ => 0,
    };
    final order = [
      for (final id in adv.leaving)
        if (_tiles.containsKey(id) && !_flow.contains(id)) id,
      for (final id in _flow)
        if (_tiles.containsKey(id)) id,
    ];
    final next = order
        .skip(order.indexOf(adv.to) + 1)
        .where((id) => e.tops.containsKey(id))
        .firstOrNull;
    double height(String id) {
      final a = s.heights[id], b = e.heights[id];
      if (adv.leaving.contains(id)) return _tiles[id]!.height.value;
      if (b == null) return 0;
      if (a == null) return b;
      if (id != adv.to) return _lerp(a, b, g);
      final grown = _lerp(a, b, p.reveal.transform(g));
      return next == null ? grown : math.min(grown, top(next) - top(id));
    }

    double opacity(String id) {
      final t = _tiles[id]!;
      if (adv.leaving.contains(id) || adv.late.contains(id)) {
        return t.opacity.value;
      }
      return s.tops.containsKey(id) ? 1 : u;
    }

    final slotA = adv.slot;
    final slotB = (e.tops[adv.to]!, e.heights[adv.to]!);
    final ease = KookCurves.outCubic.transform(g);
    final frame = Rect.fromLTWH(
      0,
      slotA.$1 == slotB.$1 ? slotA.$1 : _lerp(slotA.$1, slotB.$1, ease),
      0,
      _lerp(slotA.$2, slotB.$2, ease),
    );
    final extent = _lerp(s.extent, e.extent, g);
    final headerTop = u < .7 ? s.headerTop : e.headerTop;
    _visible = _Geometry(
      {for (final id in order) id: top(id)},
      {for (final id in order) id: math.max(0, height(id))},
      headerTop,
      extent,
    );
    _drawn = _visible!.tops;
    _frameDrawn = (frame.top, frame.height);
    _publishFrame(frame.top, frame.height);

    final extrasOpacity = u < timing.extrasOut
        ? 1 - u / timing.extrasOut
        : _seg(u, timing.extrasIn, 1);
    final extrasFrom = u < timing.extrasIn;
    final extras = _Extras(
      _tiles[extrasFrom ? adv.from : adv.to]!.entry,
      extrasFrom ? slotA.$2 : slotB.$2,
      extrasOpacity,
    );
    final from = _tiles[adv.from]!, to = _tiles[adv.to]!;
    final swap = timing.swap;
    return SizedBox(
      height: extent,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          if (widget.queueHeader case final header?)
            Positioned(
              key: const ValueKey('queue-header'),
              top: headerTop,
              left: 0,
              right: 0,
              height: _headerExtent,
              child: Opacity(
                opacity: u < .7 ? 1 - _seg(u, 0, .3) : _seg(u, .7, 1),
                child: ClipRect(
                  child: OverflowBox(
                    alignment: Alignment.topCenter,
                    minHeight: 0,
                    maxHeight: double.infinity,
                    child: header,
                  ),
                ),
              ),
            ),
          for (final id in order)
            if (id != adv.from && id != adv.to)
              _tile(
                context,
                id,
                _tiles[id]!,
                top: top(id),
                height: math.max(0, height(id)),
                opacity: opacity(id),
                clip: true,
                pinned: false,
                extent: extent,
              ),
          Positioned(
            key: const ValueKey('now-playing-frame'),
            top: frame.top,
            left: 0,
            right: 0,
            height: frame.height,
            child: _decor(_frame(context, to.entry, pinned: false)),
          ),
          _layered(
            context,
            adv.from,
            from,
            top: top(adv.from),
            height: height(adv.from),
            surface: (
              TileRole.history,
              e.heights[adv.from]!,
              adv.reduced
                  ? u
                  : KookCurves.inOutSine.transform(_seg(u, .35, .9)),
            ),
            source: (TileRole.playing, s.heights[adv.from]!, adv.playing),
            target: (TileRole.history, e.heights[adv.from]!, adv.played),
            sourceOpacity: adv.reduced ? 1 - u : 1 - _seg(u, 0, swap),
            targetOpacity: adv.reduced ? u : _seg(u, .6, 1),
            morph: adv.reduced ? null : u,
          ),
          _layered(
            context,
            adv.to,
            to,
            top: top(adv.to),
            height: height(adv.to),
            surface: (
              TileRole.queued,
              s.heights[adv.to]!,
              adv.reduced ? 1 - u : 1 - _seg(u, 0, .18),
            ),
            source: (TileRole.queued, s.heights[adv.to]!, adv.queued),
            target: (TileRole.playing, e.heights[adv.to]!, adv.promoted),
            sourceOpacity: adv.reduced ? 1 - u : 1 - _seg(u, 0, swap),
            targetOpacity: adv.reduced ? u : _seg(u, .5, 1),
            morph: adv.reduced ? null : u,
          ),
          Positioned(
            key: const ValueKey('now-playing-extras'),
            top: frame.bottom - extras.height,
            left: 0,
            right: 0,
            height: extras.height,
            child: _extras(context, extras),
          ),
          if (widget.pinOffset case final offset?)
            Positioned(
              key: const ValueKey('now-playing-pin'),
              top: frame.top,
              left: 0,
              right: 0,
              height: frame.height,
              child: _PinTranslate(
                offset: offset,
                top: frame.top,
                height: frame.height,
                extent: extent,
                limit: widget.pinLimit,
                onlyPinned: true,
                child: _advancePin(context, adv, frame, extras, u, g),
              ),
            ),
        ],
      ),
    );
  }

  Widget _advancePin(
    BuildContext context,
    _Advance adv,
    Rect frame,
    _Extras extras,
    double u,
    double g,
  ) {
    final outgoing = adv.start.heights[adv.from]!;
    Widget copy(String id, double top, double height, double opacity) =>
        Positioned(
          top: top,
          left: 0,
          right: 0,
          height: height,
          child: Opacity(
            opacity: opacity,
            child: widget.layerBuilder!(
              context,
              _tiles[id]!.entry,
              TileRole.playing,
              TileLayer.ghost,
              true,
              0,
            ),
          ),
        );
    return ClipRect(
      child: Stack(
        fit: StackFit.expand,
        children: [
          _decor(_frame(context, _tiles[adv.to]!.entry, pinned: true)),
          if (adv.reduced) ...[
            copy(adv.from, 0, outgoing, 1 - u),
            copy(adv.to, 0, adv.end.heights[adv.to]!, u),
          ] else ...[
            copy(adv.from, -g * outgoing, outgoing, 1),
            copy(adv.to, (1 - g) * outgoing, adv.end.heights[adv.to]!, 1),
          ],
          Positioned(
            top: frame.height - extras.height,
            left: 0,
            right: 0,
            height: extras.height,
            child: _extras(context, extras),
          ),
        ],
      ),
    );
  }

  Widget _frame(
    BuildContext context,
    QueueEntry entry, {
    required bool pinned,
  }) => widget.layerBuilder!(
    context,
    entry,
    TileRole.playing,
    TileLayer.surface,
    pinned,
    0,
  );

  Widget _extras(BuildContext context, _Extras extras) => _decor(
    Opacity(
      opacity: extras.opacity,
      child: OverflowBox(
        alignment: Alignment.bottomCenter,
        minHeight: 0,
        maxHeight: double.infinity,
        child: widget.layerBuilder!(
          context,
          extras.entry,
          TileRole.playing,
          TileLayer.extras,
          false,
          0,
        ),
      ),
    ),
  );

  static Widget _decor(Widget child) =>
      IgnorePointer(child: ExcludeFocus(child: child));

  Widget _layered(
    BuildContext context,
    String id,
    _Tile t, {
    required double top,
    required double height,
    required (TileRole, double, double) surface,
    required (TileRole, double, MorphGroup) source,
    required (TileRole, double, MorphGroup) target,
    required double sourceOpacity,
    required double targetOpacity,
    required double? morph,
  }) {
    final layer = widget.layerBuilder!;
    final flash = t.flash.value.clamp(0.0, 1.0);
    Widget part(
      (TileRole, double, MorphGroup) at,
      TileLayer kind,
      double opacity,
    ) {
      final ghost = kind == TileLayer.ghost;
      Widget child = Opacity(
        opacity: opacity.clamp(0, 1),
        child: MorphScope(
          group: at.$3,
          child: layer(context, t.entry, at.$1, kind, false, flash),
        ),
      );
      child = ghost
          ? _decor(child)
          : IgnorePointer(ignoring: opacity < .5, child: child);
      return Positioned(top: 0, left: 0, right: 0, height: at.$2, child: child);
    }

    return Positioned(
      key: ValueKey('tile-$id'),
      top: top,
      left: 0,
      right: 0,
      height: math.max(0, height),
      child: ClipRect(
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: surface.$2,
              child: _decor(
                Opacity(
                  opacity: surface.$3.clamp(0, 1),
                  child: layer(
                    context,
                    t.entry,
                    surface.$1,
                    TileLayer.surface,
                    false,
                    flash,
                  ),
                ),
              ),
            ),
            part(source, TileLayer.ghost, sourceOpacity),
            part(target, TileLayer.content, targetOpacity),
            if (morph != null)
              Positioned.fill(
                child: IgnorePointer(
                  child: MorphLayer(
                    from: source.$3,
                    to: target.$3,
                    progress: morph,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _pinned(
    bool pins, {
    required double top,
    required double height,
    required double extent,
    required Widget child,
  }) {
    final offset = widget.pinOffset;
    if (offset == null) return child;
    return _PinTranslate(
      offset: pins ? offset : null,
      top: top,
      height: height,
      extent: extent,
      limit: widget.pinLimit,
      child: child,
    );
  }
}

class _PinTranslate extends StatefulWidget {
  const _PinTranslate({
    required this.offset,
    required this.top,
    required this.height,
    required this.extent,
    required this.limit,
    required this.child,
    this.onlyPinned = false,
  });

  final ValueListenable<double>? offset;
  final double top, height, extent, limit;
  final Widget child;

  final bool onlyPinned;

  @override
  State<_PinTranslate> createState() => _PinTranslateState();
}

class _PinTranslateState extends State<_PinTranslate> {
  @override
  void initState() {
    super.initState();
    widget.offset?.addListener(_moved);
  }

  @override
  void didUpdateWidget(_PinTranslate old) {
    super.didUpdateWidget(old);
    if (old.offset != widget.offset) {
      old.offset?.removeListener(_moved);
      widget.offset?.addListener(_moved);
    }
  }

  @override
  void dispose() {
    widget.offset?.removeListener(_moved);
    super.dispose();
  }

  void _moved() => setState(() {});

  @override
  Widget build(BuildContext context) {
    var dy = 0.0;
    if (widget.offset case final offset?) {
      final overhang = math.max(0.0, widget.height - widget.limit);
      dy = (offset.value - overhang - widget.top).clamp(
        0.0,
        math.max(0.0, widget.extent - widget.height - widget.top),
      );
    }
    if (widget.onlyPinned && dy <= 0) return const SizedBox.shrink();
    return Transform.translate(offset: Offset(0, dy), child: widget.child);
  }
}
