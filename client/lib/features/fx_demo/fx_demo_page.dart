import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show FramePhase, FrameTiming;

import 'package:flutter/scheduler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../fx/fx_cue.dart';
import '../../fx/fx_host.dart';
import '../../motion/choreographed_queue.dart';
import '../../motion/frame_clock.dart';
import '../../motion/fx_level.dart';
import '../../motion/motion_scope.dart';
import '../../protocol/protocol.dart';
import '../../skin/registry.dart';
import '../../skin/skin.dart';
import '../../skin/skin_scope.dart';
import '../../theme/core_tokens.dart';

enum _Cue { burst, confetti, comet, hearts, tears }

enum _Weather { none, snow, petals, fireworks }

QueueEntry _entry(int i) => QueueEntry(
  id: 'fx$i',
  track: Track(
    ref: TrackRef(source: 'local', id: 'fx$i'),
    title: const [
      'Fairytale',
      'Last Christmas',
      'Wonderwall',
      'Hey Ya!',
    ][i % 4],
    artist: const ['The Pogues', 'Wham!', 'Oasis', 'OutKast'][i % 4],
    durationMs: 200000,
  ),
  requestedByUserId: 'demo:$i',
  requestedByName: const ['Ana', 'Ben', 'Cat', 'Dev'][i % 4],
);

/// Fires every FX cue on demand, with weather, a stress loop and a frame HUD.
class FxDemoPage extends ConsumerStatefulWidget {
  const FxDemoPage({super.key});

  @override
  ConsumerState<FxDemoPage> createState() => _FxDemoPageState();
}

class _FxDemoPageState extends ConsumerState<FxDemoPage> {
  static const _tiles = 4;

  final _avatars = [for (var i = 0; i < _tiles; i++) GlobalKey()];
  final _narky = GlobalKey();
  final _rng = math.Random(7);
  late final ThemeInput _themeBefore;
  late final LocalThemeInput _theme = ref.read(
    localThemeInputProvider.notifier,
  );
  FrameClock? _clock;
  _Cue _cue = _Cue.burst;
  _Weather _weather = _Weather.none;
  bool _slow = false;
  Timer? _stress;
  int _stressTick = 0;

  @override
  void initState() {
    super.initState();
    _themeBefore = ref.read(localThemeInputProvider);
    final q = Uri.base.queryParameters;
    final w = _Weather.values.where((v) => v.name == q['weather']).firstOrNull;
    if (w != null) {
      _weather = w;
      WidgetsBinding.instance.addPostFrameCallback((_) => _applyWeather());
    }
    if (q['stress'] == '1') {
      WidgetsBinding.instance.addPostFrameCallback((_) => _toggleStress(true));
    }
    if (q['autoplay'] == '1') _autoplay();
  }

  Timer? _auto;

  /// Plays every cue in turn, for recordings.
  void _autoplay() {
    var step = 0;
    _auto = Timer.periodic(const Duration(milliseconds: 1800), (_) {
      if (!mounted) return;
      final size = MediaQuery.sizeOf(context);
      final at = Offset(size.width * .35, size.height * .55);
      switch (step++ % 5) {
        case 0:
          _fire(_Cue.burst, at);
        case 1:
          _fire(_Cue.confetti, at);
        case 2:
          _comet(step % _tiles, hearts: true);
        case 3:
          _fire(_Cue.hearts, at);
        case 4:
          _fire(_Cue.tears, at);
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _clock = MotionScope.of(context).clock;
  }

  @override
  void dispose() {
    _stress?.cancel();
    _auto?.cancel();
    _clock?.timeScale = 1;
    final theme = _theme, before = _themeBefore;
    WidgetsBinding.instance.addPostFrameCallback((_) => theme.set(before));
    super.dispose();
  }

  FxBus? get _bus => FxScope.busOf(context);

  void _applyWeather() => _theme.set(
    ThemeInput(
      events: [
        if (_weather != _Weather.none)
          EventInput(
            id: 'fx-demo',
            priority: 50,
            fx: {FxSlot.values.byName(_weather.name)},
          ),
      ],
    ),
  );

  void _fire(_Cue cue, Offset at) {
    final bus = _bus;
    if (bus == null) return;
    final t = context.tokens;
    switch (cue) {
      case _Cue.burst:
        bus.emit(WinBurst(at, context.skin.voteColour(t, keep: false)));
      case _Cue.confetti:
        bus.emit(Confetti(at));
      case _Cue.hearts:
        bus.emit(Hearts(at));
      case _Cue.comet:
        _comet(_rng.nextInt(_tiles), hearts: _rng.nextBool());
      case _Cue.tears:
        final rect = _rectOf(_narky);
        if (rect != null) bus.emit(Tears(rect));
    }
  }

  Rect? _rectOf(GlobalKey key) {
    final box = key.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.attached) return null;
    return box.localToGlobal(Offset.zero) & box.size;
  }

  void _comet(int tile, {bool hearts = false}) {
    final bus = _bus;
    final from =
        FxScope.anchor(context, 'request') ??
        FxPoint(Offset(MediaQuery.sizeOf(context).width - 40, 40));
    if (bus == null) return;
    bus.emit(
      Comet(
        from: from.at,
        target: () =>
            mounted ? FxPoint.of(_avatars[tile].currentContext)?.at : null,
        onArrive: hearts
            ? (at) => FxScope.busOf(context)?.emit(Hearts(at))
            : null,
      ),
    );
  }

  void _toggleStress(bool on) {
    _stress?.cancel();
    _stress = null;
    if (on) {
      _stress = Timer.periodic(const Duration(milliseconds: 150), (_) {
        if (!mounted) return;
        final size = MediaQuery.sizeOf(context);
        final at = Offset(
          size.width * (.2 + _rng.nextDouble() * .6),
          size.height * (.3 + _rng.nextDouble() * .5),
        );
        _stressTick++;
        if (_stressTick % 2 == 0) _fire(_Cue.burst, at);
        if (_stressTick % 4 == 1) _fire(_Cue.comet, at);
        if (_stressTick % 8 == 3) _fire(_Cue.confetti, at);
      });
    }
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final skin = context.skin;
    final u = context.tokens.number(Tk.spaceUnit);
    final text = Theme.of(context).textTheme;
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        child: Padding(
          padding: EdgeInsets.all(u * 2),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _controls(u),
              SizedBox(height: u * 2),
              const _PerfHud(),
              SizedBox(height: u * 2),
              Expanded(
                child: Listener(
                  behavior: HitTestBehavior.translucent,
                  onPointerUp: (e) => _fire(_cue, e.position),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          children: [
                            for (var i = 0; i < _tiles; i++)
                              Padding(
                                padding: EdgeInsets.only(bottom: u),
                                child: SizedBox(
                                  height: skin.tileExtent(TileRole.queued),
                                  child: skin.queueTile(
                                    context,
                                    QueueTileData(
                                      entry: _entry(i),
                                      position: i + 1,
                                      avatarAnchor: _avatars[i],
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                      SizedBox(width: u * 3),
                      Column(
                        children: [
                          Text('13', key: _narky, style: text.displayLarge),
                          Text('Narky Chart', style: text.labelLarge),
                          SizedBox(height: u * 4),
                          FxAnchor(
                            id: 'request',
                            child: skin.primaryAction(
                              context,
                              ActionData(
                                icon: Icons.add,
                                label: 'Comet',
                                onPressed: () => _comet(_rng.nextInt(_tiles)),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              Text(
                'Tap anywhere to fire the selected cue.',
                style: text.bodySmall,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _controls(double u) => Wrap(
    spacing: u * 2,
    runSpacing: u,
    crossAxisAlignment: WrapCrossAlignment.center,
    children: [
      SegmentedButton<_Cue>(
        key: const Key('fx-cue'),
        segments: [
          for (final c in _Cue.values)
            ButtonSegment(value: c, label: Text(c.name)),
        ],
        selected: {_cue},
        onSelectionChanged: (v) => setState(() => _cue = v.single),
      ),
      SegmentedButton<_Weather>(
        key: const Key('fx-weather'),
        segments: [
          for (final w in _Weather.values)
            ButtonSegment(value: w, label: Text(w.name)),
        ],
        selected: {_weather},
        onSelectionChanged: (v) {
          setState(() => _weather = v.single);
          _applyWeather();
        },
      ),
      SegmentedButton<FxLevel?>(
        key: const Key('fx-level'),
        segments: [
          const ButtonSegment(value: null, label: Text('auto')),
          for (final l in FxLevel.values)
            ButtonSegment(value: l, label: Text(l.name)),
        ],
        selected: {ref.watch(fxOverrideProvider)},
        onSelectionChanged: (v) =>
            ref.read(fxOverrideProvider.notifier).set(v.single),
      ),
      FilterChip(
        key: const Key('fx-stress'),
        label: const Text('Stress'),
        selected: _stress != null,
        onSelected: _toggleStress,
      ),
      FilterChip(
        key: const Key('fx-slow'),
        label: const Text('Slow-mo'),
        selected: _slow,
        onSelected: (v) {
          setState(() => _slow = v);
          _clock?.timeScale = v ? .25 : 1;
        },
      ),
    ],
  );
}

/// Frame stats in 5 s windows, judged as the fx auto-detect judges them.
class _PerfHud extends StatefulWidget {
  const _PerfHud();

  @override
  State<_PerfHud> createState() => _PerfHudState();
}

class _PerfHudState extends State<_PerfHud> {
  final _frames = <FrameSample>[];
  int? _lastVsync, _windowStart;
  String _line = 'measuring…';

  @override
  void initState() {
    super.initState();
    SchedulerBinding.instance.addTimingsCallback(_onTimings);
  }

  @override
  void dispose() {
    SchedulerBinding.instance.removeTimingsCallback(_onTimings);
    super.dispose();
  }

  void _onTimings(List<FrameTiming> timings) {
    for (final t in timings) {
      final vsync = t.timestampInMicroseconds(FramePhase.vsyncStart);
      final last = _lastVsync;
      _lastVsync = vsync;
      _windowStart ??= vsync;
      if (last == null || vsync - last > 1000000) continue;
      _frames.add(
        FrameSample(
          (vsync - last) / 1000,
          t.rasterDuration.inMicroseconds / 1000,
        ),
      );
    }
    if (_lastVsync! - _windowStart! < 5000000 || _frames.length < 10) return;
    _report();
  }

  void _report() {
    final cadence = FxGovernor.cadenceOf(_frames);
    var refreshes = 0, missed = 0;
    for (final f in _frames) {
      final slots = math.max(1, (f.intervalMs / cadence).round());
      refreshes += slots;
      missed += slots - 1;
    }
    final raster = _frames.map((f) => f.rasterMs).toList()..sort();
    final p95 = raster[((raster.length - 1) * .95).round()];
    final holds = FxGovernor.holds(_frames, cadence);
    final host = context.findAncestorStateOfType<FxHostState>();
    final level = SkinScope.of(context).level.name;
    final line =
        'level=$level cadence=${cadence.toStringAsFixed(1)}ms '
        'fps=${(1000 * _frames.length / _frames.fold(0.0, (a, f) => a + f.intervalMs)).toStringAsFixed(0)} '
        'miss=${(100 * missed / refreshes).toStringAsFixed(2)}% '
        'raster_p95=${p95.toStringAsFixed(1)}ms holds=$holds '
        'particles=${host?.particles ?? 0}';
    debugPrint('fx-perf $line');
    _frames.clear();
    _windowStart = _lastVsync;
    if (mounted) setState(() => _line = line);
  }

  @override
  Widget build(BuildContext context) => Text(
    _line,
    key: const Key('fx-perf'),
    style: Theme.of(context).textTheme.labelMedium,
  );
}
