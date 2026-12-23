import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:kookbox_client/domain/library_location.dart';
import 'package:kookbox_client/domain/library_tree.dart';
import 'package:kookbox_client/protocol/protocol.dart';

class _Server {
  final asked = <Browse>[];
  final _replies = <Completer<BrowseResult>>[];

  Future<BrowseResult> browse(Browse b) {
    asked.add(b);
    final c = Completer<BrowseResult>();
    _replies.add(c);
    return c.future;
  }

  int get pending => _replies.length;

  Future<void> reply(BrowseResult r, {int at = 0}) async {
    _replies.removeAt(at).complete(r);
    await pumpEventQueue();
  }

  Future<void> fail({int at = 0}) async {
    _replies.removeAt(at).completeError(Exception('boom'));
    await pumpEventQueue();
  }
}

LibraryNode _artist(String id, String title) => LibraryNode(
  ref: BrowseNode(kind: BrowseKind.BROWSE_KIND_ARTIST, id: id),
  title: title,
);

LibraryNode _album(String id, String title) => LibraryNode(
  ref: BrowseNode(kind: BrowseKind.BROWSE_KIND_ALBUM, id: id),
  title: title,
);

Track _track(String id) => Track(
  ref: TrackRef(source: 'local', id: id),
  title: 'T$id',
);

List<LibraryNode> _artists(int from, int n) => [
  for (var i = from; i < from + n; i++)
    _artist('$i', 'A${'$i'.padLeft(3, '0')}'),
];

String _describe(TreeRow r) => switch (r) {
  NodeRow(:final node, :final expanded) =>
    '${'  ' * r.depth}${node.title}${expanded ? ' -' : ''}',
  TrackRow(:final track) => '${'  ' * r.depth}${track.title}',
  LoaderRow(:final offset, :final limit, :final failed) =>
    '${'  ' * r.depth}…$offset+$limit${failed ? ' failed' : ''}',
};

List<String> _rows(LibraryTree t) => t.rows.map(_describe).toList();

void main() {
  test('starts with a loader and fills the root a window at a time', () async {
    final s = _Server();
    final t = LibraryTree(s.browse, pageSize: 2);
    expect(_rows(t), ['…0+2']);
    t.load(t.rows.single as LoaderRow);
    t.load(t.rows.single as LoaderRow);
    expect(s.pending, 1, reason: 'a window is asked for once');
    expect(s.asked.single.hasNode(), isFalse);
    expect(s.asked.single.hasOffset(), isFalse);
    await s.reply(BrowseResult(nodes: _artists(0, 2), more: true));
    expect(_rows(t), ['A000', 'A001', '…2+2']);

    t.load(t.rows.last as LoaderRow);
    expect(s.asked.last.offset, 2);
    await s.reply(BrowseResult(nodes: _artists(2, 1), offset: 2));
    expect(_rows(t), ['A000', 'A001', 'A002']);
    expect(t.empty, isFalse);
  });

  test(
    'a rooted tree lists what is under its node, and keeps why it failed',
    () async {
      final s = _Server();
      final root = _album('x', 'Gold').ref;
      final t = LibraryTree(s.browse, root: root);
      t.load(t.rows.single as LoaderRow);
      expect(s.asked.single.node, root);
      await s.fail();
      expect('${(t.rows.single as LoaderRow).error}', contains('boom'));
      t
        ..refresh()
        ..load(t.rows.single as LoaderRow);
      expect(s.asked.last.node, root);
      await s.reply(BrowseResult(tracks: [_track('1')]));
      expect(_rows(t), ['T1']);
    },
  );

  test('an empty library says so', () async {
    final s = _Server();
    final t = LibraryTree(s.browse)
      ..load(LoaderRow(0, branch: '', offset: 0, limit: 100));
    await s.reply(BrowseResult());
    expect(t.rows, isEmpty);
    expect(t.empty, isTrue);
  });

  test('a rating filter carries whose ratings into pages and seeks', () async {
    final s = _Server();
    final t = LibraryTree(s.browse);
    t.reset(filter: const ListingFilter(LibraryFilter.two, 'u7'));
    t.load(t.rows.single as LoaderRow);
    expect(s.asked.last.filter, SearchFilter.SEARCH_FILTER_TWO_STARS);
    expect(s.asked.last.ratedBy, 'u7');
    unawaited(t.seek('a'));
    await Future<void>.delayed(Duration.zero);
    expect(s.asked.last.seek, 'a');
    expect(s.asked.last.ratedBy, 'u7');
  });

  test(
    'expanding lists children under their node and keeps them when closed',
    () async {
      final s = _Server();
      final t = LibraryTree(s.browse);
      t.load(t.rows.single as LoaderRow);
      await s.reply(
        BrowseResult(nodes: [_artist('1', 'Abba'), _artist('2', 'Bjork')]),
      );
      t.toggle(t.rows.first as NodeRow);
      expect(_rows(t), ['Abba -', '  …0+100', 'Bjork']);
      t.load(t.rows[1] as LoaderRow);
      expect(s.asked.last.node.id, '1');
      await s.reply(BrowseResult(nodes: [_album('7', 'Gold')]));
      t.toggle(t.rows[1] as NodeRow);
      t.load(t.rows[2] as LoaderRow);
      expect(
        s.asked.last.node,
        BrowseNode(kind: BrowseKind.BROWSE_KIND_ALBUM, id: '7'),
      );
      await s.reply(BrowseResult(tracks: [_track('1'), _track('2')]));
      expect(_rows(t), ['Abba -', '  Gold -', '    T1', '    T2', 'Bjork']);

      t.toggle(t.rows.first as NodeRow);
      expect(_rows(t), ['Abba', 'Bjork']);
      t.toggle(t.rows.first as NodeRow);
      expect(_rows(t), ['Abba -', '  Gold -', '    T1', '    T2', 'Bjork']);
      expect(s.pending, 0);
    },
  );

  test(
    'a failed window offers a retry and is not asked for again until then',
    () async {
      final s = _Server();
      final t = LibraryTree(s.browse);
      t.load(t.rows.single as LoaderRow);
      await s.fail();
      expect(_rows(t), ['…0+100 failed']);
      t.load(t.rows.single as LoaderRow);
      expect(s.pending, 0);
      t.retry(t.rows.single as LoaderRow);
      t.load(t.rows.single as LoaderRow);
      expect(s.pending, 1);
    },
  );

  test('a reset drops replies to the old filter', () async {
    final s = _Server();
    final t = LibraryTree(s.browse);
    t.load(t.rows.single as LoaderRow);
    t.reset(filter: const ListingFilter(LibraryFilter.recent));
    t.load(t.rows.single as LoaderRow);
    expect(s.asked.last.filter, SearchFilter.SEARCH_FILTER_RECENTLY_ADDED);
    expect(s.asked.last.hasRatedBy(), isFalse);
    await s.reply(BrowseResult(nodes: _artists(0, 3)));
    expect(_rows(t), ['…0+100']);
    await s.reply(BrowseResult(nodes: _artists(5, 1)));
    expect(_rows(t), ['A005']);
  });

  test('a refresh reloads open branches and keeps them open', () async {
    final s = _Server();
    final t = LibraryTree(s.browse);
    t.load(t.rows.single as LoaderRow);
    await s.reply(BrowseResult(nodes: [_artist('1', 'A')]));
    t.toggle(t.rows.single as NodeRow);
    t.load(t.rows.last as LoaderRow);
    await s.reply(BrowseResult(nodes: [_album('9', 'R')]));
    t.toggle(t.rows.last as NodeRow);
    t.load(t.rows.last as LoaderRow);
    await s.reply(BrowseResult(tracks: [_track('1')]));
    expect(_rows(t), ['A -', '  R -', '    T1']);

    t.refresh();
    t.load(t.rows.single as LoaderRow);
    await s.reply(BrowseResult(nodes: [_artist('1', 'A')]));
    t.load(t.rows.last as LoaderRow);
    await s.reply(BrowseResult(nodes: [_album('9', 'R')]));
    t.load(t.rows.last as LoaderRow);
    await s.reply(BrowseResult(tracks: [_track('1'), _track('2')]));
    expect(_rows(t), ['A -', '  R -', '    T1', '    T2']);
  });

  test(
    'at most two windows are fetched at once, the newest waiting one next',
    () async {
      final s = _Server();
      final t = LibraryTree(s.browse, pageSize: 1);
      t.load(t.rows.single as LoaderRow);
      await s.reply(
        BrowseResult(
          nodes: [_artist('1', 'A'), _artist('2', 'B'), _artist('3', 'C')],
        ),
      );
      for (final r in t.rows.whereType<NodeRow>().toList()) {
        t.toggle(r);
      }
      for (final r in t.rows.whereType<LoaderRow>().toList()) {
        t.load(r);
      }
      expect(s.pending, 2);
      expect(s.asked.skip(1).map((b) => b.node.id), ['1', '2']);
      await s.reply(BrowseResult());
      expect(s.pending, 2);
      expect(s.asked.last.node.id, '3');
    },
  );

  group('seek', () {
    test(
      'jumps to an artist window and loads the gap above it backwards',
      () async {
        final s = _Server();
        final t = LibraryTree(s.browse, pageSize: 2);
        t.load(t.rows.single as LoaderRow);
        await s.reply(BrowseResult(nodes: _artists(0, 2), more: true));

        final row = t.seek('m');
        expect(s.asked.last.seek, 'm');
        await s.reply(
          BrowseResult(
            nodes: _artists(10, 2),
            offset: 10,
            more: true,
            matched: true,
          ),
        );
        expect(t.rowOf((await row)!), 3);
        expect(_rows(t), ['A000', 'A001', '…8+2', 'A010', 'A011', '…12+2']);

        t.load(t.rows[2] as LoaderRow);
        expect(s.asked.last.offset, 8);
        expect(s.asked.last.limit, 2);
        await s.reply(
          BrowseResult(nodes: _artists(8, 2), offset: 8, more: true),
        );
        expect(_rows(t), [
          'A000',
          'A001',
          '…6+2',
          'A008',
          'A009',
          'A010',
          'A011',
          '…12+2',
        ]);
      },
    );

    test(
      'answers from loaded rows when the match is known to be the first',
      () async {
        final s = _Server();
        final t = LibraryTree(s.browse);
        t.load(t.rows.single as LoaderRow);
        await s.reply(
          BrowseResult(
            nodes: [
              _artist('1', 'Abba'),
              _artist('2', 'Bjork'),
              _artist('3', 'Blur'),
            ],
          ),
        );
        expect((await t.seek('BL'))?.title, 'Blur');
        expect(s.pending, 0);
      },
    );

    test('without a match it does not move', () async {
      final s = _Server();
      final t = LibraryTree(s.browse);
      final row = t.seek('qq');
      await s.reply(BrowseResult(nodes: _artists(4, 1), offset: 4));
      expect(await row, isNull);
    });

    test('overlapping seeks send only the latest prefix next', () async {
      final s = _Server();
      final t = LibraryTree(s.browse);
      final first = t.seek('a');
      final second = t.seek('ab');
      final third = t.seek('abc');
      expect(s.pending, 1);
      await s.reply(BrowseResult(nodes: _artists(0, 1), matched: true));
      expect(s.asked.map((b) => b.seek), ['a', 'abc']);
      await s.reply(
        BrowseResult(nodes: [_artist('9', 'Abcd')], offset: 30, matched: true),
      );
      final found = [await first, await second, await third];
      expect(found.map((n) => n?.title).toSet(), {'Abcd'});
    });

    test('reveal opens the artist with the id', () async {
      final s = _Server();
      final t = LibraryTree(s.browse);
      final row = t.reveal('12', 'Björk');
      await s.reply(
        BrowseResult(
          nodes: [_artist('11', 'Björk'), _artist('12', 'Björk')],
          offset: 5,
          matched: true,
        ),
      );
      final node = await row;
      expect(node?.ref.id, '12');
      expect(
        t.rows[t.rowOf(node!)!],
        isA<NodeRow>().having((r) => r.expanded, 'expanded', isTrue),
      );

      t.collapseArtist('12');
      expect((t.rows[t.rowOf(node)!] as NodeRow).expanded, isFalse);
    });

    test('a revealed artist keeps its row when the first page lands after the seek', () async {
      final s = _Server();
      final t = LibraryTree(s.browse, pageSize: 20);
      t.load(t.rows.single as LoaderRow);
      final row = t.reveal('12', 'A012');
      await s.reply(
        BrowseResult(nodes: _artists(12, 8), offset: 12, matched: true),
        at: 1,
      );
      final node = (await row)!;
      expect(t.rowOf(node), 1);

      await s.reply(BrowseResult(nodes: _artists(0, 20)));
      expect(t.rowOf(node), 12);
      expect((t.rows[12] as NodeRow).expanded, isTrue);
    });

    test('a seek over loaded rows returns the row the tree shows', () async {
      final s = _Server();
      final t = LibraryTree(s.browse);
      t.load(t.rows.single as LoaderRow);
      await s.reply(BrowseResult(nodes: _artists(0, 3), more: true));
      final row = t.seek('B');
      await s.reply(
        BrowseResult(nodes: _artists(2, 3), offset: 2, matched: true),
      );
      expect(t.rowOf((await row)!), 2);
    });

    test('a seek over rows that have since moved shows the new rows', () async {
      final s = _Server();
      final t = LibraryTree(s.browse);
      t.load(t.rows.single as LoaderRow);
      await s.reply(
        BrowseResult(nodes: [_artist('1', 'Abba'), _artist('3', 'Cure')]),
      );
      final row = t.seek('B');
      await s.reply(
        BrowseResult(
          nodes: [_artist('2', 'Blur'), _artist('3', 'Cure')],
          offset: 1,
          matched: true,
        ),
      );
      expect((await row)?.title, 'Blur');
      expect(_rows(t), ['Abba', 'Blur', 'Cure']);
    });

    test('reveal opens the unknown artist without seeking', () async {
      final s = _Server();
      final t = LibraryTree(s.browse);
      expect(await t.reveal('', 'Unknown artist'), isNull);
      expect(s.pending, 0);
      t.load(t.rows.single as LoaderRow);
      await s.reply(
        BrowseResult(nodes: [_artist('1', 'Abba'), _artist('', 'Unknown')]),
      );
      expect(
        t.rows[1],
        isA<NodeRow>().having((r) => r.expanded, 'expanded', isTrue),
      );
      expect(t.rows[2], isA<LoaderRow>());
    });

    test('a long name seeks by its first 64 bytes', () async {
      final s = _Server();
      final t = LibraryTree(s.browse);
      final name = 'Ö' * 40;
      final row = t.reveal('7', name);
      expect(s.asked.single.seek, 'Ö' * 32);
      await s.reply(
        BrowseResult(nodes: [_artist('7', name)], offset: 3, matched: true),
      );
      expect((await row)?.ref.id, '7');
    });
  });
}
