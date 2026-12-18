import 'dart:async';
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../net/backoff.dart';
import '../../net/room_connection.dart';
import '../../platform/browser.dart';
import '../../state/providers.dart';
import '../../ui/room_theme_sync.dart';
import '../room/queue_view.dart';
import '../room/status_strip.dart';
import 'heard_now_playing.dart';
import 'join_qr_panel.dart';
import 'pairing_screen.dart';
import 'speaker.dart';

class DisplayPage extends ConsumerWidget {
  const DisplayPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionProvider);
    if (session.unreachable) return const SessionRetry();
    final room = session.displayRoom;
    if (room == null) return const PairingScreen();
    return DisplayRoomView(key: ValueKey(room), roomId: room);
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

class _DisplayRoomViewState extends ConsumerState<DisplayRoomView> {
  late final Speaker _speaker;
  late final StreamSubscription<void> _wakeups;
  void Function()? _cancelGesture;
  late final bool _syncDebug;

  @override
  void initState() {
    super.initState();
    final browser = ref.read(browserProvider);
    _syncDebug = browser.base.queryParameters['syncdebug'] == '1';
    _speaker = Speaker(
      roomId: widget.roomId,
      audio: browser.createAudio(),
      fetch: (path) => browser.api('GET', path),
    )..addListener(_speakerChanged);
    _wakeups = browser.wakeups.listen((_) => _speaker.wake());
    if (_readSetting(browser) != 'off') unawaited(_speaker.start());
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

  String? _readSetting(Browser browser) {
    try {
      return browser.readSetting(speakerSetting);
    } catch (_) {
      return null;
    }
  }

  void _saveSetting(String? value) {
    try {
      ref.read(browserProvider).writeSetting(speakerSetting, value);
    } catch (_) {}
  }

  void _startSpeaker() {
    _speaker.startFromGesture();
    _saveSetting(null);
  }

  void _stopSpeaker() {
    _speaker.stop();
    _saveSetting('off');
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
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final view = ref.watch(roomProvider(widget.roomId));
    ref.listen(roomProvider(widget.roomId).select((v) => v.status), (_, s) {
      if (s == LinkStatus.roomNotFound || s == LinkStatus.notMember) {
        _speaker.stop();
      }
      if (s == LinkStatus.unauthorized) {
        ref.read(sessionProvider.notifier).signedOutByServer();
      }
    });
    final content = [
      RoomStatusStrip(
        view: view,
        personal: false,
        onRetry: ref.read(roomProvider(widget.roomId).notifier).retryNow,
        onReload: () => ref.read(browserProvider).reload(),
      ),
      if (view.status != LinkStatus.roomNotFound &&
          view.status != LinkStatus.notMember)
        ValueListenableBuilder(
          valueListenable: _speaker,
          builder: (context, status, _) => SpeakerControl(
            status: status,
            onStart: _startSpeaker,
            onStop: _stopSpeaker,
          ),
        ),
      HeardNowPlaying(
        room: view.room,
        speaker: _speaker,
        onShown: _syncDebug ? _logShown : null,
      ),
      const Divider(),
      QueueList(queue: view.room.queue, large: true),
    ];
    return RoomThemeSync(
      roomId: widget.roomId,
      child: Scaffold(
        body: SafeArea(
          child: LayoutBuilder(
            builder: (context, box) {
              final side = box.maxWidth >= 720 || box.maxWidth > box.maxHeight;
              if (!side) {
                return ListView(
                  padding: const EdgeInsets.all(24),
                  children: [
                    Center(child: JoinQrPanel(roomId: widget.roomId)),
                    ...content,
                  ],
                );
              }
              final qr = min(
                200.0,
                min(box.maxWidth * 0.3, box.maxHeight * 0.5),
              );
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: ListView(
                      padding: const EdgeInsets.all(24),
                      children: content,
                    ),
                  ),
                  SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(0, 16, 16, 16),
                    child: JoinQrPanel(roomId: widget.roomId, qrSize: qr),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class SpeakerControl extends StatelessWidget {
  const SpeakerControl({
    super.key,
    required this.status,
    required this.onStart,
    required this.onStop,
  });

  final SpeakerStatus status;
  final VoidCallback onStart;
  final VoidCallback onStop;

  @override
  Widget build(BuildContext context) {
    final (label, running) = switch (status) {
      SpeakerStatus.off => ('Speaker off', false),
      SpeakerStatus.blocked => ('Tap anywhere to start the speaker', false),
      SpeakerStatus.connecting => ('Connecting to the stream…', true),
      SpeakerStatus.playing => ('Speaker on', true),
      SpeakerStatus.retrying => ('Stream lost, reconnecting…', true),
    };
    return ListTile(
      leading: Icon(running ? Icons.volume_up : Icons.volume_off),
      title: Text(label),
      trailing: running
          ? OutlinedButton(onPressed: onStop, child: const Text('Stop speaker'))
          : FilledButton(
              key: const Key('start-speaker'),
              onPressed: onStart,
              child: Text(
                status == SpeakerStatus.blocked
                    ? 'Tap to start'
                    : 'Start speaker',
              ),
            ),
    );
  }
}
