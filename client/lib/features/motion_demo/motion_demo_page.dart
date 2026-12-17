import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

import '../../domain/choreography.dart';
import '../../motion/queue_choreographer.dart';
import '../../motion/choreographed_queue.dart';
import '../../motion/easing.dart';
import '../../motion/frame_clock.dart';
import '../../motion/motion_profile.dart';
import '../../motion/motion_scope.dart';
import '../../motion/retarget.dart';
import '../../protocol/protocol.dart';
import 'kookbot_simulator.dart';

const motionDemoEnabled = kDebugMode || bool.fromEnvironment('KOOKBOX_DEMOS');

class MotionDemoPage extends StatefulWidget {
  const MotionDemoPage({super.key, this.seed = 7});

  final int seed;

  @override
  State<MotionDemoPage> createState() => _MotionDemoPageState();
}

class _MotionDemoPageState extends State<MotionDemoPage> {
  bool _reduced = false, _slow = false;
  FrameClock? _clock;
  final _playgroundKey = GlobalKey();
  final _queueKey = GlobalKey();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final clock = MotionScope.of(context).clock;
    if (identical(clock, _clock)) return;
    // Slow motion belongs to this page: give the old clock back at normal
    // speed and carry the toggle to the new one.
    _clock?.timeScale = 1;
    _clock = clock..timeScale = _slow ? .2 : 1;
  }

  @override
  void dispose() {
    _clock?.timeScale = 1;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Motion'),
        actions: [
          _Toggle(
            label: 'Slow-mo',
            value: _slow,
            onChanged: (v) {
              setState(() => _slow = v);
              _clock?.timeScale = v ? .2 : 1;
            },
          ),
          _Toggle(
            label: 'Reduced motion',
            value: _reduced,
            onChanged: (v) => setState(() => _reduced = v),
          ),
        ],
      ),
      body: MotionOverride(
        reduced:
            _reduced || (MediaQuery.maybeDisableAnimationsOf(context) ?? false),
        child: LayoutBuilder(
          builder: (context, box) {
            final wide = box.maxWidth > 900 && box.maxHeight > 600;
            final playground = _Playground(key: _playgroundKey, compact: !wide);
            final queue = _QueueDemo(
              key: _queueKey,
              seed: widget.seed,
              compact: !wide,
            );
            return wide
                ? Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: playground),
                      Expanded(child: queue),
                    ],
                  )
                : SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [playground, queue],
                    ),
                  );
          },
        ),
      ),
    );
  }
}

class _Toggle extends StatelessWidget {
  const _Toggle({
    required this.label,
    required this.value,
    required this.onChanged,
  });

  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final toggle = Switch(
      key: Key('toggle-$label'),
      value: value,
      onChanged: onChanged,
    );
    if (MediaQuery.sizeOf(context).width < 600) {
      return Tooltip(message: label, child: toggle);
    }
    return Padding(
      padding: const EdgeInsets.only(right: 12),
      child: Row(children: [Text(label), toggle]),
    );
  }
}

class _Playground extends StatefulWidget {
  const _Playground({super.key, this.compact = false});

  final bool compact;

  @override
  State<_Playground> createState() => _PlaygroundState();
}

class _PlaygroundState extends State<_Playground> {
  Retarget<Offset>? _puck;
  EasingType _easing = EasingType.outBack;
  Offset _home = const Offset(160, 160);
  final _speeds = <double>[];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final m = MotionScope.of(context);
    final clock = m.clock;
    final puck = _puck;
    if (puck != null && m.profile.reduced && puck.isAnimating) {
      puck.jumpTo(puck.target);
    }
    if (puck?.clock == clock) return;
    _puck?.dispose();
    _puck = Retarget(_home, clock: clock, codec: const OffsetVector())
      ..addListener(_sample);
  }

  void _sample() {
    _speeds.add(_puck!.velocity.distance);
    if (_speeds.length > 180) _speeds.removeAt(0);
  }

  @override
  void dispose() {
    _puck?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final m = MotionScope.of(context);
    final p = m.profile;
    final puck = _puck!;
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        mainAxisSize: widget.compact ? MainAxisSize.min : MainAxisSize.max,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Tap to retarget, mid-flight too. Drag and let go to spring home.',
            style: Theme.of(context).textTheme.titleSmall,
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final e in EasingType.values)
                ChoiceChip(
                  key: Key('easing-${e.name}'),
                  label: Text(e.name),
                  selected: e == _easing,
                  onSelected: (_) => setState(() => _easing = e),
                ),
            ],
          ),
          const SizedBox(height: 8),
          _canvas(
            LayoutBuilder(
              builder: (context, box) => _sized(
                box.biggest,
                ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: RawGestureDetector(
                    key: const Key('playground'),
                    behavior: HitTestBehavior.opaque,
                    gestures: {
                      TapGestureRecognizer:
                          GestureRecognizerFactoryWithHandlers<
                            TapGestureRecognizer
                          >(
                            TapGestureRecognizer.new,
                            (r) => r.onTapUp = (d) => _tap(d.localPosition, p),
                          ),
                      _PuckPan: GestureRecognizerFactoryWithHandlers<_PuckPan>(
                        // Recognizers outlive builds, so read the current puck
                        // (a new clock replaces it) when the press lands.
                        () =>
                            _PuckPan((at) => (at - _puck!.value).distance < 40),
                        (r) {
                          r.onStart = (d) {
                            _dragStart = d.localPosition;
                            _dragged = false;
                          };
                          r.onUpdate = (d) {
                            final from = _dragStart ?? d.localPosition;
                            if ((d.localPosition - from).distance >=
                                kTouchSlop) {
                              _dragged = true;
                            }
                            if (_dragged) puck.setDirect(d.localPosition);
                          };
                          r.onEnd = (d) {
                            final from = _dragStart;
                            _dragStart = null;
                            if (!_dragged && from != null) {
                              _tap(from, p);
                            } else if (p.reduced) {
                              puck.jumpTo(_home);
                            } else {
                              puck.springTo(
                                _home,
                                spring: p.dragSpring,
                                velocity: d.velocity.pixelsPerSecond,
                              );
                            }
                          };
                        },
                      ),
                    },
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [
                            scheme.surfaceContainerHighest,
                            scheme.surfaceContainerLow,
                          ],
                        ),
                      ),
                      child: ValueListenableBuilder<Offset>(
                        valueListenable: puck,
                        builder: (context, at, _) => CustomPaint(
                          painter: _PlaygroundPainter(
                            puck: at,
                            home: _home,
                            speeds: List.of(_speeds),
                            color: scheme.primary,
                            trace: scheme.tertiary,
                          ),
                          child: const SizedBox.expand(),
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

  Offset? _dragStart;
  bool _dragged = false;

  void _tap(Offset at, MotionProfile p) {
    _home = at;
    if (p.reduced) {
      _puck!.jumpTo(at);
      return;
    }
    _puck!.animateTo(at, duration: p.standard, curve: _easing.curve);
  }

  Widget _canvas(Widget child) => widget.compact
      ? SizedBox(height: 300, child: child)
      : Expanded(child: child);

  Size? _size;

  Widget _sized(Size size, Widget child) {
    if (_size != size) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _fit(size);
      });
    }
    _size = size;
    return child;
  }

  void _fit(Size size) {
    const r = 22.0;
    Offset clamp(Offset o) => Offset(
      o.dx.clamp(r, math.max(r, size.width - r)),
      o.dy.clamp(r, math.max(r, size.height - r)),
    );
    _home = clamp(_home);
    final puck = _puck!;
    final at = clamp(puck.target);
    if (at != puck.target) puck.jumpTo(at);
    setState(() {});
  }
}

/// Claims the arena at once when the pointer lands on the puck, so page
/// scrolling can't steal the drag.
class _PuckPan extends PanGestureRecognizer {
  _PuckPan(this.onPuck);

  final bool Function(Offset at) onPuck;

  // Only a press on the puck drags it; anything else is left to the tap
  // recognizer and, on the compact page, the enclosing scroll view.
  @override
  bool isPointerAllowed(PointerEvent event) =>
      onPuck(event.localPosition) && super.isPointerAllowed(event);

  @override
  void addAllowedPointer(PointerDownEvent event) {
    super.addAllowedPointer(event);
    resolve(GestureDisposition.accepted);
  }
}

class _PlaygroundPainter extends CustomPainter {
  _PlaygroundPainter({
    required this.puck,
    required this.home,
    required this.speeds,
    required this.color,
    required this.trace,
  });

  final Offset puck, home;
  final List<double> speeds;
  final Color color, trace;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawCircle(
      home,
      6,
      Paint()
        ..color = color.withValues(alpha: .4)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
    if (speeds.length > 1) {
      final top = speeds.fold<double>(400, math.max);
      final path = Path();
      for (final (i, s) in speeds.indexed) {
        final x = size.width * i / 180;
        final y = size.height - 8 - (size.height * .3) * s / top;
        i == 0 ? path.moveTo(x, y) : path.lineTo(x, y);
      }
      canvas.drawPath(
        path,
        Paint()
          ..color = trace
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2,
      );
    }
    final gel = Paint()
      ..shader = RadialGradient(
        center: const Alignment(-.4, -.5),
        colors: [Colors.white, color, color.withValues(alpha: .8)],
        stops: const [0, .45, 1],
      ).createShader(Rect.fromCircle(center: puck, radius: 22));
    canvas.drawCircle(
      puck + const Offset(0, 4),
      22,
      Paint()..color = Colors.black38,
    );
    canvas.drawCircle(puck, 22, gel);
  }

  @override
  bool shouldRepaint(_PlaygroundPainter old) => true;
}

class _QueueDemo extends StatefulWidget {
  const _QueueDemo({super.key, required this.seed, this.compact = false});

  final int seed;
  final bool compact;

  @override
  State<_QueueDemo> createState() => _QueueDemoState();
}

class _QueueDemoState extends State<_QueueDemo> {
  late final KookbotSimulator _sim = KookbotSimulator(seed: widget.seed);
  late final QueueChoreographer _choreographer = QueueChoreographer(
    QueueView.of(_sim.state),
  );
  final _listKey = GlobalKey();
  Timer? _timer;
  double _intervalMs = 900;
  int _events = 0;

  void _step() {
    _choreographer.push(QueueView.of(_sim.step()), live: _sim.lastWasLive);
    setState(() => _events++);
  }

  void _run(bool on) {
    _timer?.cancel();
    _timer = on
        ? Timer.periodic(
            Duration(milliseconds: _intervalMs.round()),
            (_) => _step(),
          )
        : null;
    setState(() {});
  }

  final _bursts = <Timer>{};

  void _burst() {
    var left = 40;
    _bursts.add(
      Timer.periodic(const Duration(milliseconds: 30), (t) {
        if (left-- > 0) return _step();
        t.cancel();
        _bursts.remove(t);
      }),
    );
  }

  @override
  void dispose() {
    _timer?.cancel();
    for (final t in _bursts) {
      t.cancel();
    }
    _choreographer.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Tile extents follow the text size so enlarged labels still fit.
    final grow = math.max(1.0, MediaQuery.textScalerOf(context).scale(16) / 16);
    final list = ChoreographedQueue(
      key: _listKey,
      choreographer: _choreographer,
      queuedExtent: 64 * grow,
      playingExtent: 96 * grow,
      historyExtent: 35 * grow,
      builder: (context, e, role, flash) =>
          DemoTile(entry: e, role: role, flash: flash),
    );
    return Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        mainAxisSize: widget.compact ? MainAxisSize.min : MainAxisSize.max,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              FilledButton.tonal(
                key: const Key('sim-step'),
                onPressed: _step,
                child: const Text('Step'),
              ),
              FilledButton.tonal(
                key: const Key('sim-run'),
                onPressed: () => _run(_timer == null),
                child: Text(_timer == null ? 'Run' : 'Pause'),
              ),
              FilledButton(
                key: const Key('sim-burst'),
                onPressed: _burst,
                child: const Text('Burst ×40 @30 ms'),
              ),
              Text('$_events events'),
            ],
          ),
          Row(
            children: [
              const Icon(Icons.timer_outlined),
              Expanded(
                child: Slider(
                  min: 30,
                  max: 1500,
                  value: _intervalMs,
                  label: '${_intervalMs.round()} ms',
                  divisions: 49,
                  onChanged: (v) {
                    _intervalMs = v;
                    if (_timer != null) _run(true);
                    setState(() {});
                  },
                ),
              ),
              Text('${_intervalMs.round()} ms'),
            ],
          ),
          const SizedBox(height: 8),
          if (widget.compact)
            list
          else
            Expanded(child: SingleChildScrollView(child: list)),
        ],
      ),
    );
  }
}

class DemoTile extends StatelessWidget {
  const DemoTile({
    super.key,
    required this.entry,
    required this.role,
    required this.flash,
  });

  final QueueEntry entry;
  final TileRole role;
  final double flash;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final playing = role == TileRole.playing;
    final poll = entry.hasPoll() ? entry.poll : null;
    final base = playing
        ? scheme.primaryContainer
        : scheme.surfaceContainerHigh;
    final glow = Color.lerp(base, const Color(0xFFFFD54F), flash)!;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(playing ? 18 : 12),
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color.lerp(glow, Colors.white, .18)!, glow],
        ),
        boxShadow: [
          if (flash > 0)
            BoxShadow(
              color: const Color(0xFFFFD54F).withValues(alpha: flash * .8),
              blurRadius: 18 * flash,
            ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        child: Row(
          children: [
            Icon(
              playing
                  ? Icons.play_arrow_rounded
                  : role == TileRole.history
                  ? Icons.history
                  : Icons.music_note,
              size: role == TileRole.history ? 16 : 24,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Flexible(
                    child: Text(
                      entry.track.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: playing ? text.titleLarge : text.titleSmall,
                    ),
                  ),
                  if (role != TileRole.history)
                    Flexible(
                      child: Text(
                        [
                          entry.track.artist,
                          entry.hasRequestedByName()
                              ? 'requested by ${entry.requestedByName}'
                              : 'shuffle',
                        ].join(' · '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: text.bodySmall,
                      ),
                    ),
                ],
              ),
            ),
            if (poll != null && role != TileRole.history)
              Flexible(
                child: Chip(
                  visualDensity: VisualDensity.compact,
                  label: Text(
                    '${poll.keepUserIds.length}/${poll.skipUserIds.length}',
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
