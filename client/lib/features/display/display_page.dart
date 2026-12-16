import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../state/providers.dart';
import '../../net/room_connection.dart';
import '../room/queue_view.dart';
import '../signin/signed_out.dart';
import 'speaker.dart';

class DisplayPage extends ConsumerStatefulWidget {
  const DisplayPage({super.key, required this.roomId});

  final String roomId;

  @override
  ConsumerState<DisplayPage> createState() => _DisplayPageState();
}

class _DisplayPageState extends ConsumerState<DisplayPage> {
  late final Speaker _speaker;

  @override
  void initState() {
    super.initState();
    _speaker = Speaker(
      roomId: widget.roomId,
      audio: ref.read(browserProvider).createAudio(),
    );
  }

  @override
  void dispose() {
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
    });
    redirectWhenSignedOut(
      ref,
      context,
      widget.roomId,
      Uri(
        path: '/display',
        queryParameters: {'room': widget.roomId},
      ).toString(),
    );
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            LinkBanner(
              status: view.status,
              onReload: () => ref.read(browserProvider).reload(),
            ),
            if (view.status != LinkStatus.roomNotFound &&
                view.status != LinkStatus.notMember)
              ValueListenableBuilder(
                valueListenable: _speaker,
                builder: (context, status, _) => SpeakerControl(
                  status: status,
                  onStart: _speaker.start,
                  onStop: _speaker.stop,
                ),
              ),
            NowPlaying(entry: view.room.nowPlaying, large: true),
            const Divider(),
            QueueList(queue: view.room.queue, large: true),
          ],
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
      SpeakerStatus.blocked => ('The browser blocked playback', false),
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
