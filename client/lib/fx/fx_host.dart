import 'dart:async';

import 'package:flame/game.dart';
import 'package:material_ui/material_ui.dart';

import '../motion/frame_clock.dart';
import '../motion/fx_level.dart';
import '../motion/motion_scope.dart';
import '../skin/skin.dart' show FxSlot;
import 'cues.dart';
import 'fx_cue.dart';
import 'fx_game.dart';
import 'weather.dart';

/// Where an effect starts, in global coordinates, and how scaled it looks there.
class FxPoint {
  const FxPoint(this.at, [this.scale = 1]);

  final Offset at;
  final double scale;

  static FxPoint? of(
    BuildContext? context, {
    Alignment alignment = Alignment.center,
  }) {
    final box = context?.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize) return null;
    final scale = box.getTransformTo(null).getMaxScaleOnAxis();
    return FxPoint(
      box.localToGlobal(alignment.alongSize(box.size)),
      scale.isFinite && scale > 0 ? scale : 1,
    );
  }
}

abstract interface class FxBus {
  void emit(FxCue cue);
}

/// Owns the Flame layers: weather under the UI, one-shot cues over it.
class FxHost extends StatefulWidget {
  const FxHost({
    super.key,
    required this.level,
    required this.palette,
    required this.child,
    this.enabled = true,
    this.weather = const {},
    this.still,
  });

  final FxLevel level;
  final FxPalette palette;
  final bool enabled;
  final Set<FxSlot> weather;

  /// Draws a weather slot when effects are off.
  final Widget Function(BuildContext context, FxSlot slot)? still;
  final Widget child;

  @override
  State<FxHost> createState() => FxHostState();
}

class FxHostState extends State<FxHost> implements FxBus {
  static const idleUnmount = Duration(seconds: 2);

  final _box = GlobalKey();
  final _childKey = GlobalKey();
  final _anchors = <String, BuildContext>{};
  late FxBudget _budget = FxBudget(FxCounts.cap(widget.level));
  FrameClock? _clock;
  FxGame? _under, _over;
  Timer? _idle;
  var _seed = 0;

  bool get on => widget.enabled && widget.level != FxLevel.off;

  /// The over-layer's game while it is mounted; for tests and the demo HUD.
  FxGame? get overGame => _over;
  FxGame? get underGame => _under;

  int get particles => _budget.live;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _clock = MotionScope.of(context).clock;
    _under ??= _makeUnder();
  }

  @override
  void didUpdateWidget(FxHost oldWidget) {
    super.didUpdateWidget(oldWidget);
    final old = oldWidget;
    final relevel = old.level != widget.level || old.enabled != widget.enabled;
    if (relevel) {
      _budget = FxBudget(FxCounts.cap(widget.level));
      _dropOver();
    }
    if (relevel || !_sameSlots(old.weather, widget.weather)) {
      _under = _makeUnder();
    }
    if (old.palette != widget.palette) {
      _under?.palette = widget.palette;
      _over?.palette = widget.palette;
    }
  }

  @override
  void dispose() {
    _idle?.cancel();
    _over?.active.removeListener(_activeChanged);
    super.dispose();
  }

  static bool _sameSlots(Set<FxSlot> a, Set<FxSlot> b) =>
      a.length == b.length && a.containsAll(b);

  FxGame _game() => FxGame(
    level: widget.level,
    palette: widget.palette,
    budget: _budget,
    timeScale: () => _clock?.timeScale ?? 1,
    seed: ++_seed,
  );

  FxGame? _makeUnder() {
    if (!on) return null;
    final fields = [for (final slot in widget.weather) ?weatherFor(slot)];
    if (fields.isEmpty) return null;
    return _game()..addAll(fields);
  }

  void _dropOver() {
    _idle?.cancel();
    _over?.active.removeListener(_activeChanged);
    _over = null;
  }

  void _activeChanged() {
    if (_over?.active.value != 0) return;
    _idle?.cancel();
    _idle = Timer(idleUnmount, () {
      if (mounted && _over?.active.value == 0) setState(_dropOver);
    });
  }

  /// The latest cues played, newest last.
  @visibleForTesting
  final emitted = <FxCue>[];

  @override
  void emit(FxCue cue) {
    if (!on || !mounted) return;
    emitted.add(cue);
    if (emitted.length > 32) emitted.removeAt(0);
    _idle?.cancel();
    var game = _over;
    if (game == null) {
      game = _over = _game()..active.addListener(_activeChanged);
      setState(() {});
    }
    final box = _box.currentContext?.findRenderObject() as RenderBox?;
    Offset toLocal(Offset p) => box == null ? p : box.globalToLocal(p);
    Offset toGlobal(Offset p) => box == null ? p : box.localToGlobal(p);
    game.addAll(cueComponents(cue, game, toLocal, toGlobal));
  }

  void _register(String id, BuildContext context) => _anchors[id] = context;

  void _unregister(String id, BuildContext context) {
    if (identical(_anchors[id], context)) _anchors.remove(id);
  }

  FxPoint? anchor(String id) => FxPoint.of(_anchors[id]);

  Widget _layer(FxGame? game) => Positioned.fill(
    child: game == null
        ? const SizedBox.shrink()
        : IgnorePointer(
            child: ExcludeFocus(
              child: ExcludeSemantics(
                child: RepaintBoundary(
                  child: GameWidget(
                    key: ObjectKey(game),
                    game: game,
                    autofocus: false,
                  ),
                ),
              ),
            ),
          ),
  );

  @override
  Widget build(BuildContext context) {
    final still = widget.still;
    return FxScope._(
      host: this,
      enabled: on,
      child: Stack(
        key: _box,
        fit: StackFit.expand,
        children: [
          if (_under != null || on || still == null)
            _layer(_under)
          else
            Positioned.fill(
              child: IgnorePointer(
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    for (final slot in widget.weather) still(context, slot),
                  ],
                ),
              ),
            ),
          KeyedSubtree(key: _childKey, child: widget.child),
          _layer(_over),
        ],
      ),
    );
  }
}

class FxScope extends InheritedWidget {
  const FxScope._({
    required this.host,
    required this.enabled,
    required super.child,
  });

  final FxHostState host;
  final bool enabled;

  static FxScope? _of(BuildContext context) =>
      context.getInheritedWidgetOfExactType<FxScope>();

  /// The bus while Flame FX are on; null means use the widget fallbacks.
  static FxBus? busOf(BuildContext context) {
    final scope = _of(context);
    return scope != null && scope.enabled ? scope.host : null;
  }

  static FxPoint? anchor(BuildContext context, String id) =>
      _of(context)?.host.anchor(id);

  @override
  bool updateShouldNotify(FxScope old) => old.enabled != enabled;
}

/// Names a widget so effects can start from it (for example, the request button).
class FxAnchor extends StatefulWidget {
  const FxAnchor({super.key, required this.id, required this.child});

  final String id;
  final Widget child;

  @override
  State<FxAnchor> createState() => _FxAnchorState();
}

class _FxAnchorState extends State<FxAnchor> {
  FxHostState? _host;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final host = FxScope._of(context)?.host;
    if (!identical(host, _host)) {
      _host?._unregister(widget.id, context);
      _host = host?.._register(widget.id, context);
    }
  }

  @override
  void didUpdateWidget(FxAnchor old) {
    super.didUpdateWidget(old);
    if (old.id != widget.id) {
      _host?._unregister(old.id, context);
      _host?._register(widget.id, context);
    }
  }

  @override
  void dispose() {
    _host?._unregister(widget.id, context);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
