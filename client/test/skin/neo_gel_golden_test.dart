@Tags(['golden'])
library;

import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kookbox_client/domain/notices.dart';
import 'package:kookbox_client/domain/room_strip.dart';
import 'package:kookbox_client/motion/choreographed_queue.dart';
import 'package:kookbox_client/protocol/protocol.dart';
import 'package:kookbox_client/skin/skin.dart';
import 'package:kookbox_client/skin/skin_scope.dart';
import 'package:kookbox_client/ui/avatar.dart';
import 'package:material_ui/material_ui.dart';

import '../support/skinned.dart';

QueueEntry _entry(
  String id,
  String title, {
  String? by,
  String dedication = '',
  bool locked = false,
}) => QueueEntry(
  id: id,
  track: Track(
    ref: TrackRef(source: 'local', id: id),
    title: title,
    artist: 'The Specular Band',
    album: 'Demo',
  ),
  requestedByUserId: by == null ? null : 'u:$by',
  requestedByName: by,
  dedication: dedication,
  locked: locked,
);

class _Gallery extends StatelessWidget {
  const _Gallery();

  @override
  Widget build(BuildContext context) {
    final s = context.skin;
    Widget pad(Widget w) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      child: Align(alignment: Alignment.centerLeft, child: w),
    );
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          s.playingTile(
            context,
            PlayingData(
              entry: _entry(
                'np',
                'Running Up That Hill',
                by: 'Dee',
                dedication: "This one's for accounts!",
              ),
            ),
          ),
          s.queueTile(
            context,
            QueueTileData(
              entry: _entry('h', 'Teardrop', by: 'Sam'),
              role: TileRole.history,
            ),
          ),
          s.queueTile(
            context,
            QueueTileData(entry: _entry('a', 'Dreams', by: 'Ali'), position: 1),
          ),
          s.queueTile(
            context,
            QueueTileData(
              entry: _entry('b', 'Midnight City', locked: true),
              position: 2,
              flash: 1,
            ),
          ),
          pad(
            Row(
              children: [
                s.pollPie(
                  context,
                  const PollData(
                    keep: ['a', 'b', 'c'],
                    skip: ['d', 'e'],
                    remaining: AlwaysStoppedAnimation(.7),
                    animate: false,
                  ),
                ),
                const SizedBox(width: 16),
                const AvatarBadge(avatar: 'headphones:teal', name: 'Ana'),
                const SizedBox(width: 12),
                const AvatarBadge(avatar: null, name: 'Ben', size: 32),
                const Spacer(),
                s.primaryAction(
                  context,
                  ActionData(
                    icon: Icons.add,
                    label: 'Request',
                    onPressed: () {},
                  ),
                ),
              ],
            ),
          ),
          pad(
            s.quotaStrip(
              context,
              const QuotaData(
                line: StripLine(StripIcon.timer, [
                  TextRun('You can request in '),
                  TextRun('12:34', strong: true),
                ], tone: StripTone.warning),
              ),
            ),
          ),
          pad(
            s.balloon(
              context,
              const BalloonData(text: 'for the night shift', author: 'Ana'),
            ),
          ),
          pad(
            s.toast(
              context,
              const ToastData.rich(
                [
                  TextRun('Ali', strong: true),
                  TextRun(' requested '),
                  TextRun('Dreams', strong: true),
                ],
                actor: ActorData(name: 'Ali', avatar: 'favorite:pink'),
                detail: 'Fleetwood Mac',
                position: 1,
                count: 2,
              ),
            ),
          ),
          s.statusOverlay(
            context,
            const StatusData(
              glyph: StatusGlyph.pause,
              actor: ActorData(name: 'Sam', avatar: 'headphones:teal'),
            ),
          ),
          s.chartRow(
            context,
            const ChartRowData(
              rank: 1,
              title: 'Dreams',
              subtitle: '12 requests',
              weeping: true,
            ),
          ),
          pad(
            s.tabBar(
              context,
              TabBarData(
                tabs: const [
                  (Icons.queue_music, 'Playlist'),
                  (Icons.library_music, 'Music'),
                ],
                selected: 0,
                onSelect: (_) {},
              ),
            ),
          ),
        ],
      ),
    );
  }
}

void main() {
  setUpAll(() async {
    final font = File('assets/fonts/Figtree-Variable.ttf').readAsBytesSync();
    await (FontLoader(
      'Figtree',
    )..addFont(Future.value(ByteData.sublistView(font)))).load();
  });

  testWidgets('neo-gel slots at fx off', (tester) async {
    tester.view
      ..physicalSize = const Size(390, 1080)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await loadNeoGelShaders(tester);
    await pumpSkinned(tester, const _Gallery());
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/neo_gel_slots.png'),
    );
  }, skip: !Platform.isMacOS);
}
