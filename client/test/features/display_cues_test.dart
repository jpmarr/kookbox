import 'package:fixnum/fixnum.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kookbox_client/features/display/display_cues.dart';
import 'package:kookbox_client/fx/sound_cues.dart';
import 'package:kookbox_client/net/room_connection.dart';
import 'package:kookbox_client/protocol/protocol.dart';
import 'package:kookbox_client/skin/registry.dart';
import 'package:kookbox_client/state/room_state.dart';

import '../support/fakes.dart';

const _all = {
  'sound.request': 'pop',
  'sound.pollStart': 'chime',
  'sound.pollEnd': 'ding',
  'sound.track': 'whoosh',
  'sound.event': 'sleigh-bell',
};

ResolvedTheme _theme({String event = '', Map<String, String> sounds = _all}) =>
    ResolvedTheme(
      skinId: 'neo-gel',
      tokens: {
        for (final MapEntry(:key, :value) in sounds.entries)
          key: TokenValue(choice: value),
      }.entries,
      activeEventId: event,
    );

void main() {
  final skins = ProviderContainer().read(skinRegistryProvider);
  late FakeBrowser browser;
  late DisplayCues cues;
  var clock = 0.0;

  List<String> played() => [
    for (final url in browser.otherAudio[cueAudioId]!.played)
      url.split('/').last.replaceAll('.wav', ''),
  ];

  RoomView view(
    Event? event, {
    ResolvedTheme? theme,
    bool replayed = false,
    LinkStatus status = LinkStatus.live,
  }) => RoomView(
    status,
    RoomState(roomId: 'main', theme: theme ?? _theme()),
    replayed: replayed,
    event: event,
  );

  Future<void> send(RoomView v) async {
    clock += 5000;
    browser.monotonicMs = clock;
    cues.onView(v);
    await pumpEventQueue();
  }

  Event queued(QueueChangeReason reason) => Event(
    seq: Int64(2),
    queueChanged: QueueChanged(
      reason: reason,
      ops: [QueueOp(insert: QueueInsert(entry: entry('r1')))],
    ),
  );

  setUp(() {
    browser = FakeBrowser();
    cues = DisplayCues(SoundCuePlayer(browser), skins);
  });

  test('live room events play their cues', () async {
    await send(
      view(queued(QueueChangeReason.QUEUE_CHANGE_REASON_TRACK_REQUESTED)),
    );
    await send(view(Event(pollStarted: PollStarted(entryId: 'r1'))));
    await send(view(Event(pollEnded: PollEnded(entryId: 'r1'))));
    await send(view(Event(pollCancelled: PollCancelled(entryId: 'r1'))));
    await send(view(queued(QueueChangeReason.QUEUE_CHANGE_REASON_FILLER)));
    expect(played(), ['pop', 'chime', 'ding']);
  });

  test('replays, snapshots and a link that is not live stay silent', () async {
    final req = queued(QueueChangeReason.QUEUE_CHANGE_REASON_TRACK_REQUESTED);
    await send(view(req, replayed: true));
    await send(view(req, status: LinkStatus.reconnecting));
    await send(view(Event(snapshot: Snapshot())));
    await send(view(null));
    expect(played(), isEmpty);
  });

  test('the track cue waits until the room hears the new track', () async {
    await send(view(Event(trackChanged: TrackChanged(entry: entry('t2')))));
    cues.onHeard('t1', _theme());
    await pumpEventQueue();
    expect(played(), isEmpty);
    cues.onHeard('t2', _theme());
    cues.onHeard('t2', _theme());
    await pumpEventQueue();
    expect(played(), ['whoosh']);
  });

  test('track cues wait in order while the speaker lags', () async {
    await send(view(Event(trackChanged: TrackChanged(entry: entry('t2')))));
    await send(view(Event(trackChanged: TrackChanged(entry: entry('t3')))));
    cues.onHeard('t2', _theme());
    await pumpEventQueue();
    browser.monotonicMs += 5000;
    cues.onHeard('t3', _theme());
    await pumpEventQueue();
    expect(played(), ['whoosh', 'whoosh']);
  });

  test('a snapshot disarms a pending track cue', () async {
    await send(view(Event(trackChanged: TrackChanged(entry: entry('t2')))));
    await send(view(Event(snapshot: Snapshot())));
    cues.onHeard('t2', _theme());
    await pumpEventQueue();
    expect(played(), isEmpty);
  });

  test('an event cue plays once per event, from the new theme', () async {
    cues.seed(view(null, theme: _theme(event: 'party')));
    final xmas = _theme(
      event: 'christmas',
      sounds: {'sound.event': 'sleigh-bell'},
    );
    await send(
      view(
        Event(
          themeChanged: ThemeChanged(theme: _theme(event: 'party')),
        ),
        theme: _theme(event: 'party'),
      ),
    );
    await send(
      view(
        Event(themeChanged: ThemeChanged(theme: xmas)),
        theme: xmas,
      ),
    );
    await send(
      view(
        Event(themeChanged: ThemeChanged(theme: _theme())),
        theme: _theme(),
      ),
    );
    await send(
      view(
        Event(themeChanged: ThemeChanged(theme: xmas)),
        theme: xmas,
      ),
    );
    expect(played(), ['sleigh-bell']);
  });

  test('an event active on a replay is not announced later', () async {
    final xmas = _theme(event: 'christmas');
    await send(
      view(
        Event(themeChanged: ThemeChanged(theme: xmas)),
        theme: xmas,
        replayed: true,
      ),
    );
    await send(
      view(
        Event(themeChanged: ThemeChanged(theme: xmas)),
        theme: xmas,
      ),
    );
    expect(played(), isEmpty);
  });
}
