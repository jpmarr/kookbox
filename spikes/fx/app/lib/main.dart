import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flame/game.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'bench/browser.dart' as browser;
import 'bench/recorder.dart';
import 'bench/stats.dart';
import 'levels.dart';
import 'scene/fx_game.dart';
import 'scene/painters.dart';
import 'scene/queue.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Shaders.load();
  runApp(const SpikeApp());
}

class SpikeApp extends StatelessWidget {
  const SpikeApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    scrollBehavior: const MaterialScrollBehavior().copyWith(dragDevices: PointerDeviceKind.values.toSet()),
    home: const Scaffold(backgroundColor: Colors.black, body: SpikeScene()),
  );
}

class SpikeScene extends StatefulWidget {
  const SpikeScene({super.key});

  @override
  State<SpikeScene> createState() => _SpikeSceneState();
}

class _SpikeSceneState extends State<SpikeScene> with SingleTickerProviderStateMixin {
  final _params = Uri.base.queryParameters;
  final _time = ValueNotifier<double>(0);
  final _scroll = ScrollController();
  final _recorder = Recorder();
  final ui.FragmentShader _bgShader = Shaders.bg.fragmentShader();
  late final Ticker _ticker;
  late final bool _freeze = _params['freeze'] == '1';

  FxLevel _level = FxLevel.full;
  FxGame? _under;
  FxGame? _over;
  int _generation = 0;

  bool _benchRunning = false;
  bool _scrolling = false;
  bool _hiddenDuringWindow = false;
  String _phase = '';
  math.Random _burstRng = math.Random(7);
  double _nextBurstMs = 0;
  double _elapsedMs = 0;

  String _live = '';
  Timer? _liveTimer;
  Map<String, Object>? _results;
  String _postStatus = '';

  int _votes = 0;
  int _requests = 0;
  Offset? _downAt;
  double _dragDistance = 0;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_onTick)..start();
    SchedulerBinding.instance.addTimingsCallback(_recorder.onTimings);
    browser.onVisibilityChange((hidden) {
      if (hidden) _hiddenDuringWindow = true;
    });
    _setLevel(FxLevel.parse(_params['level']));
    _scrolling = _params['scroll'] == '1';
    _liveTimer = Timer.periodic(const Duration(seconds: 1), (_) => _updateLive());
    if (_params['autorun'] == '1') {
      Future.delayed(const Duration(seconds: 2), _runBenchmark);
    }
  }

  @override
  void dispose() {
    _liveTimer?.cancel();
    _ticker.dispose();
    _bgShader.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _onTick(Duration elapsed) {
    _recorder.onTick(elapsed);
    _elapsedMs = elapsed.inMicroseconds / 1000;
    if (!_freeze) _time.value = _elapsedMs / 1000;
    if (_scrolling && _scroll.hasClients && _scroll.position.hasContentDimensions) {
      final max = _scroll.position.maxScrollExtent;
      _scroll.jumpTo((0.5 - 0.5 * math.cos(_elapsedMs / 1000 * 0.6)) * max);
    }
    if (_benchRunning && _over != null && _elapsedMs >= _nextBurstMs) {
      _nextBurstMs = _elapsedMs + 600;
      final size = MediaQuery.sizeOf(context);
      _over!.burst(
        Vector2(_burstRng.nextDouble() * size.width, _burstRng.nextDouble() * size.height),
        _level.burst,
      );
    }
  }

  void _setLevel(FxLevel level) {
    setState(() {
      _level = level;
      _generation++;
      _under = level.ambient > 0 ? FxGame(ambient: level.ambient, seed: 1) : null;
      _over = level.burst > 0 ? FxGame(ambient: 0, seed: 2) : null;
      if (_freeze) {
        _time.value = 12;
        Future.delayed(const Duration(milliseconds: 800), () {
          _under?.pauseEngine();
          _over?.pauseEngine();
        });
      }
    });
  }

  void _updateLive() {
    if (_benchRunning || !mounted) return;
    final now = browser.nowMs;
    final s = summarize(_recorder.between(now - 1000, now), const [], target60Ms);
    setState(() {
      _live = '${s.fps.toStringAsFixed(0)} fps  p95 ${s.p95.toStringAsFixed(1)} ms';
    });
  }

  Future<void> _wait(int ms) => Future.delayed(Duration(milliseconds: ms));

  Future<WindowStats> _measure(int ms, double cadenceMs) async {
    _hiddenDuringWindow = browser.documentHidden;
    final from = browser.nowMs;
    _recorder.startTicker();
    await _wait(ms);
    final to = browser.nowMs;
    final ticker = _recorder.stopTicker();
    await _wait(300);
    return summarize(_recorder.between(from, to), ticker, cadenceMs);
  }

  Future<void> _runBenchmark() async {
    if (_benchRunning) return;
    final startLevel = _level;
    setState(() {
      _benchRunning = true;
      _results = null;
      _postStatus = '';
      _phase = 'cadence';
    });
    _scrolling = true;
    _burstRng = math.Random(7);

    _setLevel(FxLevel.baseline);
    await _wait(1000);
    final from = browser.nowMs;
    await _wait(3000);
    final base = _recorder.between(from, browser.nowMs);
    final cadenceMs = percentile(intervals([for (final s in base) s.vsyncMs]), 50);

    final windows = <Map<String, Object>>[];
    final orders = [benchLevels, benchLevels.reversed.toList(), benchLevels];
    for (var r = 0; r < orders.length; r++) {
      for (final level in orders[r]) {
        setState(() => _phase = 'run ${r + 1}/3 · ${level.name}');
        _setLevel(level);
        _burstRng = math.Random(7);
        await _wait(2000);
        final stats = await _measure(10000, cadenceMs);
        windows.add({
          'repeat': r,
          'level': level.name,
          'hidden': _hiddenDuringWindow,
          'ambient': _under?.ambientCount ?? 0,
          ...stats.toJson(),
        });
      }
      if (r < orders.length - 1) {
        setState(() => _phase = 'cooldown');
        _setLevel(FxLevel.off);
        await _wait(5000);
      }
    }

    _scrolling = _params['scroll'] == '1';
    _setLevel(startLevel);
    if (!mounted) return;
    final viewport = MediaQuery.sizeOf(context);
    final results = <String, Object>{
      'label': _params['label'] ?? 'unlabelled',
      'when': DateTime.now().toIso8601String(),
      'userAgent': browser.userAgent,
      'query': Uri.base.query,
      'build': _buildName,
      'crossOriginIsolated': browser.crossOriginIsolated,
      'skwasmThreads': _threads,
      'dpr': ui.PlatformDispatcher.instance.views.first.devicePixelRatio,
      'viewport': '${viewport.width.round()}x${viewport.height.round()}',
      'cadenceMs': cadenceMs,
      'windows': windows,
    };
    setState(() {
      _benchRunning = false;
      _phase = '';
      _results = results;
    });
    try {
      final status = await browser.postJson('results?label=${Uri.encodeQueryComponent(results['label']! as String)}', jsonEncode(results));
      setState(() => _postStatus = status == 200 ? 'saved on server' : 'POST failed ($status), copy instead');
    } catch (e) {
      setState(() => _postStatus = 'POST failed ($e), copy instead');
    }
  }

  String get _buildName => kIsWasm ? 'dart2wasm/skwasm' : 'dart2js/canvaskit';

  String get _threads {
    if (!kIsWasm) return 'n/a';
    return browser.crossOriginIsolated && _params['st'] != '1' ? 'multi' : 'single';
  }

  void _onPointerUp(PointerUpEvent e) {
    final down = _downAt;
    _downAt = null;
    if (down == null || _dragDistance > 12 || _over == null) return;
    _over!.burst(Vector2(e.localPosition.dx, e.localPosition.dy), _level.burst);
  }

  @override
  Widget build(BuildContext context) {
    final level = _level;
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (e) {
        _downAt = e.localPosition;
        _dragDistance = 0;
      },
      onPointerMove: (e) => _dragDistance += e.delta.distance,
      onPointerUp: _onPointerUp,
      child: Stack(
        fit: StackFit.expand,
        children: [
          CustomPaint(
            painter: BackgroundPainter(
              time: _time,
              shader: level.shaderBg ? _bgShader : null,
              octaves: level.octaves,
              grain: level.grain,
            ),
          ),
          if (_under != null)
            IgnorePointer(
              child: GameWidget(key: ValueKey('under$_generation'), game: _under!, autofocus: false),
            ),
          if (level == FxLevel.baseline) _Spinner(time: _time) else _ui(level),
          if (_over != null)
            IgnorePointer(
              child: GameWidget(key: ValueKey('over$_generation'), game: _over!, autofocus: false),
            ),
          Positioned(left: 8, top: 8, child: SafeArea(child: _hud())),
          if (_results != null) _resultsPanel(_results!),
        ],
      ),
    );
  }

  Widget _ui(FxLevel level) => SafeArea(
    child: Padding(
      padding: const EdgeInsets.only(top: 96),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: GelBox(
              time: _time,
              enabled: level.gel,
              tint: const Color(0xFF2E7DFF),
              child: const SizedBox(
                height: 72,
                child: Center(
                  child: Text(
                    'Now playing: Blue Monday',
                    style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w600),
                  ),
                ),
              ),
            ),
          ),
          Expanded(child: QueueList(controller: _scroll)),
          Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                Expanded(child: _button('Vote ($_votes)', const Color(0xFF26A65B), () => setState(() => _votes++))),
                const SizedBox(width: 12),
                Expanded(
                  child: _button('Request ($_requests)', const Color(0xFFE8590C), () => setState(() => _requests++)),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );

  Widget _button(String label, Color tint, VoidCallback onTap) => GelBox(
    time: _time,
    enabled: _level.gel,
    tint: tint,
    radius: 24,
    onTap: onTap,
    child: SizedBox(
      height: 52,
      child: Center(
        child: Text(label, style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w600)),
      ),
    ),
  );

  Widget _hud() {
    const style = TextStyle(color: Colors.white, fontSize: 11, height: 1.3);
    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(color: const Color(0xAA000000), borderRadius: BorderRadius.circular(8)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '$_buildName · coi ${browser.crossOriginIsolated} · threads $_threads · '
            'dpr ${MediaQuery.devicePixelRatioOf(context).toStringAsFixed(2)}',
            style: style,
          ),
          Text(
            'level ${_level.name} · snow ${_under?.ambientCount ?? 0} · '
            '${_benchRunning ? _phase : _live}',
            style: style,
          ),
          const SizedBox(height: 4),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final l in benchLevels)
                _chip(l.name, l == _level, _benchRunning ? null : () => _setLevel(l)),
              _chip('scroll', _scrolling, _benchRunning ? null : () => setState(() => _scrolling = !_scrolling)),
              _chip(_benchRunning ? 'running…' : 'Run benchmark', false, _benchRunning ? null : _runBenchmark),
            ],
          ),
        ],
      ),
    );
  }

  Widget _chip(String label, bool selected, VoidCallback? onTap) => Padding(
    padding: const EdgeInsets.only(right: 4),
    child: GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 5),
        decoration: BoxDecoration(
          color: selected ? const Color(0xFF2E7DFF) : const Color(0x55FFFFFF),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Text(label, style: const TextStyle(color: Colors.white, fontSize: 11)),
      ),
    ),
  );

  Widget _resultsPanel(Map<String, Object> results) {
    final windows = (results['windows']! as List).cast<Map<String, Object>>();
    final rows = StringBuffer()
      ..writeln('cadence ${(results['cadenceMs']! as double).toStringAsFixed(2)} ms · $_postStatus')
      ..writeln('rep level    fps   p95   p99  miss60% gaps ok');
    for (final w in windows) {
      rows.writeln(
        '${w['repeat']}   ${(w['level']! as String).padRight(7)} '
        '${w['fps'].toString().padLeft(5)} ${w['p95'].toString().padLeft(5)} ${w['p99'].toString().padLeft(5)} '
        '${w['missedPctVs60'].toString().padLeft(6)} ${w['frameGaps'].toString().padLeft(4)} '
        '${w['holdsBudget'] == true ? 'Y' : '-'}${w['hidden'] == true ? ' HIDDEN' : ''}',
      );
    }
    return Positioned(
      left: 8,
      right: 8,
      bottom: 8,
      child: Container(
        padding: const EdgeInsets.all(8),
        color: const Color(0xEE000000),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SelectableText(
              rows.toString(),
              style: const TextStyle(color: Colors.white, fontSize: 10, fontFamily: 'monospace'),
            ),
            Row(
              children: [
                _chip('Copy JSON', false, () => Clipboard.setData(ClipboardData(text: jsonEncode(results)))),
                _chip('Close', false, () => setState(() => _results = null)),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Spinner extends StatelessWidget {
  const _Spinner({required this.time});

  final ValueListenable<double> time;

  @override
  Widget build(BuildContext context) => Center(
    child: ValueListenableBuilder<double>(
      valueListenable: time,
      builder: (context, t, _) => Transform.rotate(
        angle: t * 2,
        child: Container(width: 40, height: 40, color: Colors.white),
      ),
    ),
  );
}
