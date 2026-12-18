import 'package:fixnum/fixnum.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kookbox_client/fx/sound_cues.dart';
import 'package:kookbox_client/protocol/protocol.dart' as pb;
import 'package:material_ui/material_ui.dart';

import '../support/app.dart';
import '../support/fakes.dart';
import '../widget_test.dart' show revealDisplayBar;
import 'room_theme_test.dart' show themeEvent;

void main() {
  Future<FakeBrowser> openDisplay(
    WidgetTester tester, {
    void Function(FakeBrowser)? setUp,
  }) async {
    final browser = await pumpApp(
      tester,
      name: 'Display · main',
      displayRoom: 'main',
      at: '/display',
      setUp: setUp,
    );
    await tester.pump();
    await goLive(tester, browser.transports.last);
    return browser;
  }

  pb.Event christmas(int seq) => themeEvent(
    seq,
    tokens: {'sound.event': pb.TokenValue(choice: 'sleigh-bell')},
    event: 'christmas',
  );

  testWidgets('the display rings the event cue when an event starts', (
    tester,
  ) async {
    final browser = await openDisplay(tester);
    browser.transports.last.pushEvent(christmas(2));
    await tester.pump();
    await tester.pump();
    expect(browser.otherAudio[cueAudioId]!.played, [
      'assets/assets/sounds/sleigh-bell.wav',
    ]);
  });

  testWidgets('sounds can be muted from the display bar, and stay muted', (
    tester,
  ) async {
    final browser = await openDisplay(tester);
    await revealDisplayBar(tester);
    expect(find.text('Sounds on'), findsOneWidget);
    await tester.tap(find.byKey(const Key('toggle-cues')));
    await tester.pump();
    expect(find.text('Sounds off'), findsOneWidget);
    expect(browser.settings['kookbox.cues'], 'off');

    browser.transports.last.pushEvent(christmas(2));
    await tester.pump();
    await tester.pump();
    expect(browser.otherAudio[cueAudioId]!.played, isEmpty);

    await tester.tap(find.byKey(const Key('toggle-cues')));
    await tester.pump();
    expect(browser.settings.containsKey('kookbox.cues'), isFalse);
  });

  testWidgets('the track cue waits for an anchored speaker', (tester) async {
    final browser = await openDisplay(tester);
    final t = browser.transports.last;
    t.pushEvent(
      themeEvent(2, tokens: {'sound.track': pb.TokenValue(choice: 'whoosh')}),
    );
    t.pushEvent(
      pb.Event(
        roomId: 'main',
        seq: Int64(3),
        trackChanged: pb.TrackChanged(entry: entry('t2', title: 'Next')),
      ),
    );
    await tester.pump();
    await tester.pump();
    expect(browser.otherAudio[cueAudioId]!.played, isEmpty);
  });

  testWidgets('without a speaker the track cue follows the room', (
    tester,
  ) async {
    final browser = await openDisplay(
      tester,
      setUp: (b) => b.settings['kookbox.speaker'] = 'off',
    );
    final t = browser.transports.last;
    t.pushEvent(
      themeEvent(2, tokens: {'sound.track': pb.TokenValue(choice: 'whoosh')}),
    );
    t.pushEvent(
      pb.Event(
        roomId: 'main',
        seq: Int64(3),
        trackChanged: pb.TrackChanged(entry: entry('t2', title: 'Next')),
      ),
    );
    await tester.pump();
    await tester.pump();
    expect(browser.otherAudio[cueAudioId]!.played, [
      'assets/assets/sounds/whoosh.wav',
    ]);
  });

  testWidgets('a stored mute holds across page loads', (tester) async {
    final browser = await openDisplay(
      tester,
      setUp: (b) => b.settings['kookbox.cues'] = 'off',
    );
    browser.transports.last.pushEvent(christmas(2));
    await tester.pump();
    await tester.pump();
    expect(browser.otherAudio[cueAudioId]!.played, isEmpty);
  });
}
