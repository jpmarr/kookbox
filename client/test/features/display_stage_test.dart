import 'package:fixnum/fixnum.dart';
import 'package:kookbox_client/platform/browser.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kookbox_client/features/display/display_page.dart';
import 'package:kookbox_client/features/display/display_queue.dart';
import 'package:kookbox_client/features/display/display_stage.dart';
import 'package:kookbox_client/features/display/heard.dart';
import 'package:kookbox_client/protocol/protocol.dart';
import 'package:kookbox_client/skin/skin.dart';
import 'package:kookbox_client/state/room_state.dart';

import '../support/app.dart';
import '../support/fakes.dart';
import '../support/skinned.dart';

int get wallNow => DateTime.now().millisecondsSinceEpoch;

Poll runningPoll({int inMs = 600000}) => Poll(
  startedByUserId: 'u:sam',
  keepUserIds: ['u:ana'],
  skipUserIds: ['u:sam', 'u:bo'],
  endsAtUnixMs: Int64(wallNow + inMs),
  durationMs: 30000,
);

QueueEntry song(String id, {String title = '', String by = ''}) =>
    entry(id, title: title, by: by)..track.durationMs = 180000;

/// Opens /display at [size] and goes live with [now] playing over [queue].
Future<FakeBrowser> pumpDisplay(
  WidgetTester tester, {
  Size size = const Size(1920, 1080),
  String? skin,
  QueueEntry? now,
  List<QueueEntry> queue = const [],
  String joinMode = 'rotating',
  String joinUrl = 'https://kookbox.test/join#t=abc',
}) async {
  tester.view
    ..physicalSize = size
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final browser = await pumpApp(
    tester,
    name: 'Display · main',
    displayRoom: 'main',
    at: '/display',
    skin: skin,
    setUp: (b) => b.on(
      'POST /api/rooms/main/join-code',
      (_) => ApiResponse(200, {
        'mode': joinMode,
        'approval': true,
        'url': joinUrl,
        'rotatesAt': DateTime.now()
            .add(const Duration(minutes: 2))
            .toIso8601String(),
      }),
    ),
  );
  await tester.pump();
  final t = browser.transports.last;
  t.open();
  await tester.pump();
  t.pushResult(
    Result(
      commandId: t.sent.last.id,
      joinRoom: JoinRoomResult(epoch: 'e1', seq: Int64(1)),
    ),
  );
  t.pushEvent(snapshotEvent('main', 1, now: now, queue: queue));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 600));
  return browser;
}

/// Lets the stage's timers and the poll countdown wind down.
Future<void> settle(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(minutes: 1));
}

double barOpacity(WidgetTester tester) => tester
    .widget<AnimatedOpacity>(
      find.ancestor(
        of: find.byKey(const Key('display-bar')),
        matching: find.byType(AnimatedOpacity),
      ),
    )
    .opacity;

void main() {
  testWidgets('no speaker controls in a room with no audio stream', (
    tester,
  ) async {
    final browser = await pumpDisplay(tester, now: song('np'));
    expect(find.byType(SpeakerPill), findsOneWidget);
    browser.transports.last.pushEvent(
      snapshotEvent('main', 2, now: song('np'))..snapshot.noAudioStream = true,
    );
    await tester.pump();
    await tester.pump();
    expect(find.byType(SpeakerPill), findsNothing);
    expect(find.text('Stop speaker'), findsNothing);
    expect(find.text('Start speaker'), findsNothing);
    final tries = browser.audio.played.length;
    await tester.pump(const Duration(minutes: 1));
    expect(browser.audio.played, hasLength(tries));
    expect(browser.settings[speakerSetting], isNull);

    browser.transports.last.pushEvent(
      snapshotEvent('main', 3, now: song('np')),
    );
    await tester.pump();
    await tester.pump();
    expect(find.byType(SpeakerPill), findsOneWidget);
    expect(browser.audio.played, hasLength(tries + 1));
    await settle(tester);
  });

  const sizes = {
    '1080p': Size(1920, 1080),
    '720p': Size(1280, 720),
    '4K': Size(3840, 2160),
    'portrait tablet': Size(800, 1280),
  };
  final longTitle =
      'A Remarkably Long Song Title That Keeps Going Well Past The Edge '
      'Of Any Reasonable Television';
  final longDedication =
      'For everyone on the third floor who stayed late to ship the release '
      'and then stayed later still to fix what the release broke — thank you, '
      'truly, and sorry about the coffee machine.';

  for (final skin in skinIds) {
    for (final MapEntry(key: name, value: size) in sizes.entries) {
      testWidgets('$skin: the stage fits at $name with the busiest content', (
        tester,
      ) async {
        final now = song('np', title: longTitle, by: 'u:ana')
          ..dedication = longDedication
          ..poll = runningPoll();
        await pumpDisplay(
          tester,
          size: size,
          skin: skin,
          now: now,
          queue: [
            for (var i = 0; i < 8; i++) song('q$i', title: '$longTitle $i'),
          ],
        );
        expect(tester.takeException(), isNull);
        expect(find.byKey(const Key('stage-rail')), findsOneWidget);
        expect(find.byKey(const Key('stage-poll')), findsOneWidget);
        expect(find.text('Scan to join'), findsOneWidget);
        expect(find.textContaining('third floor'), findsOneWidget);
        await settle(tester);
      });
    }

    for (final name in ['1080p', 'portrait tablet']) {
      testWidgets('$skin: the local-only QR hint fits at $name', (
        tester,
      ) async {
        await pumpDisplay(
          tester,
          size: sizes[name]!,
          skin: skin,
          now: song('np')..poll = runningPoll(),
          joinUrl: 'http://localhost:8080/join#t=abc',
        );
        expect(tester.takeException(), isNull);
        expect(find.byKey(const Key('qr-local-only')), findsOneWidget);
        await settle(tester);
      });
    }

    testWidgets('$skin: an empty room fits too', (tester) async {
      await pumpDisplay(tester, skin: skin);
      expect(tester.takeException(), isNull);
      expect(find.textContaining('NOTHING QUEUED'), findsOneWidget);
      expect(find.byKey(const Key('stage-poll')), findsNothing);
      await settle(tester);
    });

    testWidgets('$skin: shuffle with no requester fits', (tester) async {
      await pumpDisplay(
        tester,
        skin: skin,
        now: song('np', title: 'Autoplayed'),
        queue: [song('q1')],
      );
      expect(tester.takeException(), isNull);
      expect(find.text('Autoplayed'), findsOneWidget);
      await settle(tester);
    });
  }

  testWidgets('a tap shows the control bar, which hides again', (tester) async {
    await pumpDisplay(tester, now: song('np'));
    expect(barOpacity(tester), 0);
    await tester.tapAt(const Offset(900, 600));
    await tester.pump();
    expect(barOpacity(tester), 1);
    await tester.pump(barHold + const Duration(seconds: 1));
    expect(barOpacity(tester), 0);
    await settle(tester);
  });

  testWidgets('the bar toggles full screen and shows the big QR', (
    tester,
  ) async {
    final browser = await pumpDisplay(tester, now: song('np'));
    await tester.tapAt(const Offset(900, 600));
    await tester.pump();
    await tester.tap(find.text('Full screen'));
    await tester.pump();
    expect(browser.fullscreenToggles, 1);
    await tester.tap(find.byKey(const Key('show-big-qr')));
    await tester.pump();
    expect(find.byKey(const Key('big-qr')), findsOneWidget);
    await tester.pump(bigQrHold + const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    expect(find.byKey(const Key('big-qr')), findsNothing);
    await settle(tester);
  });

  testWidgets('the stage drifts a step at a time, and the QR swaps sides', (
    tester,
  ) async {
    await pumpDisplay(
      tester,
      now: song('np')..poll = runningPoll(inMs: 3600000),
    );
    Offset drift() => tester
        .widget<Transform>(find.byKey(const Key('stage-drift')))
        .transform
        .getTranslation()
        .xy
        .let((v) => Offset(v.x, v.y));
    double qrY() => tester.getTopLeft(find.byKey(const Key('stage-qr'))).dy;
    double pollY() => tester.getTopLeft(find.byKey(const Key('stage-poll'))).dy;

    final first = drift();
    expect(qrY(), greaterThan(pollY()));
    // Effects are off under test, so the stage takes its slow, still steps.
    await tester.pump(driftStepStill);
    expect(drift(), isNot(first));
    expect(drift().distance, lessThanOrEqualTo(driftRadius + 1));

    await tester.pump(qrSwapEvery);
    await tester.pump(const Duration(seconds: 2));
    expect(qrY(), lessThan(pollY()));
    await settle(tester);
  });

  testWidgets('the display announces a vote but offers no buttons', (
    tester,
  ) async {
    final browser = await pumpDisplay(
      tester,
      now: song('np', title: 'Voted Song'),
    );
    browser.transports.last.pushEvent(
      Event(
        roomId: 'main',
        seq: Int64(2),
        pollStarted: PollStarted(entryId: 'np', poll: runningPoll()),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.textContaining('wants to skip'), findsOneWidget);
    expect(find.text('Keep it or skip it?'), findsNothing);
    await settle(tester);
  });

  for (final skin in skinIds) {
    testWidgets('$skin: a queued poll gets room for its pie', (tester) async {
      await pumpDisplay(
        tester,
        skin: skin,
        now: song('np'),
        queue: [
          song('q1', title: 'Polled')..poll = runningPoll(),
          song('q2', title: 'Second'),
          song('q3', title: 'Third'),
        ],
      );
      await tester.pump(const Duration(seconds: 2));
      double top(String t) => tester.getTopLeft(find.text(t)).dy;
      expect(
        top('Second') - top('Polled'),
        greaterThanOrEqualTo(top('Third') - top('Second')),
      );
      await settle(tester);
    });
  }

  testWidgets('with the join code hidden there is no big QR to show', (
    tester,
  ) async {
    await pumpDisplay(tester, now: song('np'), joinMode: 'hidden');
    await tester.tapAt(const Offset(900, 600));
    await tester.pump();
    expect(find.text('Scan to join'), findsNothing);
    final button = tester.widget<ButtonStyleButton>(
      find.byKey(const Key('show-big-qr')),
    );
    expect(button.onPressed, isNull);
    await settle(tester);
  });

  group('driftAt', () {
    test('stays about the drift radius over a whole orbit', () {
      // A figure of eight: its widest point is a hair past the radius.
      for (var s = 0; s < driftOrbit.inSeconds; s += 5) {
        expect(
          driftAt(Duration(seconds: s)).distance,
          lessThanOrEqualTo(driftRadius * 1.02),
        );
      }
    });

    test('comes back round after an orbit', () {
      final a = driftAt(const Duration(seconds: 42));
      final b = driftAt(driftOrbit + const Duration(seconds: 42));
      expect((a - b).distance, lessThan(1e-6));
    });
  });

  group('heardView', () {
    RoomState state({QueueEntry? now, List<QueueEntry> queue = const []}) =>
        applyEvent(
          RoomState(roomId: 'main'),
          snapshotEvent('main', 1, now: now, queue: queue),
        );

    test('matches the room when the speaker has caught up', () {
      final a = song('a'), b = song('b');
      final v = heardView(state(now: a, queue: [b]), a);
      expect(v.nowPlaying?.id, 'a');
      expect(v.queue.map((e) => e.id), ['b']);
    });

    test('puts the room’s newer track first in line while it is unheard', () {
      final a = song('a'), b = song('b'), c = song('c');
      final v = heardView(state(now: b, queue: [c]), a);
      expect(v.nowPlaying?.id, 'a');
      expect(v.queue.map((e) => e.id), ['b', 'c']);
    });

    test('lists the room’s track once while the queue still holds it', () {
      final a = song('a'), b = song('b'), c = song('c');
      final v = heardView(state(now: b, queue: [b, c]), a);
      expect(v.queue.map((e) => e.id), ['b', 'c']);
    });

    test('keeps tracks skipped past unheard out of history', () {
      final a = song('a'), b = song('b'), c = song('c'), d = song('d');
      var s = state(now: a, queue: [b, c, d]);
      for (final (i, (from, to)) in [(a, b), (b, c)].indexed) {
        s = applyEvent(
          s,
          Event(
            roomId: 'main',
            seq: Int64(2 + i),
            trackChanged: TrackChanged(
              entry: to,
              previous: TrackEnding(entryId: from.id),
            ),
          ),
        );
      }
      final v = heardView(s, a);
      expect(v.nowPlaying?.id, 'a');
      expect(v.history, isEmpty);
      expect(v.queue.map((e) => e.id), ['b', 'c', 'd']);
    });

    test('with nothing heard everything is still to come', () {
      final b = song('b');
      final v = heardView(state(now: b), null);
      expect(v.nowPlaying, isNull);
      expect(v.queue.map((e) => e.id), ['b']);
    });
  });

  test('the featured poll is the playing track’s, then the first queued', () {
    final a = song('a')..poll = runningPoll();
    final b = song('b')..poll = runningPoll();
    final done = song('c')
      ..poll = (runningPoll()..outcome = PollOutcome.POLL_OUTCOME_KEPT);
    expect(featuredPoll(a, [b])?.id, 'a');
    expect(featuredPoll(done, [song('y'), b])?.id, 'b');
    expect(featuredPoll(null, [done]), isNull);
  });

  test('a spectator poll keeps the tally but drops the controls', () {
    final p = PollData(
      keep: const ['u:ana'],
      skip: const ['u:sam'],
      remaining: const AlwaysStoppedAnimation(.5),
      phase: PollPhase.running,
      controls: PollControls(status: 'Vote', onKeep: () {}, onSkip: () {}),
    );
    final s = spectatorPoll(p)!;
    expect(s.controls, isNull);
    expect(s.keep, p.keep);
    expect(s.skip, p.skip);
    expect(spectatorPoll(null), isNull);
  });
}

extension<T> on T {
  R let<R>(R Function(T) f) => f(this);
}
