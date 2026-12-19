import 'package:fixnum/fixnum.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kookbox_client/domain/choreography.dart';
import 'package:kookbox_client/features/room/play_queue.dart';
import 'package:kookbox_client/motion/queue_choreographer.dart';
import 'package:kookbox_client/net/room_connection.dart';
import 'package:kookbox_client/protocol/protocol.dart';
import 'package:kookbox_client/state/room_state.dart';
import 'package:kookbox_client/skin/skin.dart';
import 'package:kookbox_client/skin/skin_scope.dart';
import 'package:material_ui/material_ui.dart';

import '../support/skinned.dart';

QueueEntry _dedicated(String id, {Poll? poll, bool locked = false}) {
  final e = QueueEntry(
    id: id,
    track: Track(
      ref: TrackRef(source: 'local', id: id),
      title: 'A rather long title for a narrow phone',
      artist: 'Somebody With A Long Name',
      durationMs: 240000,
    ),
    requestedByUserId: 'u:ali',
    requestedByName: 'Ali',
    requestedByAvatar: 'bolt:amber',
    dedication: 'for you',
    dedicatedToUserId: 'u:sam',
    dedicatedToName: 'Samantha Longname',
    dedicatedToAvatar: 'star:pink',
    locked: locked,
  );
  if (poll != null) e.poll = poll;
  return e;
}

Poll _poll({List<String> keep = const []}) => Poll(
  startedByUserId: 'u:kim',
  keepUserIds: keep,
  skipUserIds: ['u:kim'],
  endsAtUnixMs: Int64(230000),
  durationMs: 30000,
);

void main() {
  for (final skin in ['neo-gel', 'minimal']) {
    for (final (width, text, spaced) in [
      (360.0, 1.0, false),
      (320.0, 1.0, false),
      (320.0, 1.3, false),
      (320.0, 1.0, true),
    ]) {
      testWidgets('$skin: badged rows fit ${width.toInt()} px at ${text}x text'
          '${spaced ? ' with spacing overrides' : ''}', (tester) async {
        tester.view
          ..physicalSize = Size(width, 1400)
          ..devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final state = applyEvent(
          RoomState(roomId: 'main'),
          Event(
            roomId: 'main',
            seq: Int64(1),
            snapshot: Snapshot(
              epoch: 'e1',
              nowPlaying: _dedicated('np'),
              queue: [
                _dedicated('a', locked: true),
                _dedicated('b', poll: _poll()),
                _dedicated('c', poll: _poll(keep: ['u:lee'])),
                _dedicated('d'),
              ],
            ),
          ),
        );
        final queue = QueueChoreographer(QueueView.of(state));
        addTearDown(queue.dispose);
        if (skin == 'neo-gel') await loadNeoGelShaders(tester);
        await pumpSkinned(
          tester,
          Builder(
            builder: (context) => MediaQuery(
              data: MediaQueryData(
                size: MediaQuery.sizeOf(context),
                textScaler: TextScaler.linear(text),
                letterSpacingOverride: spaced ? 4 : null,
                wordSpacingOverride: spaced ? 6 : null,
              ),
              child: PlayQueue(
                view: RoomView(LinkStatus.live, state, serverOffsetMs: 0),
                choreographer: queue,
                send: (_) async => Result(),
                onFind: (_) {},
                canVote: true,
                self: 'u:lee',
                clock: () => 200000,
              ),
            ),
          ),
          skin: skin,
        );
        for (var i = 0; i < 30; i++) {
          await tester.pump(const Duration(milliseconds: 16));
        }
        expect(tester.takeException(), isNull);
        if (skin == 'neo-gel') {
          final lock = tester.widget<Icon>(
            find.byKey(const Key('tile-locked')),
          );
          final labelled = find.text(' locked').evaluate().isNotEmpty;
          expect(lock.semanticLabel, labelled ? isNull : 'locked');
          if (width == 320 && text == 1.3) expect(labelled, isFalse);
          return;
        }
        final top = tester.getTopLeft(find.byKey(const ValueKey('chrome-b')));
        final next = tester.getTopLeft(find.byKey(const ValueKey('chrome-c')));
        for (final key in ['vote-keep', 'vote-skip']) {
          final button = find.byKey(Key(key));
          expect(button, findsOneWidget);
          final r = tester.getRect(button);
          expect(
            r.top >= top.dy && r.bottom <= next.dy && r.right <= width,
            isTrue,
            reason: '$key $r must sit inside its own tile',
          );
        }
        expect(
          tester.widget<Text>(find.byKey(const Key('poll-mine'))).data,
          contains('KEEP'),
        );
      });
    }
  }

  for (final width in [240.0, 390.0]) {
    testWidgets(
      'minimal: a queued length never overflows at ${width.toInt()} px',
      (tester) async {
        final e = _dedicated('s')
          ..track.ref = TrackRef(source: 'spotify', id: 's');
        await pumpSkinned(
          tester,
          Builder(
            builder: (context) => Center(
              child: SizedBox(
                width: width,
                child: context.skin.queueTile(
                  context,
                  QueueTileData(
                    entry: e,
                    position: 12,
                    detail: '3:00',
                    roomy: true,
                  ),
                ),
              ),
            ),
          ),
          skin: 'minimal',
        );
        expect(tester.takeException(), isNull);
        if (width >= 390) {
          expect(find.text(' / 3:00'), findsOneWidget);
        }
      },
    );
  }
}
