import 'dart:async';

import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

import '../../domain/choreography.dart';
import '../../fx/fx_cue.dart';
import '../../fx/fx_host.dart';
import '../../motion/queue_choreographer.dart';
import '../../protocol/protocol.dart';
import '../../skin/skin_scope.dart';

/// Requests that arrived live in [c] and were never shown before; fillers,
/// catch-ups and entries coming back into view get no comet.
List<QueueEntry> freshRequests(
  Choreography c,
  Set<String> seen, {
  int max = 3,
}) {
  final byId = {
    for (final e in [?c.view.nowPlaying, ...c.view.queue]) e.id: e,
  };
  return [
    for (final op in c.ops)
      if (op is InsertOp && !op.historical)
        if (byId[op.id] case final e?)
          if (e.requestedByUserId.isNotEmpty && !seen.contains(e.id)) e,
  ].take(max).toList();
}

/// [box]'s global rect, cut to the nearest clip above it.
Rect? visibleRect(BuildContext? context) {
  final box = context?.findRenderObject();
  if (box is! RenderBox || !box.attached || !box.hasSize) return null;
  var rect = box.localToGlobal(Offset.zero) & box.size;
  for (RenderObject? r = box.parent; r != null; r = r.parent) {
    if (r is RenderClipRect && r.hasSize) {
      final clip = MatrixUtils.transformRect(
        r.getTransformTo(null),
        Offset.zero & r.size,
      );
      return rect.intersect(clip);
    }
  }
  return rect;
}

/// Plays a queue's live moments on the FX layer: poll bursts, keeps and
/// comets that fly each new request to its tile.
mixin QueueFx<T extends StatefulWidget> on State<T> {
  static const _stagger = Duration(milliseconds: 140);

  QueueChoreographer get fxChoreographer;

  /// False while the queue is hidden (another tab), so nothing plays.
  bool get fxActive => true;

  /// Where comets start when no request button is on screen.
  FxPoint? get fxCometSource;

  /// The visible queue, in global coordinates; landings stay inside it.
  Rect? get fxViewport;

  final _seen = <String>{};
  final _avatars = <String, GlobalKey>{};
  final _timers = <Timer>{};
  QueueChoreographer? _listening;

  void fxListen() {
    if (identical(_listening, fxChoreographer)) return;
    _listening?.removeListener(_pushed);
    _listening = fxChoreographer..addListener(_pushed);
    _remember(fxChoreographer.view);
  }

  void fxDispose() {
    _listening?.removeListener(_pushed);
    _cancel();
  }

  /// The avatar key for a queued tile, so its comet can find it.
  GlobalKey fxAvatar(String id) =>
      _avatars[id] ??= GlobalKey(debugLabel: 'avatar-$id');

  void fxBurst(FxPoint at, void Function(Offset global) fallback) {
    final bus = FxScope.busOf(context);
    if (bus == null) return fallback(at.at);
    bus.emit(
      WinBurst(
        at.at,
        context.skin.voteColour(context.tokens, keep: false),
        scale: at.scale,
      ),
    );
  }

  void fxKept(FxPoint at) =>
      FxScope.busOf(context)?.emit(Confetti(at.at, scale: at.scale));

  void _cancel() {
    for (final t in _timers) {
      t.cancel();
    }
    _timers.clear();
  }

  void _remember(QueueView view) {
    for (final e in [?view.nowPlaying, ...view.queue]) {
      _seen
        ..remove(e.id)
        ..add(e.id);
    }
    while (_seen.length > 400) {
      _seen.remove(_seen.first);
    }
    if (_avatars.length > 100) {
      final shown = {for (final e in view.queue) e.id};
      _avatars.removeWhere((id, _) => !shown.contains(id));
    }
  }

  void _pushed() {
    if (!mounted) return;
    final q = fxChoreographer;
    if (!q.live) _cancel();
    final fresh = q.live && fxActive
        ? freshRequests(q.current, _seen)
        : const <QueueEntry>[];
    _remember(q.view);
    if (fresh.isEmpty || FxScope.busOf(context) == null) return;
    SchedulerBinding.instance.addPostFrameCallback((_) {
      for (final (i, e) in fresh.indexed) {
        late final Timer timer;
        timer = Timer(_stagger * i, () {
          _timers.remove(timer);
          _launch(e);
        });
        _timers.add(timer);
      }
    });
  }

  Offset? _target(String id) {
    if (!mounted || !fxActive) return null;
    final at = FxPoint.of(_avatars[id]?.currentContext)?.at;
    final view = fxViewport?.deflate(12);
    if (at == null || view == null || view.isEmpty) return at;
    return Offset(
      at.dx.clamp(view.left, view.right),
      at.dy.clamp(view.top, view.bottom),
    );
  }

  void _launch(QueueEntry e) {
    if (!mounted || !fxActive) return;
    final bus = FxScope.busOf(context);
    final from = FxScope.anchor(context, 'request') ?? fxCometSource;
    if (bus == null || from == null || _target(e.id) == null) return;
    final scale = FxPoint.of(_avatars[e.id]?.currentContext)?.scale ?? 1;
    bus.emit(
      Comet(
        from: from.at,
        target: () => _target(e.id),
        scale: scale,
        onArrive: e.dedication.isEmpty
            ? null
            : (at) {
                if (mounted && fxActive) {
                  FxScope.busOf(context)?.emit(Hearts(at, scale: scale));
                }
              },
      ),
    );
  }
}
