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

/// Live requests never shown before: a new entry, or a queued filler someone
/// just requested. Fillers and catch-ups get no comet.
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
      if ((op is InsertOp || op is UpdateOp) && !op.historical)
        if (byId[op.id] case final e?)
          if (e.requestedByUserId.isNotEmpty && !seen.contains(e.id)) e,
  ].take(max).toList();
}

/// [box]'s global rect, cut to the nearest clip above it.
Rect? visibleRect(BuildContext? context) {
  final box = context?.findRenderObject();
  if (box is! RenderBox || !box.attached || !box.hasSize) return null;
  final rect = MatrixUtils.transformRect(
    box.getTransformTo(null),
    Offset.zero & box.size,
  );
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

mixin QueueFx<T extends StatefulWidget> on State<T> {
  static const _stagger = Duration(milliseconds: 140);

  QueueChoreographer get fxChoreographer;

  bool get fxActive => true;

  FxPoint? get fxCometSource;

  Rect? get fxViewport;

  final _seen = <String>{};
  final _avatars = <String, GlobalKey>{};
  final _timers = <Timer>{};
  var _generation = 0;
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

  GlobalKey fxAvatar(String id) =>
      _avatars[id] ??= GlobalKey(debugLabel: 'avatar-$id');

  void fxBurst(FxPoint at, void Function(Offset global) fallback) {
    final bus = FxScope.busOf(context);
    if (bus == null) return fallback(at.at);
    if (!fxActive) return;
    bus.emit(
      WinBurst(
        at.at,
        context.skin.voteColour(context.tokens, keep: false),
        scale: at.scale,
      ),
    );
  }

  void fxKept(FxPoint at) {
    if (!fxActive) return;
    FxScope.busOf(context)?.emit(Confetti(at.at, scale: at.scale));
  }

  void _cancel() {
    _generation++;
    for (final t in _timers) {
      t.cancel();
    }
    _timers.clear();
  }

  void _remember(QueueView view) {
    for (final e in [?view.nowPlaying, ...view.queue]) {
      if (e.requestedByUserId.isEmpty) continue;
      _seen
        ..remove(e.id)
        ..add(e.id);
    }
    if (_seen.length > 400) {
      // Queued requests stay, or an update on one would fly again.
      final shown = {
        for (final e in [?view.nowPlaying, ...view.queue]) e.id,
      };
      _seen.removeWhere((id) => !shown.contains(id));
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
    final generation = _generation;
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (generation != _generation) return;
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
