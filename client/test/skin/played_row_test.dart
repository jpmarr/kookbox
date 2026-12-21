import 'package:flutter_test/flutter_test.dart';
import 'package:kookbox_client/motion/choreographed_queue.dart';
import 'package:kookbox_client/protocol/protocol.dart';
import 'package:kookbox_client/skin/neo_gel/materials.dart';
import 'package:kookbox_client/skin/skin.dart';
import 'package:kookbox_client/skin/skin_scope.dart';
import 'package:material_ui/material_ui.dart';

import '../support/skinned.dart';

QueueEntry _entry(String id) => QueueEntry(
  id: id,
  track: Track(
    ref: TrackRef(source: 'local', id: id),
    title: 'Song $id',
    artist: 'Band',
  ),
  requestedByUserId: 'u:ali',
  requestedByName: 'Ali',
);

Future<GlassPanel> _panel(WidgetTester tester, TileRole role) async {
  await pumpSkinned(
    tester,
    Builder(
      builder: (context) => context.skin.queueTile(
        context,
        QueueTileData(entry: _entry('a'), role: role, flash: 1),
      ),
    ),
  );
  return tester.widget<GlassPanel>(find.byType(GlassPanel).first);
}

List<BoxShadow>? _halo(WidgetTester tester) {
  final box = tester.widget<DecoratedBox>(
    find
        .ancestor(
          of: find.byType(GlassPanel).first,
          matching: find.byType(DecoratedBox),
        )
        .first,
  );
  return (box.decoration as BoxDecoration).boxShadow;
}

void main() {
  testWidgets('neo-gel: played rows sit on the background, no tile', (
    tester,
  ) async {
    final p = await _panel(tester, TileRole.history);
    expect(p.fill, 0);
    expect(p.rim, 0);
    expect(_halo(tester), isNull);
  });

  testWidgets('neo-gel: queued rows keep their tile', (tester) async {
    final p = await _panel(tester, TileRole.queued);
    expect(p.fill, greaterThan(0));
    expect(p.rim, greaterThan(0));
    expect(_halo(tester), isNotNull);
  });
}
