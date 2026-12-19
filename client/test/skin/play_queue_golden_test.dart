@Tags(['golden'])
library;

import 'dart:io';

import 'package:fixnum/fixnum.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:kookbox_client/skin/skin.dart';
import 'package:kookbox_client/domain/choreography.dart';
import 'package:kookbox_client/features/room/play_queue.dart';
import 'package:kookbox_client/features/room/room_dock.dart';
import 'package:kookbox_client/motion/queue_choreographer.dart';
import 'package:kookbox_client/net/room_connection.dart';
import 'package:kookbox_client/protocol/protocol.dart';
import 'package:kookbox_client/state/room_state.dart';

import '../support/skinned.dart';

const _room = 'main';

const _avatars = {
  'Dee': 'headphones:teal',
  'Kim': 'star:pink',
  'Rob': 'bolt:amber',
};

QueueEntry _e(
  String id,
  String title,
  String artist, {
  String? by,
  String dedication = '',
  String? to,
  bool locked = false,
  Poll? poll,
}) {
  final e = QueueEntry(
    id: id,
    track: Track(
      ref: TrackRef(source: 'local', id: id),
      title: title,
      artist: artist,
      album: 'Demo',
      durationMs: 240000,
    ),
    requestedByUserId: by == null ? null : 'u:${by.toLowerCase()}',
    requestedByName: by,
    requestedByAvatar: _avatars[by],
    dedication: dedication,
    dedicatedToUserId: to == null ? null : 'u:${to.toLowerCase()}',
    dedicatedToName: to,
    dedicatedToAvatar: _avatars[to],
    locked: locked,
  );
  if (poll != null) e.poll = poll;
  return e;
}

RoomState _state() {
  final teardrop = _e('h', 'Teardrop', 'Massive Attack', by: 'Sam');
  final hill = _e(
    'np',
    'Running Up That Hill',
    'Kate Bush',
    by: 'Dee',
    dedication: "This one's for the whole of accounts!",
    to: 'Kim',
  );
  var s = applyEvent(
    RoomState(roomId: _room),
    Event(
      roomId: _room,
      seq: Int64(1),
      snapshot: Snapshot(
        epoch: 'e1',
        nowPlaying: teardrop,
        nowPlayingStartsAtStreamPosMs: Int64(0),
        nowPlayingProgress: Progress(
          atStreamPosMs: Int64(0),
          running: true,
          atUnixMs: Int64(0),
        ),
        queue: [
          hill,
          _e(
            'a',
            'Dreams',
            'Fleetwood Mac',
            by: 'Ali',
            dedication: 'Happy birthday!',
            to: 'Sam',
          ),
          _e(
            'b',
            'Everybody Wants to Rule the World',
            'Tears for Fears',
            by: 'Rob',
            poll: Poll(
              keepUserIds: ['u:rob'],
              skipUserIds: ['u:sam', 'u:kim'],
              endsAtUnixMs: Int64(220000),
              durationMs: 30000,
            ),
          ),
          _e('c', 'Midnight City', 'M83', locked: true),
          _e('d', 'Heart of Glass', 'Blondie', by: 'Dee'),
        ],
      ),
    ),
  );
  s = applyEvent(
    s,
    Event(
      roomId: _room,
      seq: Int64(2),
      atUnixMs: Int64(100000),
      trackChanged: TrackChanged(
        entry: hill,
        startsAtStreamPosMs: Int64(100000),
        previous: TrackEnding(
          entryId: teardrop.id,
          reason: QueueChangeReason.QUEUE_CHANGE_REASON_TRACK_SKIPPED,
          byUserId: 'u:sam',
          byName: 'Sam',
          elapsedMs: 95000,
        ),
      ),
    ),
  );
  s = applyEvent(
    s,
    Event(
      roomId: _room,
      atUnixMs: Int64(100000),
      progressChanged: ProgressChanged(
        entryId: 'np',
        progress: Progress(
          atStreamPosMs: Int64(100000),
          running: true,
          atUnixMs: Int64(100000),
        ),
      ),
    ),
  );
  return applyEvent(
    s,
    Event(
      roomId: _room,
      seq: Int64(3),
      queueChanged: QueueChanged(
        reason: QueueChangeReason.QUEUE_CHANGE_REASON_TRACK_SKIPPED,
        byUserId: 'u:sam',
        ops: [QueueOp(remove: QueueRemove(entryId: 'np'))],
      ),
    ),
  );
}

void main() {
  setUpAll(() async {
    final font = File('assets/fonts/Figtree-Variable.ttf').readAsBytesSync();
    await (FontLoader(
      'Figtree',
    )..addFont(Future.value(ByteData.sublistView(font)))).load();
  });

  testWidgets('neo-gel play queue', (tester) async {
    tester.view
      ..physicalSize = const Size(390, 844)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final state = _state();
    final queue = QueueChoreographer(QueueView.of(state));
    addTearDown(queue.dispose);
    await loadNeoGelShaders(tester);
    await pumpSkinned(
      tester,
      PlayQueue(
        view: RoomView(LinkStatus.live, state, serverOffsetMs: 0),
        choreographer: queue,
        send: (_) async => Result(),
        onFind: (_) {},
        clock: () => 200000,
      ),
    );
    for (var i = 0; i < 60; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/neo_gel_play_queue.png'),
    );
  }, skip: !Platform.isMacOS);

  for (final (skin, skip) in [
    for (final skin in ['neo-gel', 'minimal'])
      for (final skip in [false, true]) (skin, skip),
  ]) {
    testWidgets('$skin paused room with transport controls'
        '${skip ? ' and skip' : ''}', (tester) async {
      tester.view
        ..physicalSize = const Size(390, 500)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      var state = _state();
      for (final (i, e) in [
        Event(volumeChanged: VolumeChanged(volume: 52, byUserId: 'u:lee')),
        Event(
          transportChanged: TransportChanged(paused: true, byUserId: 'u:carol'),
        ),
      ].indexed) {
        state = applyEvent(
          state,
          e
            ..roomId = _room
            ..seq = Int64(4 + i),
        );
      }
      final queue = QueueChoreographer(QueueView.of(state));
      addTearDown(queue.dispose);
      if (skin == 'neo-gel') await loadNeoGelShaders(tester);
      await pumpSkinned(
        tester,
        Builder(
          builder: (context) {
            final view = RoomView(LinkStatus.live, state, serverOffsetMs: 0);
            ActorData? carol(String id) => id == 'u:carol'
                ? const ActorData(
                    name: 'Carol',
                    avatar: 'piano:indigo',
                    userId: 'u:carol',
                  )
                : null;
            return Column(
              children: [
                Expanded(
                  child: PlayQueue(
                    view: view,
                    choreographer: queue,
                    send: (_) async => Result(),
                    onFind: (_) {},
                    actorOf: carol,
                    clock: () => 200000,
                  ),
                ),
                RoomDock(
                  view: view,
                  send: (_) async => Result(),
                  canTransport: true,
                  canVolume: true,
                  canSkip: skip,
                  actorOf: carol,
                  clock: () => 200000,
                  onRequest: () {},
                ),
              ],
            );
          },
        ),
        skin: skin,
      );
      for (var i = 0; i < 60; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile(
          'goldens/${skin.replaceAll('-', '_')}_transport${skip ? '_skip' : ''}.png',
        ),
      );
    }, skip: !Platform.isMacOS);
  }
}
