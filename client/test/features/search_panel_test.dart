import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:kookbox_client/features/room/search_panel.dart';
import 'package:kookbox_client/net/room_connection.dart';
import 'package:kookbox_client/protocol/protocol.dart';
import 'package:material_ui/material_ui.dart';

class _Server {
  final sent = <Command>[];
  final _replies = <Completer<Result>>[];

  Future<Result> send(Command c) {
    sent.add(c);
    final done = Completer<Result>();
    _replies.add(done);
    return done.future;
  }

  void reply(SearchResult r) =>
      _replies.removeAt(0).complete(Result(search: r));

  void drop() => _replies.removeAt(0).completeError(Disconnected());
}

Track _t(String source, String id) => Track(
  ref: TrackRef(source: source, id: id),
  title: '$source $id',
);

SearchGroup _g(String source, List<Track> tracks, {bool more = false}) =>
    SearchGroup(
      source: source,
      label: source,
      tracks: tracks,
      more: more,
      status: SearchGroupStatus.SEARCH_GROUP_STATUS_OK,
    );

Widget _panel(
  _Server server, {
  Object? sources,
  bool enabled = true,
  LibraryFinder? finder,
}) => MaterialApp(
  home: Scaffold(
    body: SingleChildScrollView(
      child: SearchPanel(
        send: server.send,
        sources: sources,
        enabled: enabled,
        finder: finder,
      ),
    ),
  ),
);

Future<_Server> _pump(WidgetTester tester, {Object? sources}) async {
  final server = _Server();
  await tester.pumpWidget(_panel(server, sources: sources));
  return server;
}

Future<void> _type(WidgetTester tester, String text) async {
  await tester.enterText(find.byKey(const Key('search')), text);
  await tester.pump(const Duration(milliseconds: 300));
}

void main() {
  testWidgets('paging never shows a track twice, preferring the library', (
    tester,
  ) async {
    final server = await _pump(tester);
    await _type(tester, 'x');
    server.reply(
      SearchResult(
        groups: [
          _g('library', [_t('local', '1')], more: true),
          _g('subsonic:home', [
            _t('subsonic:home', 'n1'),
            _t('subsonic:home', 'n1'),
          ], more: true),
        ],
      ),
    );
    await tester.pump();
    await tester.pump();

    await tester.tap(find.byKey(const Key('more-subsonic:home')));
    await tester.pump();
    server.reply(
      SearchResult(
        groups: [
          _g('subsonic:home', [
            _t('subsonic:home', 'n1'),
            _t('subsonic:home', 'n2'),
            _t('subsonic:home', 'n2'),
          ]),
        ],
      ),
    );
    await tester.pump();
    await tester.pump();
    expect(find.text('subsonic:home n1'), findsOneWidget);
    expect(find.text('subsonic:home n2'), findsOneWidget);

    await tester.tap(find.byKey(const Key('more-library')));
    await tester.pump();
    server.reply(
      SearchResult(
        groups: [
          _g('library', [_t('subsonic:home', 'n2')]),
        ],
      ),
    );
    await tester.pump();
    await tester.pump();
    expect(find.text('subsonic:home n2'), findsOneWidget);
    final library = tester.getTopLeft(find.byKey(const Key('group-library')));
    final remote = tester.getTopLeft(
      find.byKey(const Key('group-subsonic:home')),
    );
    final n2 = tester.getTopLeft(find.text('subsonic:home n2'));
    expect(n2.dy, inExclusiveRange(library.dy, remote.dy));
  });

  testWidgets('only the latest query is sent while one is in flight', (
    tester,
  ) async {
    final server = await _pump(tester);
    await _type(tester, 'a');
    await _type(tester, 'ab');
    await _type(tester, 'abc');
    expect(server.sent.map((c) => c.search.query), ['a']);
    server.reply(
      SearchResult(
        groups: [
          _g('library', [_t('local', '1')]),
        ],
      ),
    );
    await tester.pump();
    await tester.pump();
    expect(server.sent.map((c) => c.search.query), ['a', 'abc']);
    expect(find.text('local 1'), findsNothing);
    server.reply(
      SearchResult(
        groups: [
          _g('library', [_t('local', '3')]),
        ],
      ),
    );
    await tester.pump();
    await tester.pump();
    expect(find.text('local 3'), findsOneWidget);
  });

  testWidgets('pages an older server the old way', (tester) async {
    final server = await _pump(tester);
    await _type(tester, 'x');
    server.reply(SearchResult(tracks: [_t('local', '1')], total: 21));
    await tester.pump();
    await tester.pump();
    await tester.tap(find.byKey(const Key('more-library')));
    await tester.pump();
    final more = server.sent.last.search;
    expect(more.hasSource(), isFalse);
    expect(more.page, 1);
    expect(more.pageSize, 20);
    server.reply(SearchResult(tracks: [_t('local', '2')], total: 21, page: 1));
    await tester.pump();
    await tester.pump();
    expect(find.byKey(const Key('more-library')), findsNothing);
  });

  testWidgets('reruns the search when the room sources change', (tester) async {
    var server = await _pump(tester, sources: true);
    await _type(tester, 'x');
    server.reply(
      SearchResult(
        groups: [
          _g('library', [_t('local', '1')]),
        ],
      ),
    );
    await tester.pump();
    await tester.pump();
    final send = server.send;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: SearchPanel(send: send, sources: false),
          ),
        ),
      ),
    );
    expect(server.sent.length, 2);
    expect(server.sent.last.search.merged, isTrue);
    server.reply(SearchResult());
    await tester.pump();
    await tester.pump();
  });

  testWidgets('an edit drops the query queued behind the one in flight', (
    tester,
  ) async {
    final server = await _pump(tester);
    await _type(tester, 'a');
    await _type(tester, 'ab');
    await tester.enterText(find.byKey(const Key('search')), 'abc');
    await tester.pump(const Duration(milliseconds: 100));
    server.reply(SearchResult());
    await tester.pump();
    await tester.pump();
    expect(server.sent.map((c) => c.search.query), ['a']);
    await tester.pump(const Duration(milliseconds: 300));
    expect(server.sent.map((c) => c.search.query), ['a', 'abc']);
    server.reply(SearchResult());
    await tester.pump();
  });

  testWidgets('a source change during the first search reruns it', (
    tester,
  ) async {
    final server = await _pump(tester, sources: true);
    await _type(tester, 'x');
    await tester.pumpWidget(_panel(server, sources: false));
    server.reply(
      SearchResult(
        groups: [
          _g('spotify', [_t('spotify', 's')]),
        ],
      ),
    );
    await tester.pump();
    await tester.pump();
    expect(server.sent.length, 2);
    server.reply(
      SearchResult(
        groups: [
          _g('library', [_t('local', '1')]),
        ],
      ),
    );
    await tester.pump();
    await tester.pump();
    expect(find.text('spotify s'), findsNothing);
    expect(find.text('local 1'), findsOneWidget);
  });

  testWidgets('a source change while offline reruns once live', (tester) async {
    final server = await _pump(tester, sources: true);
    await _type(tester, 'x');
    server.reply(
      SearchResult(
        groups: [
          _g('library', [_t('local', '1')]),
        ],
      ),
    );
    await tester.pump();
    await tester.pump();
    await tester.pumpWidget(_panel(server, sources: false, enabled: false));
    expect(server.sent.length, 1);
    await tester.pumpWidget(_panel(server, sources: false));
    expect(server.sent.length, 2);
    server.reply(SearchResult());
    await tester.pump();
  });

  testWidgets('a promoted library hit keeps the remote artwork and note', (
    tester,
  ) async {
    final server = await _pump(tester);
    await _type(tester, 'x');
    final remote = _t('subsonic:home', 'n2')
      ..artUrl = '/art/subsonic:home/a2'
      ..alsoOn.add('Spotify');
    server.reply(
      SearchResult(
        groups: [
          _g('library', [_t('local', '1')], more: true),
          _g('subsonic:home', [remote]),
        ],
      ),
    );
    await tester.pump();
    await tester.pump();
    await tester.tap(find.byKey(const Key('more-library')));
    await tester.pump();
    server.reply(
      SearchResult(
        groups: [
          _g('library', [_t('subsonic:home', 'n2')]),
        ],
      ),
    );
    await tester.pump();
    await tester.pump();
    expect(find.textContaining('also on Spotify'), findsOneWidget);
  });

  testWidgets('a search lost to a disconnection reruns once live', (
    tester,
  ) async {
    final server = await _pump(tester);
    await _type(tester, 'x');
    server.drop();
    await tester.pump();
    await tester.pump();
    await tester.pumpWidget(_panel(server, enabled: false));
    expect(server.sent.length, 1);
    await tester.pumpWidget(_panel(server));
    expect(server.sent.length, 2);
    server.reply(SearchResult());
    await tester.pump();
  });

  testWidgets('a find from the queue searches, and again for the same query', (
    tester,
  ) async {
    final server = _Server();
    final finder = LibraryFinder();
    addTearDown(finder.dispose);
    await tester.pumpWidget(_panel(server, finder: finder));
    finder.find('Blur Song 2');
    await tester.pump();
    expect(server.sent.single.search.query, 'Blur Song 2');
    expect(
      tester
          .widget<TextField>(find.byKey(const Key('search')))
          .controller!
          .text,
      'Blur Song 2',
    );
    server.reply(
      SearchResult(
        groups: [
          _g('library', [_t('local', '1')]),
        ],
      ),
    );
    await tester.pump();
    finder.find('Blur Song 2');
    await tester.pump();
    expect(server.sent, hasLength(2));
  });
}
