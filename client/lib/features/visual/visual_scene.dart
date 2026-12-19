import 'package:fixnum/fixnum.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../../domain/choreography.dart';
import '../../motion/queue_choreographer.dart';
import '../../net/room_connection.dart';
import '../../protocol/protocol.dart' hide ResolvedTheme;
import '../../skin/skin.dart';
import '../../skin/skin_scope.dart';
import '../../state/room_state.dart';
import '../../theme/core_tokens.dart';
import '../../ui/ambient_art.dart';
import '../admin/preview_fixtures.dart';
import '../display/display_stage.dart';
import '../display/heard.dart';
import '../display/speaker.dart';
import '../room/play_queue.dart';
import '../skins_demo/samples.dart';

enum VisualScene {
  queue(Size(390, 844)),
  polls(Size(390, 844)),
  toasts(Size(390, 844)),
  display(Size(1280, 720));

  const VisualScene(this.viewport);

  final Size viewport;

  static VisualScene? parse(String? name) =>
      values.where((s) => s.name == name).firstOrNull;
}

const visualRoom = 'main';
const visualNowMs = 200000;

RoomState visualRoomState({bool comment = false}) {
  final playing = samplePlaying.deepCopy();
  final queue = [for (final e in sampleQueue) e.deepCopy()];
  if (comment) {
    queue[2]
      ..dedication = 'One for Ben, who fixed the build at 2am'
      ..dedicatedToUserId = 'demo:Ben'
      ..dedicatedToName = 'Ben'
      ..dedicatedToAvatar = 'bolt:amber';
  }
  queue[1].poll = Poll(
    keepUserIds: ['demo:Ben'],
    skipUserIds: ['demo:Cat', 'demo:Dee'],
    endsAtUnixMs: Int64(visualNowMs + 20000),
    durationMs: 30000,
  );
  final s = applyEvent(
    RoomState(roomId: visualRoom),
    Event(
      roomId: visualRoom,
      seq: Int64(1),
      snapshot: Snapshot(
        epoch: 'visual',
        nowPlaying: playing,
        nowPlayingStartsAtStreamPosMs: Int64(0),
        nowPlayingProgress: Progress(
          atStreamPosMs: Int64(90000),
          elapsedMs: 90000,
          running: false,
          atUnixMs: Int64(visualNowMs),
        ),
        queue: queue,
      ),
    ),
  );
  return s;
}

class VisualSceneView extends StatefulWidget {
  const VisualSceneView({super.key, required this.scene});

  final VisualScene scene;

  @override
  State<VisualSceneView> createState() => _VisualSceneViewState();
}

class _VisualSceneViewState extends State<VisualSceneView> {
  late final _state = visualRoomState(
    comment: widget.scene == VisualScene.queue,
  );
  late final _view = RoomView(LinkStatus.live, _state, serverOffsetMs: 0);
  late final _queue = QueueChoreographer(QueueView.of(_state));
  final _progress = ValueNotifier<double>(.42);
  final _speaker = ValueNotifier(SpeakerStatus.playing);

  @override
  void dispose() {
    _queue.dispose();
    _progress.dispose();
    _speaker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AmbientArtSync(
    url: _state.nowPlaying?.track.artUrl,
    child: Scaffold(
      backgroundColor: Colors.transparent,
      body: switch (widget.scene) {
        VisualScene.queue => PlayQueue(
          view: _view,
          choreographer: _queue,
          send: (_) async => Result(),
          onFind: (_) {},
          self: 'demo:Ben',
          canVote: true,
          canSkip: true,
          clock: () => visualNowMs,
        ),
        VisualScene.polls => const _Polls(),
        VisualScene.toasts => const _Toasts(),
        VisualScene.display => DisplayStage(
          roomId: visualRoom,
          view: _view,
          heard: Heard(_state.nowPlaying, elapsedMs: 90000),
          progress: _progress,
          choreographer: _queue,
          speaker: _speaker,
          onStartSpeaker: () {},
          onStopSpeaker: () {},
          onFullscreen: () {},
          serverNow: () => visualNowMs,
          timeOf: (_) => '21:30',
          drift: false,
        ),
      },
    ),
  );
}

class _Polls extends StatelessWidget {
  const _Polls();

  static const _states = [
    (PollPhase.running, <String>['a'], <String>['b'], .8),
    (PollPhase.running, <String>['a', 'b', 'c'], <String>['d'], .5),
    (PollPhase.running, <String>['a'], <String>['b', 'c', 'd'], .2),
    (PollPhase.kept, <String>['a', 'b', 'c'], <String>['d'], 0.0),
    (PollPhase.votedOff, <String>['a'], <String>['b', 'c'], 0.0),
  ];

  @override
  Widget build(BuildContext context) {
    final s = context.skin;
    final u = context.tokens.number(Tk.spaceUnit);
    return Padding(
      padding: EdgeInsets.all(u * 2),
      child: Wrap(
        spacing: u * 3,
        runSpacing: u * 3,
        children: [
          for (final (phase, keep, skip, left) in _states)
            s.pollPie(
              context,
              PollData(
                keep: keep,
                skip: skip,
                remaining: _Fixed(left),
                phase: phase,
                animate: false,
              ),
            ),
        ],
      ),
    );
  }
}

class _Fixed extends ValueListenable<double> {
  const _Fixed(this.value);

  @override
  final double value;

  @override
  void addListener(VoidCallback listener) {}

  @override
  void removeListener(VoidCallback listener) {}
}

class _Toasts extends StatelessWidget {
  const _Toasts();

  @override
  Widget build(BuildContext context) {
    final s = context.skin;
    final u = context.tokens.number(Tk.spaceUnit);
    return ListView(
      padding: EdgeInsets.all(u * 2),
      children: [
        for (final d in toastSamples(() {}))
          Padding(
            padding: EdgeInsets.only(bottom: u),
            child: Align(
              alignment: Alignment.centerLeft,
              child: s.toast(context, d),
            ),
          ),
        Wrap(
          spacing: u,
          runSpacing: u,
          children: [
            for (final d in statusSamples) s.statusOverlay(context, d),
          ],
        ),
        SizedBox(height: u * 2),
        for (final line in stripSamples)
          Padding(
            padding: EdgeInsets.only(bottom: u),
            child: s.quotaStrip(context, QuotaData(line: line)),
          ),
        s.balloon(
          context,
          const BalloonData(
            text: 'This one is for everyone still dancing',
            author: 'Ana',
          ),
        ),
      ],
    );
  }
}
