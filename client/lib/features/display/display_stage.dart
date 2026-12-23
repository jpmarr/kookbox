import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../motion/fx_level.dart';
import '../../motion/motion_scope.dart';
import '../../motion/queue_choreographer.dart';
import '../../net/room_connection.dart';
import '../../protocol/protocol.dart';
import '../../skin/skin.dart';
import '../../skin/skin_scope.dart';
import '../../theme/core_tokens.dart';
import '../../ui/toast_host.dart';
import '../../ui/toast_queue.dart';
import '../room/poll_slot.dart';
import '../room/room_shell.dart';
import 'display_queue.dart';
import 'heard.dart';
import 'join_qr_panel.dart';
import 'speaker.dart';

const landscapeCanvas = Size(1920, 1080);
const portraitCanvas = Size(1080, 1920);
const tileScale = 1.9;

const driftRadius = 10.0;
const driftOrbit = Duration(minutes: 7);
const driftStep = Duration(seconds: 10);
const driftStepStill = Duration(minutes: 1);
const qrSwapEvery = Duration(minutes: 10);
const barHold = Duration(seconds: 8);
const cursorHide = Duration(seconds: 3);
const bigQrHold = Duration(minutes: 1);

/// How far up from the bottom edge the queue fades out, in canvas pixels.
const queueFade = 90.0;

/// Room around the queue for the hero's glow, in canvas pixels.
const queueGlow = 40.0;

/// Where the burn-in drift puts the stage after [elapsed].
Offset driftAt(Duration elapsed) {
  final a = 2 * math.pi * elapsed.inMilliseconds / driftOrbit.inMilliseconds;
  return Offset(math.cos(a), math.sin(2 * a) * .6) * driftRadius;
}

/// The TV-scale room: a fixed canvas scaled to fit the screen.
class DisplayStage extends ConsumerStatefulWidget {
  const DisplayStage({
    super.key,
    required this.roomId,
    required this.view,
    required this.heard,
    required this.progress,
    required this.choreographer,
    required this.speaker,
    required this.onStartSpeaker,
    required this.onStopSpeaker,
    required this.onFullscreen,
    required this.serverNow,
    this.strip,
    this.timeOf,
    this.drift = true,
    this.cuesOn,
    this.onCues,
  });

  final String roomId;
  final RoomView view;
  final Heard heard;
  final ValueListenable<double> progress;
  final QueueChoreographer choreographer;
  final ValueListenable<SpeakerStatus> speaker;
  final VoidCallback onStartSpeaker, onStopSpeaker, onFullscreen;
  final int? Function() serverNow;

  /// The connection line, when there is one to show.
  final Widget? strip;
  final String Function(int serverMs)? timeOf;

  /// Moves the layout and swaps the QR corner now and then against burn-in.
  final bool drift;

  final ValueListenable<bool>? cuesOn;
  final ValueChanged<bool>? onCues;

  @override
  ConsumerState<DisplayStage> createState() => _DisplayStageState();
}

class _DisplayStageState extends ConsumerState<DisplayStage> {
  final _started = Stopwatch()..start();
  late final ToastLaneClaim _lane;
  Timer? _drift, _qrSwap, _barTimer, _cursor, _bigQr;
  var _offset = Offset.zero;
  var _qrTop = false;
  var _barShown = false;
  var _cursorShown = true;
  var _showBigQr = false;
  Duration? _step;
  late final JoinCodePoller _join = roomJoinCodePoller(ref, widget.roomId)
    ..addListener(_joinChanged);

  @override
  void initState() {
    super.initState();
    _lane = ref.read(toastLaneClaimProvider.notifier);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _lane.claim(this);
    });
    if (widget.drift) {
      _qrSwap = Timer.periodic(qrSwapEvery, (_) {
        if (mounted) setState(() => _qrTop = !_qrTop);
      });
    }
    _hideCursorLater();
  }

  void _joinChanged() {
    if (!joinCodeShown(_join.value)) _closeBigQr();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!widget.drift) return;
    final still =
        MotionScope.of(context).profile.reduced ||
        context.fxLevel == FxLevel.off;
    final step = still ? driftStepStill : driftStep;
    if (step != _step) {
      _step = step;
      _drift?.cancel();
      _drift = Timer.periodic(step, (_) {
        if (mounted) setState(() => _offset = _snap(driftAt(_started.elapsed)));
      });
    }
  }

  Offset _snap(Offset o) => _step == driftStepStill
      ? Offset(o.dx.roundToDouble(), o.dy.roundToDouble())
      : o;

  @override
  void dispose() {
    for (final t in [_drift, _qrSwap, _barTimer, _cursor, _bigQr]) {
      t?.cancel();
    }
    _join.dispose();
    final lane = _lane;
    WidgetsBinding.instance.addPostFrameCallback((_) => lane.release(this));
    super.dispose();
  }

  void _hideCursorLater() {
    _cursor?.cancel();
    _cursor = Timer(cursorHide, () {
      if (mounted) setState(() => _cursorShown = false);
    });
  }

  void _pointerMoved() {
    if (!_cursorShown) setState(() => _cursorShown = true);
    _hideCursorLater();
  }

  void _showBar() {
    _barTimer?.cancel();
    _barTimer = Timer(barHold, () {
      if (mounted) setState(() => _barShown = false);
    });
    if (!_barShown) setState(() => _barShown = true);
  }

  void _openBigQr() {
    _bigQr?.cancel();
    _bigQr = Timer(bigQrHold, _closeBigQr);
    setState(() {
      _showBigQr = true;
      _barShown = false;
    });
  }

  void _closeBigQr() {
    _bigQr?.cancel();
    if (mounted) setState(() => _showBigQr = false);
  }

  KeyEventResult _onKey(FocusNode _, KeyEvent e) {
    if (e is! KeyDownEvent) return KeyEventResult.ignored;
    if (e.logicalKey == LogicalKeyboardKey.escape && _showBigQr) {
      _closeBigQr();
      return KeyEventResult.handled;
    }
    if (!_barShown &&
        (e.logicalKey == LogicalKeyboardKey.space ||
            e.logicalKey == LogicalKeyboardKey.enter)) {
      _showBar();
      return KeyEventResult.handled;
    }
    if (_barShown) _showBar();
    return KeyEventResult.ignored;
  }

  bool get _silent => widget.view.room.noAudioStream;

  bool get _gone =>
      widget.view.status == LinkStatus.roomNotFound ||
      widget.view.status == LinkStatus.notMember;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: _cursorShown ? MouseCursor.defer : SystemMouseCursors.none,
      onHover: (_) => _pointerMoved(),
      child: Focus(
        autofocus: true,
        onKeyEvent: _onKey,
        child: GestureDetector(
          behavior: HitTestBehavior.translucent,
          onTap: _showBar,
          child: LayoutBuilder(
            builder: (context, box) {
              final portrait = box.maxWidth < box.maxHeight * 1.2;
              final canvas = portrait ? portraitCanvas : landscapeCanvas;
              return FittedBox(
                child: MediaQuery(
                  data: MediaQuery.of(context)
                      .copyWith(textScaler: TextScaler.noScaling, size: canvas),
                  child: SizedBox.fromSize(
                    size: canvas,
                    child: _canvas(context, canvas, portrait),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _canvas(BuildContext context, Size canvas, bool portrait) {
    final w = canvas.width, h = canvas.height;
    return Stack(
      clipBehavior: Clip.hardEdge,
      children: [
        Positioned.fill(
          child: Transform.translate(
            key: const Key('stage-drift'),
            offset: _offset,
            child: Stack(
              children: [
                Positioned(
                  left: 70,
                  right: 70,
                  top: 24,
                  height: 80,
                  child: _Scaled(
                    scale: portrait ? 1.4 : 1.7,
                    child: _header(context),
                  ),
                ),
                Positioned(
                  left: 43 - queueGlow,
                  top: 112 - queueGlow,
                  width: (portrait ? w - 86 : 1354) + 2 * queueGlow,
                  height: (portrait ? 1300 : h - 136) + queueGlow,
                  child: _queueArea(context),
                ),
                _rail(portrait),
              ],
            ),
          ),
        ),
        Positioned(
          left: (w - 840) / 2,
          width: 840,
          // Centres toasts on the header band.
          top: -26,
          height: 180,
          child: const IgnorePointer(
            child: _Scaled(
              scale: 1.6,
              child: Align(
                alignment: Alignment.topCenter,
                child: ToastLane(maxWidth: 520),
              ),
            ),
          ),
        ),
        Positioned(
          left: (w - 1040) / 2,
          width: 1040,
          bottom: 40,
          height: 110,
          child: _Scaled(scale: 1.4, child: _bar(context)),
        ),
        if (_showBigQr) Positioned.fill(child: _bigQrOverlay(context, canvas)),
      ],
    );
  }

  Widget _queueArea(BuildContext context) {
    // Only the mask's alpha matters.
    final opaque = context.tokens.color(Tk.onSurface);
    return ShaderMask(
      blendMode: BlendMode.dstIn,
      shaderCallback: (r) => LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        stops: [0, 1 - queueFade / r.height, 1],
        colors: [opaque, opaque, Colors.transparent],
      ).createShader(r),
      child: ClipRect(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            queueGlow,
            queueGlow,
            queueGlow,
            0,
          ),
          child: _Scaled(
            scale: tileScale,
            child: _gone ? _goneNotice(context) : _queue(),
          ),
        ),
      ),
    );
  }

  Widget _rail(bool portrait) {
    final qr = Center(
      child: JoinQrPanel(
        key: const Key('stage-qr'),
        roomId: widget.roomId,
        qrSize: portrait ? 220 : 250,
        large: true,
        poller: _join,
      ),
    );
    final poll = _PollCard(
      view: widget.view,
      playing: widget.choreographer.view.nowPlaying,
      queue: widget.choreographer.view.queue,
      serverNow: widget.serverNow,
      choreographer: widget.choreographer,
      pieSize: portrait ? 170 : 220,
    );
    final order = _qrTop ? [qr, poll] : [poll, qr];
    if (portrait) {
      return Positioned(
        left: 70,
        right: 70,
        top: 1440,
        bottom: 60,
        child: Row(
          key: const Key('stage-rail'),
          children: [for (final c in order) Expanded(child: c)],
        ),
      );
    }
    return Positioned(
      right: 70,
      top: 120,
      width: 420,
      bottom: 50,
      child: Column(
        key: const Key('stage-rail'),
        children: [order.first, const Spacer(), order.last],
      ),
    );
  }

  Widget _bigQrOverlay(BuildContext context, Size canvas) => GestureDetector(
    key: const Key('big-qr'),
    behavior: HitTestBehavior.opaque,
    onTap: _closeBigQr,
    child: ColoredBox(
      color: context.tokens.color(Tk.background).withValues(alpha: .88),
      child: Center(
        child: JoinQrPanel(
          roomId: widget.roomId,
          qrSize: canvas.shortestSide * .62,
          large: true,
          poller: _join,
        ),
      ),
    ),
  );

  Widget _queue() => DisplayQueue(
    view: widget.view,
    choreographer: widget.choreographer,
    elapsedMs: widget.heard.elapsedMs,
    progress: widget.progress,
    serverNow: widget.serverNow,
    timeOf: widget.timeOf,
  );

  Widget _goneNotice(BuildContext context) =>
      Center(child: Transform.scale(scale: 1.4, child: widget.strip));

  Widget _header(BuildContext context) {
    final t = context.tokens;
    final text = Theme.of(context).textTheme;
    return Row(
      children: [
        const Wordmark(),
        const SizedBox(width: 20),
        Container(
          width: 7,
          height: 7,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: widget.view.status == LinkStatus.live
                ? context.skin.voteColour(t, keep: true)
                : t.color(Tk.onSurface).withValues(alpha: .3),
          ),
        ),
        const SizedBox(width: 8),
        // Not Flexible: its unused share would trail the row, pulling the pill in.
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 180),
          child: Text(
            widget.roomId,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: text.titleSmall?.copyWith(
              color: t.color(Tk.onSurface).withValues(alpha: .62),
            ),
          ),
        ),
        Expanded(flex: 2, child: Center(child: _gone ? null : widget.strip)),
        if (!_gone)
          Expanded(
            flex: 3,
            child: Align(
              alignment: Alignment.centerRight,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: _silent
                    ? null
                    : ValueListenableBuilder(
                        valueListenable: widget.speaker,
                        builder: (context, status, _) => SpeakerPill(
                          status: status,
                          onStart: widget.onStartSpeaker,
                        ),
                      ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _bar(BuildContext context) {
    final motion = MotionScope.of(context).profile;
    return Center(
      child: IgnorePointer(
        ignoring: !_barShown,
        child: AnimatedOpacity(
          opacity: _barShown ? 1 : 0,
          duration: motion.fade,
          curve: motion.fadeCurve,
          child: Card(
            key: const Key('display-bar'),
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: FittedBox(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (!_gone && !_silent)
                      ValueListenableBuilder(
                        valueListenable: widget.speaker,
                        builder: (context, status, _) => _speakerButton(status),
                      ),
                    if (widget.cuesOn case final cues?) ...[
                      const SizedBox(width: 8),
                      ValueListenableBuilder(
                        valueListenable: cues,
                        builder: (context, on, _) => OutlinedButton.icon(
                          key: const Key('toggle-cues'),
                          onPressed: () {
                            widget.onCues?.call(!on);
                            _showBar();
                          },
                          icon: Icon(
                            on
                                ? Icons.notifications_active
                                : Icons.notifications_off,
                          ),
                          label: Text(on ? 'Sounds on' : 'Sounds off'),
                        ),
                      ),
                    ],
                    const SizedBox(width: 8),
                    OutlinedButton.icon(
                      onPressed: () {
                        widget.onFullscreen();
                        _showBar();
                      },
                      icon: const Icon(Icons.fullscreen),
                      label: const Text('Full screen'),
                    ),
                    const SizedBox(width: 8),
                    ValueListenableBuilder(
                      valueListenable: _join,
                      builder: (context, code, _) => OutlinedButton.icon(
                        key: const Key('show-big-qr'),
                        onPressed: joinCodeShown(code) ? _openBigQr : null,
                        icon: const Icon(Icons.qr_code_2),
                        label: const Text('Show join QR'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _speakerButton(SpeakerStatus status) {
    final running = switch (status) {
      SpeakerStatus.off || SpeakerStatus.blocked => false,
      _ => true,
    };
    return running
        ? OutlinedButton.icon(
            onPressed: () {
              widget.onStopSpeaker();
              _showBar();
            },
            icon: const Icon(Icons.volume_off),
            label: const Text('Stop speaker'),
          )
        : FilledButton.icon(
            onPressed: () {
              widget.onStartSpeaker();
              _showBar();
            },
            icon: const Icon(Icons.volume_up),
            label: const Text('Start speaker'),
          );
  }
}

/// Lays [child] out at 1/[scale] of the space it is given, then scales it up.
class _Scaled extends StatelessWidget {
  const _Scaled({required this.scale, required this.child});

  final double scale;
  final Widget child;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) => FittedBox(
      fit: BoxFit.fill,
      alignment: Alignment.topLeft,
      child: SizedBox(
        width: box.maxWidth / scale,
        height: box.maxHeight / scale,
        child: child,
      ),
    ),
  );
}

class SpeakerPill extends StatelessWidget {
  const SpeakerPill({super.key, required this.status, required this.onStart});

  final SpeakerStatus status;
  final VoidCallback onStart;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final style = Theme.of(context).textTheme.titleSmall
        ?.copyWith(color: t.color(Tk.onSurface).withValues(alpha: .62));
    final (label, icon) = switch (status) {
      SpeakerStatus.off => ('Speaker off', Icons.volume_off),
      SpeakerStatus.blocked => (
        'Tap anywhere to start the speaker',
        Icons.volume_off,
      ),
      SpeakerStatus.connecting => (
        'Connecting to the stream…',
        Icons.volume_up,
      ),
      SpeakerStatus.playing => ('Speaker on', Icons.volume_up),
      SpeakerStatus.retrying => (
        'Stream lost, reconnecting…',
        Icons.volume_mute,
      ),
    };
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 16, color: style?.color),
        const SizedBox(width: 6),
        Text(label, style: style),
        if (status == SpeakerStatus.off || status == SpeakerStatus.blocked) ...[
          const SizedBox(width: 10),
          FilledButton(
            key: const Key('start-speaker'),
            onPressed: onStart,
            child: Text(
              status == SpeakerStatus.blocked
                  ? 'Tap to start'
                  : 'Start speaker',
            ),
          ),
        ],
      ],
    );
  }
}

/// The featured poll, drawn large for the room to follow.
class _PollCard extends StatelessWidget {
  const _PollCard({
    required this.view,
    required this.playing,
    required this.queue,
    required this.serverNow,
    required this.choreographer,
    required this.pieSize,
  });

  final RoomView view;
  final double pieSize;
  final QueueEntry? playing;
  final List<QueueEntry> queue;
  final int? Function() serverNow;
  final QueueChoreographer choreographer;

  @override
  Widget build(BuildContext context) {
    final motion = MotionScope.of(context).profile;
    final e = featuredPoll(playing, queue);
    return AnimatedSize(
      duration: motion.standard,
      curve: motion.move,
      alignment: Alignment.topCenter,
      child: e == null
          ? const SizedBox(width: double.infinity)
          : PollSlot(
              key: ValueKey('card-poll-${e.id}'),
              entry: e,
              serverNow: serverNow,
              cue: choreographer.cueFor(e.id),
              live: choreographer.live,
              effects: false,
              builder: (context, poll, _) => poll == null
                  ? const SizedBox(width: double.infinity)
                  : _card(context, e, poll),
            ),
    );
  }

  Widget _card(BuildContext context, QueueEntry e, PollData poll) {
    final text = Theme.of(context).textTheme;
    final t = context.tokens;
    final status =
        poll.controls?.status ??
        '${poll.keep.length} keep · ${poll.skip.length} skip';
    return SizedBox(
      width: double.infinity,
      child: Card(
        key: const Key('stage-poll'),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 28, 24, 26),
          child: Column(
            children: [
              context.skin.pollPie(
                context,
                spectatorPoll(poll)!,
                size: pieSize,
              ),
              const SizedBox(height: 18),
              Text(
                'Skip vote on ${e.track.title}',
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: text.headlineMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                status,
                textAlign: TextAlign.center,
                style: text.titleLarge?.copyWith(
                  color: t.color(Tk.onSurface).withValues(alpha: .62),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
