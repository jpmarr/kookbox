import 'package:flutter_test/flutter_test.dart';
import 'package:kookbox_client/protocol/protocol.dart';
import 'package:kookbox_client/skin/neo_gel/tiles.dart';
import 'package:kookbox_client/skin/skin.dart';
import 'package:kookbox_client/skin/skin_scope.dart';
import 'package:kookbox_client/ui/source_badge.dart';
import 'package:kookbox_client/ui/track_info.dart';
import 'package:material_ui/material_ui.dart';

import '../support/skinned.dart';

QueueEntry _entry({String comment = 'for you', bool recipient = true}) =>
    QueueEntry(
      id: 'a',
      track: Track(
        ref: TrackRef(source: 'spotify', id: 'a'),
        title: 'Many of Horror',
        artist: 'Biffy Clyro',
        album: 'Only Revolutions',
        durationMs: 240000,
      ),
      requestedByUserId: 'u:ali',
      requestedByName: 'Ali',
      requestedByAvatar: 'bolt:amber',
      dedication: comment,
      dedicatedToUserId: recipient ? 'u:sam' : null,
      dedicatedToName: recipient ? 'Sam' : null,
      dedicatedToAvatar: recipient ? 'star:pink' : null,
    );

Future<void> _pump(
  WidgetTester tester,
  double width,
  Widget Function(BuildContext) build,
) async {
  tester.view
    ..physicalSize = Size(width, 900)
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await loadNeoGelShaders(tester);
  await pumpSkinned(
    tester,
    Builder(
      builder: (context) => Align(
        alignment: Alignment.topCenter,
        child: SizedBox(width: width, child: build(context)),
      ),
    ),
    skin: 'neo-gel',
  );
  expect(tester.takeException(), isNull);
}

Rect _avatar(WidgetTester tester, QueueEntry e) => tester.getRect(
  find.byWidgetPredicate((w) => w is Tooltip && w.message == requester(e)),
);

void _expectUnder(WidgetTester tester, QueueEntry e) {
  final avatar = _avatar(tester, e);
  final bubble = tester.getRect(find.byType(Bubble));
  expect(bubble.top, greaterThanOrEqualTo(avatar.bottom - 1));
  expect(bubble.right, closeTo(avatar.right, 2), reason: 'under the avatar');
}

void main() {
  for (final width in [320.0, 390.0, 700.0]) {
    for (final comment in ['.', "This one's for you…", 'word ' * 50]) {
      testWidgets(
        'queue row: comment hangs under the requester at ${width.toInt()} px '
        '(${comment.length} chars)',
        (tester) async {
          final e = _entry(comment: comment);
          await _pump(
            tester,
            width,
            (context) => context.skin.queueTile(
              context,
              QueueTileData(entry: e, detail: '4:18', roomy: true),
            ),
          );
          _expectUnder(tester, e);
          final to = tester.getRect(
            find.byKey(const Key('dedication-recipient')),
          );
          expect(to.right, lessThan(tester.getRect(find.byType(Bubble)).left));
        },
      );
    }
  }

  testWidgets('queue row: a comment without a recipient is right-aligned too', (
    tester,
  ) async {
    final e = _entry(recipient: false);
    await _pump(
      tester,
      390,
      (context) => context.skin.queueTile(
        context,
        QueueTileData(entry: e, detail: '4:18', roomy: true),
      ),
    );
    _expectUnder(tester, e);
  });

  for (final width in [600.0, 1000.0]) {
    testWidgets('display hero: comment under the requester, source on the '
        'track line at ${width.toInt()} px', (tester) async {
      final e = _entry(comment: 'word ' * 50);
      await _pump(
        tester,
        width,
        (context) => context.skin.displayHero(context, HeroData(entry: e)),
      );
      _expectUnder(tester, e);
      final source = tester.getRect(find.byType(SourceBadge));
      final line = tester.getRect(find.text(describeTrack(e.track)));
      expect(source.center.dy, closeTo(line.center.dy, 2));
    });
  }
}
