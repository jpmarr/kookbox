import 'package:fixnum/fixnum.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kookbox_client/features/room/room_page.dart';
import 'package:kookbox_client/platform/browser.dart';
import 'package:kookbox_client/protocol/protocol.dart';
import 'package:material_ui/material_ui.dart';

import '../support/app.dart';
import '../support/fakes.dart';
import '../support/skinned.dart';

void main() {
  final listen = find.byKey(const Key('listen'));

  Future<FakeBrowser> room(WidgetTester tester, {String? skin}) async {
    final browser = await pumpApp(tester, skin: skin);
    await tester.pumpAndSettle();
    await goLive(tester, browser.transports.single);
    browser.transports.single.answer = (_) => Result();
    return browser;
  }

  Future<void> start(WidgetTester tester, FakeBrowser browser) async {
    await tester.tap(listen);
    await tester.pump();
    browser.audio.emit(AudioEvent.playing);
    await tester.pump();
    expect(find.byTooltip('Stop listening'), findsOneWidget);
  }

  for (final skin in skinIds) {
    testWidgets('$skin: the room is silent until Listen is tapped', (
      tester,
    ) async {
      final browser = await room(tester, skin: skin);
      expect(find.byTooltip('Listen on this device'), findsOneWidget);
      expect(browser.audio.played, isEmpty);

      await start(tester, browser);
      expect(browser.audio.played.single, startsWith('/rooms/main/stream.mp3'));

      await tester.tap(listen);
      await tester.pump(const Duration(minutes: 1));
      expect(find.byTooltip('Listen on this device'), findsOneWidget);
      expect(browser.audio.played, hasLength(1));
      expect(browser.audio.stops, 1);
    });
  }

  testWidgets('listening carries on across the tabs', (tester) async {
    final browser = await room(tester);
    await start(tester, browser);
    for (final tab in ['Music', 'Users', 'Charts', 'Playlist']) {
      await tester.tap(find.byTooltip(tab).first);
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byTooltip('Stop listening'), findsOneWidget, reason: tab);
    }
    expect(browser.audio.played, hasLength(1));
    expect(browser.audio.stops, 0);
    expect(browser.audio.disposed, isFalse);
    await tester.tap(listen);
    await tester.pump();
  });

  testWidgets('Open display hands the sound over', (tester) async {
    final browser = await room(tester);
    await start(tester, browser);
    await tester.tap(find.byKey(const Key('room-menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('room-menu-openDisplay')));
    await tester.pumpAndSettle();
    expect(browser.opened, ['/display?room=main']);
    expect(find.byTooltip('Listen on this device'), findsOneWidget);
    expect(browser.audio.stops, 1);
  });

  testWidgets('a lock-screen pause stops listening', (tester) async {
    final browser = await room(tester);
    await start(tester, browser);
    browser.audio.emit(AudioEvent.paused);
    await tester.pump(const Duration(minutes: 1));
    expect(find.byTooltip('Listen on this device'), findsOneWidget);
    expect(browser.audio.played, hasLength(1));
  });

  testWidgets('losing the room stops listening', (tester) async {
    final browser = await room(tester);
    await start(tester, browser);
    browser.transports.last.serverClose(1006);
    await tester.pump(const Duration(seconds: 3));
    final t = browser.transports.last;
    t.open();
    await tester.pump();
    t.pushResult(
      Result(
        commandId: t.sent.last.id,
        error: Error(code: ErrorCode.ERROR_CODE_INVALID),
      ),
    );
    await tester.pump();
    await tester.pump();
    expect(browser.audio.stops, 1);
    expect(tester.widget<IconButton>(listen).onPressed, isNull);
    await tester.pump(const Duration(seconds: 11));
  });

  testWidgets('a room with no audio stream has no Listen button', (
    tester,
  ) async {
    final browser = await room(tester);
    await start(tester, browser);
    browser.transports.single.pushEvent(
      snapshotEvent('main', 2)..snapshot.noAudioStream = true,
    );
    await tester.pump();
    await tester.pump();
    expect(listen, findsNothing);
    expect(browser.audio.stops, 1);
    await tester.pump(const Duration(minutes: 1));
    expect(browser.audio.played, hasLength(1));
  });

  testWidgets('a listener is told when a track is not on the stream', (
    tester,
  ) async {
    final note = find.textContaining('speakers only', findRichText: true);
    final browser = await room(tester);
    final t = browser.transports.single;
    Future<void> play(int seq, String id, {int? startsAt}) async {
      t.pushEvent(
        Event(
          roomId: 'main',
          seq: Int64(seq),
          trackChanged: TrackChanged(
            entry: entry(id),
            startsAtStreamPosMs: startsAt == null ? null : Int64(startsAt),
          ),
        ),
      );
      t.pushEvent(
        Event(
          roomId: 'main',
          progressChanged: ProgressChanged(
            entryId: id,
            progress: Progress(
              running: true,
              atStreamPosMs: Int64(startsAt ?? 0),
              atUnixMs: Int64(1),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
    }

    await play(2, 'device');
    expect(note, findsNothing);
    await start(tester, browser);
    await tester.pump(const Duration(seconds: 1));
    expect(note, findsOneWidget);

    await play(3, 'library', startsAt: 5000);
    expect(note, findsNothing);
    await play(4, 'device2');
    expect(note, findsOneWidget);

    await tester.tap(listen);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(note, findsNothing);
  });

  testWidgets('leaving the room ends the sound', (tester) async {
    final browser = await room(tester);
    await start(tester, browser);
    await tester.pumpWidget(const SizedBox());
    expect(browser.audio.disposed, isTrue);
  });

  group('the volume slider while listening', () {
    final slider = find.byKey(const Key('volume-slider'));
    final value = find.byKey(const Key('volume-value'));
    var seq = 1;

    Iterable<int> sent(FakeBrowser b) => b.transports.last.sent
        .where((c) => c.hasSetVolume())
        .map((c) => c.setVolume.volume);

    String shown(WidgetTester tester) => tester.widget<Text>(value).data!;

    Future<void> roomVolume(WidgetTester tester, FakeBrowser b, int v) async {
      b.transports.last.pushEvent(
        Event(
          roomId: 'main',
          seq: Int64(++seq),
          volumeChanged: VolumeChanged(volume: v),
        ),
      );
      await tester.pump();
      await tester.pump();
    }

    Future<FakeBrowser> open(
      WidgetTester tester, {
      String? skin,
      List<String> may = const ['volume', 'transport'],
      void Function(FakeBrowser)? setUp,
    }) async {
      seq = 1;
      final b = await pumpApp(
        tester,
        skin: skin,
        setUp: (b) {
          b.member('main', may);
          setUp?.call(b);
        },
      );
      await tester.pumpAndSettle();
      await goLive(tester, b.transports.single);
      b.transports.single.answer = (_) => Result();
      await roomVolume(tester, b, 40);
      return b;
    }

    Future<void> stop(WidgetTester tester) async {
      await tester.tap(listen);
      await tester.pump(const Duration(seconds: 3));
    }

    for (final skin in skinIds) {
      testWidgets('$skin: sets this device only, then the room again', (
        tester,
      ) async {
        final b = await open(tester, skin: skin);
        expect(shown(tester), '40');
        await start(tester, b);
        expect(shown(tester), '100');
        expect(find.byIcon(Icons.headphones), findsNWidgets(2));
        final label = tester.widget<Slider>(slider).semanticFormatterCallback!;
        expect(label(30), 'This device’s volume 30');

        await tester.tapAt(tester.getCenter(slider));
        await tester.pump(const Duration(seconds: 1));
        final level = int.parse(shown(tester));
        expect(level, inInclusiveRange(40, 60));
        expect(b.audio.volumes.last, closeTo(level * level / 10000, 1e-9));
        expect(b.settings[listenLevelSetting], '$level');
        await roomVolume(tester, b, 0);
        expect(shown(tester), '$level');
        expect(sent(b), isEmpty);

        await stop(tester);
        expect(shown(tester), '0');
        expect(
          tester.widget<Slider>(slider).semanticFormatterCallback!(0),
          'Room volume 0',
        );
        await tester.tapAt(tester.getCenter(slider));
        await tester.pump(const Duration(seconds: 3));
        expect(sent(b), isNotEmpty);
        expect(b.settings[listenLevelSetting], '$level');
      });
    }

    for (final skin in skinIds) {
      testWidgets('$skin: a 320 px dock still marks the slider', (
        tester,
      ) async {
        tester.view.physicalSize = const Size(320, 640);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final b = await open(
          tester,
          skin: skin,
          may: ['volume', 'transport', 'skip'],
        );
        await start(tester, b);
        expect(value, findsNothing);
        expect(
          find.descendant(
            of: find.byKey(const Key('transport-bar')),
            matching: find.byIcon(Icons.headphones),
          ),
          findsOneWidget,
        );
        expect(tester.getSize(slider).width, greaterThanOrEqualTo(48));
        expect(tester.takeException(), isNull);
        await stop(tester);
      });
    }

    testWidgets('switching in mid-drag sends the room nothing more', (
      tester,
    ) async {
      final b = await open(tester);
      final g = await tester.startGesture(tester.getCenter(slider));
      await g.moveBy(const Offset(30, 0));
      await g.moveBy(const Offset(10, 0));
      await tester.pump();
      final before = sent(b).length;
      expect(before, greaterThan(0));
      await start(tester, b);
      await g.moveBy(const Offset(20, 0));
      await g.up();
      await tester.pump(const Duration(seconds: 3));
      expect(sent(b), hasLength(before));
      expect(shown(tester), '100');

      final back = await tester.startGesture(tester.getCenter(slider));
      await back.moveBy(const Offset(30, 0));
      await tester.pump();
      b.audio.emit(AudioEvent.paused);
      await tester.pump();
      await back.moveBy(const Offset(20, 0));
      await back.up();
      await tester.pump(const Duration(seconds: 3));
      expect(sent(b), hasLength(before));
      expect(shown(tester), '40');
    });

    testWidgets('needs a dock bar but not the volume permission', (
      tester,
    ) async {
      final b = await open(tester, may: ['skip']);
      expect(slider, findsNothing);
      await start(tester, b);
      expect(slider, findsOneWidget);
      await stop(tester);
      expect(slider, findsNothing);
    });

    testWidgets('gives no bar to a guest without one', (tester) async {
      final b = await open(tester, may: ['request_track']);
      await start(tester, b);
      expect(find.byKey(const Key('transport-bar')), findsNothing);
      await stop(tester);
    });

    testWidgets('hides where the page cannot set the volume', (tester) async {
      final b = await open(
        tester,
        may: ['volume'],
        setUp: (b) => b.audio.canSetVolume = false,
      );
      expect(slider, findsOneWidget);
      await start(tester, b);
      expect(find.byKey(const Key('transport-bar')), findsNothing);
      await stop(tester);
      expect(slider, findsOneWidget);
    });

    testWidgets('starts at the remembered level, never at 0', (tester) async {
      final b = await open(
        tester,
        setUp: (b) => b.settings[listenLevelSetting] = '30',
      );
      await start(tester, b);
      expect(shown(tester), '30');
      final box = tester.getRect(slider);
      await tester.dragFrom(box.center, Offset(-box.width, 0));
      await tester.pump(const Duration(seconds: 1));
      expect(shown(tester), '0');
      expect(b.audio.volumes.last, 0);
      expect(b.settings[listenLevelSetting], '30');
      await stop(tester);
    });
  });
}
