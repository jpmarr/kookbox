import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../fx/sound_cues.dart';
import '../../net/backoff.dart';
import '../../net/room_connection.dart';
import '../../platform/browser.dart';
import '../../protocol/protocol.dart';
import '../../skin/registry.dart';
import '../../state/room_state.dart';
import '../../state/providers.dart';
import '../../ui/room_theme_sync.dart';
import '../../domain/choreography.dart';
import '../../motion/queue_choreographer.dart';
import '../room/notice_feed.dart';
import '../room/play_queue.dart';
import '../room/status_strip.dart';
import 'display_cues.dart';
import 'display_stage.dart';
import 'heard.dart';
import 'heard_now_playing.dart';
import 'perf_log.dart';
import 'pairing_screen.dart';
import 'speaker.dart';

class DisplayPage extends ConsumerWidget {
  const DisplayPage({super.key, this.room});

  final String? room;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionProvider);
    if (session.unreachable) return const SessionRetry();
    final asked = room;
    final id =
        session.displayRoom ??
        (asked != null && session.room(asked) != null ? asked : null);
    if (id == null) return const PairingScreen();
    return DisplayRoomView(key: ValueKey(id), roomId: id);
  }
}

class SessionRetry extends ConsumerStatefulWidget {
  const SessionRetry({super.key});

  @override
  ConsumerState<SessionRetry> createState() => _SessionRetryState();
}

class _SessionRetryState extends ConsumerState<SessionRetry> {
  final _backoff = Backoff(
    initial: const Duration(seconds: 2),
    max: const Duration(seconds: 30),
  );
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _schedule();
  }

  void _schedule() {
    final d = _backoff.next();
    _timer = Timer(d < sessionRetryFloor ? sessionRetryFloor : d, _retry);
  }

  Future<void> _retry() async {
    await ref.read(sessionProvider.notifier).start();
    if (mounted && ref.read(sessionProvider).unreachable) _schedule();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              "Can't reach kookbox right now.",
              key: Key('display-link-down'),
            ),
            SizedBox(height: 16),
            CircularProgressIndicator(),
          ],
        ),
      ),
    );
  }
}

const sessionRetryFloor = Duration(seconds: 1);

class DisplayRoomView extends ConsumerStatefulWidget {
  const DisplayRoomView({super.key, required this.roomId});

  final String roomId;

  @override
  ConsumerState<DisplayRoomView> createState() => _DisplayRoomViewState();
}

const speakerSetting = 'kookbox.speaker';
const cuesSetting = 'kookbox.cues';

class _DisplayRoomViewState extends ConsumerState<DisplayRoomView> {
  late final Speaker _speaker;
  late final SoundCuePlayer _cuePlayer;
  late final DisplayCues _cues;
  final _cuesOn = ValueNotifier(true);
  late final StreamSubscription<void> _wakeups;
  void Function()? _cancelGesture;
  late final bool _syncDebug;
  late final QueueChoreographer _queue = QueueChoreographer(
    QueueView.of(ref.read(roomProvider(widget.roomId)).room),
  );
  PerfLog? _perf;
  QueueEntry? _heard;
  var _heardSeen = false;

  @override
  void initState() {
    super.initState();
    final browser = ref.read(browserProvider);
    _syncDebug = browser.base.queryParameters['syncdebug'] == '1';
    if (browser.base.queryParameters['perf'] == '1') _perf = PerfLog();
    _speaker = Speaker(
      roomId: widget.roomId,
      audio: browser.createAudio(),
      fetch: (path) => browser.api('GET', path),
    )..addListener(_speakerChanged);
    _wakeups = browser.wakeups.listen((_) => _speaker.wake());
    if (!ref.read(roomProvider(widget.roomId)).room.noAudioStream) {
      _autoStart();
    }
    final query = browser.base.queryParameters;
    _cuePlayer = SoundCuePlayer(
      browser,
      debug: query['cuedebug'] == '1',
      primeOnGesture: true,
    );
    _cues = DisplayCues(_cuePlayer, ref.read(skinRegistryProvider))
      ..seed(ref.read(roomProvider(widget.roomId)));
    _cuesOn
      ..value =
          query['cues'] != 'off' && _readSetting(browser, cuesSetting) != 'off'
      ..addListener(() => _cuePlayer.muted = !_cuesOn.value);
    _cuePlayer.muted = !_cuesOn.value;
  }

  void _setCues(bool on) {
    _cuesOn.value = on;
    _saveSetting(cuesSetting, on ? null : 'off');
  }

  void _speakerChanged() {
    final blocked = _speaker.value == SpeakerStatus.blocked;
    if (blocked && _cancelGesture == null) {
      _cancelGesture = ref
          .read(browserProvider)
          .onActivation(_speaker.startFromGesture);
    } else if (!blocked) {
      _cancelGesture?.call();
      _cancelGesture = null;
    }
  }

  String? _readSetting(Browser browser, String key) {
    try {
      return browser.readSetting(key);
    } catch (_) {
      return null;
    }
  }

  void _saveSetting(String key, String? value) {
    try {
      ref.read(browserProvider).writeSetting(key, value);
    } catch (_) {}
  }

  void _autoStart() {
    if (_readSetting(ref.read(browserProvider), speakerSetting) != 'off') {
      unawaited(_speaker.start());
    }
  }

  void _startSpeaker() {
    _speaker.startFromGesture();
    _saveSetting(speakerSetting, null);
  }

  void _stopSpeaker() {
    _speaker.stop();
    _saveSetting(speakerSetting, 'off');
  }

  void _logShown(String? entryId) {
    // ignore: avoid_print
    print(
      'display-now-playing ${entryId ?? '-'} '
      '${ref.read(browserProvider).monotonicMs.toStringAsFixed(1)}',
    );
  }

  @override
  void dispose() {
    _cancelGesture?.call();
    unawaited(_wakeups.cancel());
    _speaker.dispose();
    _cuePlayer.dispose();
    _cuesOn.dispose();
    _queue.dispose();
    _perf?.dispose();
    super.dispose();
  }

  void _roomChanged(RoomView? prev, RoomView next) {
    _cues.onView(next);
    if (prev == null || identical(prev.room, next.room) || !_heardSeen) return;
    final heard = _heard == null ? null : _latest(next.room, _heard!);
    _heard = heard;
    _queue.push(heardView(next.room, heard), live: liveStep(prev, next));
  }

  void _heardChanged(RoomView view, Heard heard) {
    if (_speaker.value == SpeakerStatus.off ||
        _speaker.value == SpeakerStatus.blocked ||
        _speaker.anchored.value) {
      _cues.onHeard(heard.entry?.id, view.room.theme);
    }
    final first = !_heardSeen;
    if (!first && heard.entry?.id == _heard?.id) return;
    _heardSeen = true;
    _heard = heard.entry;
    _queue.push(
      heardView(view.room, heard.entry),
      live: !first && view.status == LinkStatus.live,
    );
  }

  String _clockText(int serverMs) {
    final view = ref.read(roomProvider(widget.roomId));
    final local = serverMs - (view.serverOffsetMs ?? 0);
    return MaterialLocalizations.of(context).formatTimeOfDay(
      TimeOfDay.fromDateTime(DateTime.fromMillisecondsSinceEpoch(local)),
      alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
    );
  }

  int? _serverNow() => ref
      .read(roomProvider(widget.roomId))
      .serverNow(DateTime.now().millisecondsSinceEpoch);

  @override
  Widget build(BuildContext context) {
    final view = ref.watch(roomProvider(widget.roomId));
    ref.listen(roomProvider(widget.roomId), _roomChanged);
    ref.listen(
      roomProvider(widget.roomId).select((v) => v.room.noAudioStream),
      (_, silent) => silent ? _speaker.stop() : _autoStart(),
    );
    ref.listen(roomProvider(widget.roomId).select((v) => v.status), (_, s) {
      if (s == LinkStatus.roomNotFound || s == LinkStatus.notMember) {
        _speaker.stop();
      }
      if (s == LinkStatus.unauthorized) {
        ref.read(sessionProvider.notifier).signedOutByServer();
      }
    });
    final room = ref.read(roomProvider(widget.roomId).notifier);
    return RoomThemeSync(
      roomId: widget.roomId,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: Stack(
          fit: StackFit.expand,
          children: [
            RoomNoticeFeed(
              key: ValueKey('display-notices-${widget.roomId}'),
              roomId: widget.roomId,
              send: room.send,
              spectator: true,
            ),
            Positioned.fill(
              child: HeardNowPlaying(
                room: view.room,
                speaker: _speaker,
                serverNow: _serverNow,
                onShown: _syncDebug ? _logShown : null,
                builder: (context, heard, progress) {
                  _heardChanged(view, heard);
                  return DisplayStage(
                    roomId: widget.roomId,
                    view: view,
                    heard: heard,
                    progress: progress,
                    choreographer: _queue,
                    speaker: _speaker,
                    onStartSpeaker: _startSpeaker,
                    onStopSpeaker: _stopSpeaker,
                    onFullscreen: ref.read(browserProvider).toggleFullscreen,
                    serverNow: _serverNow,
                    timeOf: _clockText,
                    cuesOn: _cuesOn,
                    onCues: _setCues,
                    strip: RoomStatusStrip(
                      view: view,
                      personal: false,
                      onRetry: room.retryNow,
                      onReload: () => ref.read(browserProvider).reload(),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// [e] as [room] now has it, with any newer poll or lock.
QueueEntry _latest(RoomState room, QueueEntry e) {
  for (final c in [?room.nowPlaying, ...room.queue]) {
    if (c.id == e.id) return c;
  }
  for (final p in room.played) {
    if (p.entry.id == e.id) return p.entry;
  }
  return e;
}
