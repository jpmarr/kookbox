import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kookbox_client/protocol/protocol.dart';
import 'package:kookbox_client/state/providers.dart';
import 'package:kookbox_client/ui/source_badge.dart';
import 'package:material_ui/material_ui.dart';

import '../support/fakes.dart';
import '../support/skinned.dart';

const _link = 'https://open.spotify.com/track/4cOdK2wGLETKBW3PvgPWqT';

Track _track(String source, {String link = ''}) => Track(
  ref: TrackRef(source: source, id: '1'),
  title: 'T',
  link: link,
);

Future<FakeBrowser> _pump(
  WidgetTester tester,
  Widget child, {
  String skin = 'neo-gel',
}) async {
  final browser = FakeBrowser();
  await pumpSkinned(
    tester,
    Center(child: child),
    skin: skin,
    overrides: [browserProvider.overrideWithValue(browser)],
  );
  return browser;
}

void main() {
  test('labels each source', () {
    expect(sourceLabel('spotify'), 'Spotify');
    expect(sourceLabel('local'), 'Local files');
    expect(sourceLabel('subsonic:home'), 'home (Subsonic server)');
    expect(sourceLabel('tidal'), 'tidal');
  });

  for (final (source, icon) in [
    ('local', Icons.folder),
    ('subsonic:home', Icons.storage),
    ('tidal', Icons.music_note),
  ]) {
    testWidgets('$source shows a quiet, labelled icon that does nothing', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      final browser = await _pump(tester, SourceBadge(_track(source)));
      expect(find.byIcon(icon), findsOneWidget);
      expect(find.byType(SpotifyMark), findsNothing);
      expect(
        find.bySemanticsLabel('From ${sourceLabel(source)}'),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const Key('source-badge')));
      expect(browser.opened, isEmpty);
      semantics.dispose();
    });
  }

  for (final skin in skinIds) {
    testWidgets('$skin: the Spotify badge is Spotify\'s mark at full size '
        'and opens the track', (tester) async {
      final browser = await _pump(
        tester,
        SourceBadge(_track('spotify', link: _link)),
        skin: skin,
      );
      final size = tester.getSize(find.byType(SpotifyMark));
      expect(size.width, greaterThanOrEqualTo(spotifyMinSize));
      expect(size.height, greaterThanOrEqualTo(spotifyMinSize));
      await tester.tap(find.byKey(const Key('source-badge')));
      expect(browser.opened, [_link]);
    });
  }

  testWidgets('the Spotify mark never shrinks below the minimum', (
    tester,
  ) async {
    await _pump(tester, SourceBadge(_track('spotify', link: _link), size: 12));
    expect(
      tester.getSize(find.byType(SpotifyMark)).width,
      greaterThanOrEqualTo(spotifyMinSize),
    );
  });

  testWidgets('the Spotify badge opens from the keyboard', (tester) async {
    final browser = await _pump(
      tester,
      SourceBadge(_track('spotify', link: _link)),
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(browser.opened, [_link]);
  });

  testWidgets('a Spotify track without a link still shows the mark', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final browser = await _pump(tester, SourceBadge(_track('spotify')));
    expect(find.byType(SpotifyMark), findsOneWidget);
    expect(find.bySemanticsLabel('From Spotify'), findsOneWidget);
    await tester.tap(find.byKey(const Key('source-badge')));
    expect(browser.opened, isEmpty);
    semantics.dispose();
  });

  testWidgets('the popup link is only for Spotify tracks with a link', (
    tester,
  ) async {
    expect(SourceOpenLink.of(_track('spotify')), isNull);
    expect(SourceOpenLink.of(_track('local', link: _link)), isNull);
    final browser = await _pump(
      tester,
      SourceOpenLink.of(_track('spotify', link: _link))!,
    );
    expect(find.text('Open Spotify'), findsOneWidget);
    await tester.tap(find.byKey(const Key('source-link')));
    expect(browser.opened, [_link]);
  });

  test('the mark takes whichever of white or black contrasts more', () {
    const white = Color(0xFFFFFFFF), black = Color(0xFF000000);
    expect(spotifyMarkColour(const Color(0xFF0D0A1A)), white);
    expect(spotifyMarkColour(const Color(0xFFF6F4EF)), black);
    expect(spotifyMarkColour(const Color(0xFFAAAAAA)), black);
    expect(spotifyMarkColour(const Color(0xFF555555)), white);
  });

  testWidgets('a screen reader can open Spotify from the badge', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final browser = await _pump(
      tester,
      SourceBadge(_track('spotify', link: _link)),
    );
    final node = tester.getSemantics(
      find.bySemanticsLabel('From Spotify. Open Spotify'),
    );
    expect(node.getSemanticsData().hasAction(SemanticsAction.tap), isTrue);
    tester.semantics.tap(find.semantics.byLabel('From Spotify. Open Spotify'));
    await tester.pump();
    expect(browser.opened, [_link]);
    semantics.dispose();
  });

  testWidgets('the popup link keeps clear space around the mark', (
    tester,
  ) async {
    await _pump(tester, SourceOpenLink.of(_track('spotify', link: _link))!);
    final mark = tester.getRect(find.byType(SpotifyMark));
    final text = tester.getRect(find.text('Open Spotify'));
    expect(text.left - mark.right, greaterThanOrEqualTo(mark.height / 2));
  });
}
