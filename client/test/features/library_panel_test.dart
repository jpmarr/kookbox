import 'dart:async';
import 'dart:io';

import 'package:fixnum/fixnum.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kookbox_client/domain/library_location.dart';
import 'package:kookbox_client/domain/roster.dart';
import 'package:kookbox_client/features/room/library/library_panel.dart';
import 'package:kookbox_client/features/room/queue_menu.dart';
import 'package:kookbox_client/net/room_connection.dart';
import 'package:kookbox_client/skin/skin.dart';
import 'package:kookbox_client/theme/core_tokens.dart';
import 'package:kookbox_client/skin/neo_gel/materials.dart';
import 'package:kookbox_client/skin/skin_scope.dart';
import 'package:kookbox_client/skin/star_rater.dart';
import 'package:kookbox_client/ui/source_badge.dart';
import 'package:kookbox_client/protocol/protocol.dart';
import 'package:kookbox_client/state/room_state.dart';
import 'package:material_ui/material_ui.dart';

import '../support/skinned.dart';

class _Server {
  final sent = <Command>[];
  final _searches = <Completer<Result>>[];
  final _browses = <Completer<Result>>[];
  Result Function(Command)? answer;

  Future<Result> send(Command c) {
    sent.add(c);
    if (c.hasSearch()) return (_searches..add(Completer())).last.future;
    if (c.hasBrowse()) return (_browses..add(Completer())).last.future;
    return Future.sync(() => answer?.call(c) ?? Result());
  }

  List<Command> get searches => sent.where((c) => c.hasSearch()).toList();
  List<Command> get browses => sent.where((c) => c.hasBrowse()).toList();
  int get pendingBrowses => _browses.length;

  void reply(SearchResult r) =>
      _searches.removeAt(0).complete(Result(search: r));

  void drop() => _searches.removeAt(0).completeError(Disconnected());

  void browse(BrowseResult r) =>
      _browses.removeAt(0).complete(Result(browse: r));

  void failBrowse(Object e) => _browses.removeAt(0).completeError(e);
}

class _Host extends StatefulWidget {
  const _Host({
    super.key,
    required this.server,
    required this.room,
    this.permissions = const LibraryPermissions(request: true),
    this.recipients = const [],
    this.location = const LibraryLocation(music: true),
    this.finder,
    this.active = true,
    this.raters = const [],
    this.canRate = false,
    this.addRestOfAlbum,
  });

  final _Server server;
  final Future<({String message, bool ok})> Function(String)? addRestOfAlbum;
  final List<ActorData> raters;
  final bool canRate;
  final bool active;
  final RoomState room;
  final LibraryPermissions permissions;
  final List<Person> recipients;
  final LibraryLocation location;
  final LibraryFinder? finder;

  @override
  State<_Host> createState() => _HostState();
}

class _HostState extends State<_Host> {
  late var location = widget.location;
  late var room = widget.room;
  var live = true;
  late var active = widget.active;
  late List<ActorData>? raters = widget.raters;
  var ratingsGen = 0;
  var tagsGen = 0;
  Object? sources = 1;
  final navigations = <(LibraryLocation, bool)>[];
  final history = <int>[];
  final rated = <(String, int)>[];

  void update(void Function() f) => setState(f);

  @override
  Widget build(BuildContext context) => LibraryPanel(
    send: widget.server.send,
    active: active,
    view: RoomView(
      live ? LinkStatus.live : LinkStatus.reconnecting,
      room,
      serverOffsetMs: 0,
    ),
    location: location,
    onNavigate: (to, {replace = false}) {
      navigations.add((to, replace));
      setState(() => location = to);
    },
    onHistory: history.add,
    permissions: widget.permissions,
    recipients: widget.recipients,
    sources: sources,
    finder: widget.finder,
    raters: raters,
    ratingsGen: ratingsGen,
    tagsGen: tagsGen,
    onRated: widget.canRate ? (id, stars) => rated.add((id, stars)) : null,
    addRestOfAlbum: widget.addRestOfAlbum,
  );
}

Track _t(String source, String id, {int? added}) => Track(
  ref: TrackRef(source: source, id: id),
  title: '$source $id',
  addedUnixMs: added == null ? null : Int64(added),
);

SearchGroup _g(String source, List<Track> tracks, {bool more = false}) =>
    SearchGroup(
      source: source,
      label: source,
      tracks: tracks,
      more: more,
      status: SearchGroupStatus.SEARCH_GROUP_STATUS_OK,
    );

LibraryNode _artist(String id, String title, {int added = 0}) => LibraryNode(
  ref: BrowseNode(kind: BrowseKind.BROWSE_KIND_ARTIST, id: id),
  title: title,
  newestAddedUnixMs: Int64(added),
);

LibraryNode _album(String id, String title, {String? source}) => LibraryNode(
  ref: BrowseNode(kind: BrowseKind.BROWSE_KIND_ALBUM, id: id),
  title: title,
  album: source == null ? null : AlbumRef(source: source, id: id),
);

RoomState _room({
  List<QueueEntry> queue = const [],
  QueueEntry? nowPlaying,
  List<BanInfo> bans = const [],
}) => RoomState(
  roomId: 'main',
  epoch: 'e1',
  queue: queue,
  nowPlaying: nowPlaying,
  bans: bans,
);

final _key = GlobalKey<_HostState>();

Future<_Server> _pump(
  WidgetTester tester, {
  RoomState? room,
  LibraryPermissions permissions = const LibraryPermissions(request: true),
  LibraryLocation location = const LibraryLocation(music: true),
  LibraryFinder? finder,
  String skin = 'neo-gel',
  bool active = true,
  List<Person> recipients = const [],
  List<ActorData> raters = const [],
  bool canRate = false,
  Future<({String message, bool ok})> Function(String)? addRestOfAlbum,
}) async {
  final server = _Server();
  await pumpSkinned(
    tester,
    _Host(
      key: _key,
      server: server,
      room: room ?? _room(),
      permissions: permissions,
      recipients: recipients,
      location: location,
      finder: finder,
      active: active,
      raters: raters,
      canRate: canRate,
      addRestOfAlbum: addRestOfAlbum,
    ),
    skin: skin,
  );
  await tester.pump();
  return server;
}

_HostState get _host => _key.currentState!;

Future<void> _type(WidgetTester tester, String text) async {
  await tester.enterText(find.byKey(const Key('search')), text);
  await tester.pump(const Duration(milliseconds: 300));
}

Future<void> _frames(WidgetTester tester) async {
  for (var i = 0; i < 20; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump();
}

Future<void> _openFilters(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('library-filter')));
  await _frames(tester);
}

Future<void> _closeFilters(WidgetTester tester) async {
  await tester.tapAt(const Offset(5, 5));
  await _frames(tester);
}

Future<void> _pick(WidgetTester tester, String key) async {
  await _openFilters(tester);
  await tester.tap(find.byKey(Key(key)));
  await _closeFilters(tester);
}

Future<_Server> _tree(
  WidgetTester tester,
  List<LibraryNode> artists, {
  RoomState? room,
  LibraryPermissions permissions = const LibraryPermissions(request: true),
  Future<({String message, bool ok})> Function(String)? addRestOfAlbum,
}) async {
  final server = await _pump(
    tester,
    room: room,
    permissions: permissions,
    addRestOfAlbum: addRestOfAlbum,
  );
  server.browse(BrowseResult(nodes: artists));
  await _settle(tester);
  return server;
}

Future<void> _open(
  WidgetTester tester,
  _Server server,
  String title,
  BrowseResult r,
) async {
  await tester.tap(find.text(title));
  await _settle(tester);
  server.browse(r);
  await _settle(tester);
}

void main() {
  group('tree', () {
    testWidgets('fetches lazily as nodes open', (tester) async {
      final server = await _pump(tester);
      expect(find.text('Fetching…'), findsOneWidget);
      expect(server.browses.single.browse.hasNode(), isFalse);
      server.browse(
        BrowseResult(nodes: [_artist('1', 'Abba'), _artist('2', 'Blur')]),
      );
      await _settle(tester);
      expect(find.text('Abba'), findsOneWidget);
      expect(find.text('Fetching…'), findsNothing);

      await tester.tap(find.text('Abba'));
      await _settle(tester);
      expect(find.text('Fetching…'), findsOneWidget);
      expect(server.browses.last.browse.node.id, '1');
      expect(_host.navigations.last.$1.artistId, '1');
      expect(_host.navigations.last.$1.artistName, 'Abba');
      expect(_host.navigations.last.$2, isTrue);
      server.browse(
        BrowseResult(nodes: [_album('7', 'Gold', source: 'local')]),
      );
      await _settle(tester);

      await _open(
        tester,
        server,
        'Gold',
        BrowseResult(tracks: [_t('local', '1'), _t('local', '2')]),
      );
      expect(find.text('local 1'), findsOneWidget);
      expect(
        server.browses.last.browse.node.kind,
        BrowseKind.BROWSE_KIND_ALBUM,
      );
    });

    testWidgets('a failed window retries on tap', (tester) async {
      final server = await _pump(tester);
      server._browses.removeAt(0).completeError(Exception('down'));
      await _settle(tester);
      expect(find.text("Couldn't load · tap to retry"), findsOneWidget);
      await tester.tap(find.text("Couldn't load · tap to retry"));
      await _settle(tester);
      expect(server.browses, hasLength(2));
    });

    testWidgets('type-ahead jumps to the first matching artist', (
      tester,
    ) async {
      final server = await _pump(tester);
      server.browse(
        BrowseResult(
          nodes: [
            for (var i = 0; i < 100; i++)
              _artist('$i', 'A${'$i'.padLeft(3, '0')}'),
          ],
          more: true,
        ),
      );
      await _settle(tester);
      await tester.tap(find.text('A000'));
      await _settle(tester);
      server.browse(BrowseResult());
      await _settle(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyM);
      await tester.pump();
      expect(server.browses.last.browse.seek, 'm');
      server.browse(
        BrowseResult(
          nodes: [
            _artist('500', 'Madness'),
            for (var i = 501; i < 520; i++) _artist('$i', 'Muse $i'),
          ],
          offset: 500,
          matched: true,
          more: true,
        ),
      );
      await _settle(tester);
      await tester.pump();
      expect(find.text('Madness'), findsOneWidget);
      final at = tester.getTopLeft(find.text('Madness')).dy;

      final gap = server.browses.last.browse;
      expect(gap.offset, 400);
      server.browse(
        BrowseResult(
          nodes: [for (var i = 400; i < 500; i++) _artist('$i', 'L$i')],
          offset: 400,
          more: true,
        ),
      );
      await _settle(tester);
      expect(find.text('Madness'), findsOneWidget);
      expect(tester.getTopLeft(find.text('Madness')).dy, at);
    });

    testWidgets('a revealed artist from history opens', (tester) async {
      final server = await _pump(
        tester,
        location: const LibraryLocation(
          music: true,
          artistId: '9',
          artistName: 'Muse',
        ),
      );
      final seek = server.browses.firstWhere((c) => c.browse.seek.isNotEmpty);
      expect(seek.browse.seek, 'Muse');
      final at = server.browses.indexOf(seek);
      server._browses
          .removeAt(at)
          .complete(
            Result(
              browse: BrowseResult(
                nodes: [_artist('9', 'Muse')],
                offset: 40,
                matched: true,
              ),
            ),
          );
      await _settle(tester);
      expect(server.browses.last.browse.node.id, '9');
    });

    testWidgets('expanding an artist mid-list keeps the scroll position', (
      tester,
    ) async {
      final server = await _tree(tester, [
        for (var i = 0; i < 100; i++) _artist('$i', 'A${'$i'.padLeft(3, '0')}'),
      ]);
      await tester.drag(
        find.byKey(const Key('library-tree')),
        const Offset(0, -1000),
      );
      await _settle(tester);
      final scroll = tester
          .widget<ListView>(find.byKey(const Key('library-tree')))
          .controller!;
      final offset = scroll.offset;
      expect(offset, greaterThan(0));
      final row = find
          .descendant(
            of: find.byKey(const Key('library-tree')),
            matching: find.byType(Text),
          )
          .evaluate()
          .map((e) => (e.widget as Text).data)
          .whereType<String>()
          .where((t) => t.startsWith('A0'))
          .elementAt(4);
      final at = tester.getTopLeft(find.text(row)).dy;

      await tester.tap(find.text(row));
      await _settle(tester);
      expect(_host.navigations.last.$1.artistName, row);
      while (server.pendingBrowses > 0) {
        server.browse(
          BrowseResult(nodes: [_album('7', 'Gold', source: 'local')]),
        );
        await _settle(tester);
      }
      await _frames(tester);

      expect(find.text('Gold'), findsOneWidget);
      expect(scroll.offset, offset);
      expect(tester.getTopLeft(find.text(row)).dy, at);
    });

    testWidgets('recently added filters the tree', (tester) async {
      final server = await _tree(tester, [_artist('1', 'Abba')]);
      await _pick(tester, 'filter-recent');
      expect(_host.navigations.last.$1.recent, isTrue);
      expect(
        server.browses.last.browse.filter,
        SearchFilter.SEARCH_FILTER_RECENTLY_ADDED,
      );
      expect(find.text('Abba'), findsNothing);
    });

    testWidgets('reloads when the room sources change, once live', (
      tester,
    ) async {
      final server = await _tree(tester, [_artist('1', 'Abba')]);
      _host.update(() {
        _host.sources = 2;
        _host.live = false;
      });
      await _settle(tester);
      expect(server.browses, hasLength(1));
      _host.update(() => _host.live = true);
      await _settle(tester);
      expect(server.browses, hasLength(2));
      expect(find.text('Abba'), findsNothing);
    });

    testWidgets('a 50k library builds only the visible rows', (tester) async {
      var built = 0;
      final server = await _pump(tester);
      server.browse(
        BrowseResult(
          nodes: [for (var i = 0; i < 200; i++) _artist('$i', 'Artist $i')],
          more: true,
        ),
      );
      await _settle(tester);
      built = find.byType(Text).evaluate().length;
      expect(find.text('Artist 0'), findsOneWidget);
      expect(find.text('Artist 199'), findsNothing);
      expect(built, lessThan(200));
      await tester.drag(
        find.byKey(const Key('library-tree')),
        const Offset(0, -20000),
      );
      await _settle(tester);
      expect(find.text('Fetching…'), findsOneWidget);
      expect(server.browses.last.browse.offset, 200);
    });
  });

  group('badges and actions', () {
    QueueEntry entry(String id, Track t, {String by = ''}) =>
        QueueEntry(id: id, track: t, requestedByUserId: by);

    testWidgets('marks queued, playing, new and banned tracks', (tester) async {
      final now = DateTime.now().millisecondsSinceEpoch;
      final server = await _pump(
        tester,
        room: _room(
          nowPlaying: entry('p', _t('local', '1')),
          queue: [
            entry('q', _t('local', '2'), by: 'u1'),
            entry('f', _t('local', '3')),
          ],
          bans: [
            BanInfo(
              target: BanTarget(
                track: TrackRef(source: 'local', id: '4'),
              ),
            ),
            BanInfo(
              target: BanTarget(
                track: TrackRef(source: 'local', id: '5'),
              ),
              untilUnixMs: Int64(now - 1000),
            ),
          ],
        ),
      );
      await _type(tester, 'x');
      server.reply(
        SearchResult(
          groups: [
            _g('library', [
              _t('local', '1', added: now - 100000),
              _t('local', '2', added: now - 30 * 86400000),
              _t('local', '3', added: now),
              _t('local', '4'),
              _t('local', '5'),
            ]),
          ],
        ),
      );
      await _settle(tester);
      Finder inRow(String id, Finder f) =>
          find.descendant(of: find.byKey(Key('result-local/$id')), matching: f);
      expect(inRow('1', find.text('Playing')), findsOneWidget);
      expect(inRow('1', find.text('New')), findsOneWidget);
      expect(inRow('2', find.text('Requested')), findsOneWidget);
      expect(inRow('2', find.text('New')), findsNothing);
      expect(
        inRow('3', find.text('Requested')),
        findsNothing,
        reason: 'a filler stays requestable',
      );
      expect(inRow('4', find.text('Banned')), findsOneWidget);
      expect(
        inRow('5', find.textContaining('Banned')),
        findsNothing,
        reason: 'expired',
      );

      final requestable = tester.widget<FilledButton>(
        inRow('3', find.byType(FilledButton)),
      );
      expect(requestable.onPressed, isNotNull);
      for (final id in ['1', '2', '4']) {
        expect(
          tester
              .widget<FilledButton>(inRow(id, find.byType(FilledButton)))
              .onPressed,
          isNull,
        );
      }
    });

    testWidgets('quick request sends at once and toasts', (tester) async {
      final server = await _pump(tester);
      await _type(tester, 'x');
      server.reply(
        SearchResult(
          groups: [
            _g('library', [_t('local', '1')]),
          ],
        ),
      );
      await _settle(tester);
      await tester.tap(find.text('Request'));
      await _settle(tester);
      final req = server.sent.last.request;
      expect(req.track.id, '1');
      expect(req.hasDedication(), isFalse);
      expect(req.hasLocked(), isFalse);
      expect(find.text('Requested local 1'), findsOneWidget);
      await tester.pump(const Duration(seconds: 3));
    });

    testWidgets('requesting with a dedication and a lock', (tester) async {
      final server = await _pump(
        tester,
        permissions: const LibraryPermissions(request: true, lock: true),
      );
      await _type(tester, 'x');
      server.reply(
        SearchResult(
          groups: [
            _g('library', [_t('local', '1')]),
          ],
        ),
      );
      await _settle(tester);
      await tester.longPress(find.text('local 1'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('library-action-request')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('request-dedication')),
        ' For Sam ',
      );
      await tester.tap(find.byKey(const Key('request-locked')));
      await tester.tap(find.byKey(const Key('request-confirm')));
      await tester.pumpAndSettle();
      final req = server.sent.last.request;
      expect(req.dedication, 'For Sam');
      expect(req.locked, isTrue);
      expect(req.hasNonAutoplay(), isFalse);
    });

    testWidgets('dedicating to someone sends the recipient', (tester) async {
      final server = await _pump(
        tester,
        recipients: const [Person(userId: 'u_sam', name: 'Sam', online: true)],
      );
      await _type(tester, 'x');
      server.reply(
        SearchResult(
          groups: [
            _g('library', [_t('local', '1')]),
          ],
        ),
      );
      await _settle(tester);
      await tester.longPress(find.text('local 1'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('library-action-request')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('request-recipient')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sam').last);
      await tester.pumpAndSettle();
      expect(find.text('Dedication'), findsOneWidget);
      await tester.tap(find.byKey(const Key('request-confirm')));
      await tester.pumpAndSettle();
      final req = server.sent.last.request;
      expect(req.dedicatedToUserId, 'u_sam');
      expect(req.hasDedication(), isFalse);
    });

    testWidgets('no lock without the permission, and no ban either', (
      tester,
    ) async {
      final server = await _pump(tester);
      await _type(tester, 'x');
      server.reply(
        SearchResult(
          groups: [
            _g('library', [_t('local', '1', added: 5)]),
          ],
        ),
      );
      await _settle(tester);
      await tester.longPress(find.text('local 1'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('library-action-ban')), findsNothing);
      await tester.tap(find.byKey(const Key('library-action-request')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('request-locked')), findsNothing);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(server.sent.where((c) => c.hasRequest()), isEmpty);
    });

    testWidgets('bans a library track for an hour, then lifts it', (
      tester,
    ) async {
      final server = await _pump(
        tester,
        permissions: const LibraryPermissions(request: true, ban: true),
      );
      await _type(tester, 'x');
      server.reply(
        SearchResult(
          groups: [
            _g('library', [_t('local', '1', added: 5), _t('spotify', 's1')]),
          ],
        ),
      );
      await _settle(tester);
      await tester.longPress(find.text('spotify s1'));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('library-action-ban')),
        findsNothing,
        reason: 'not in the library',
      );
      await tester.tapAt(Offset.zero);
      await tester.pumpAndSettle();

      final before = DateTime.now().millisecondsSinceEpoch;
      await tester.longPress(find.text('local 1'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('library-action-ban')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('ban-hour')));
      await tester.pumpAndSettle();
      final ban = server.sent.last.ban;
      expect(ban.target.track.id, '1');
      expect(ban.untilUnixMs.toInt() - before, closeTo(3600000, 60000));

      _host.update(
        () => _host.room = _room(
          bans: [BanInfo(target: ban.target, untilUnixMs: ban.untilUnixMs)],
        ),
      );
      await _settle(tester);
      expect(find.textContaining('Banned until'), findsOneWidget);
      await tester.longPress(find.text('local 1'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('library-action-unban')));
      await tester.pumpAndSettle();
      expect(server.sent.last.unban.target.track.id, '1');
    });

    testWidgets('a permanent ban sends no expiry', (tester) async {
      final server = await _pump(
        tester,
        permissions: const LibraryPermissions(request: true, ban: true),
      );
      await _type(tester, 'x');
      server.reply(
        SearchResult(
          groups: [
            _g('library', [_t('local', '1', added: 5)]),
          ],
        ),
      );
      await _settle(tester);
      await tester.longPress(find.text('local 1'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('library-action-ban')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('ban-permanent')));
      await tester.pumpAndSettle();
      expect(server.sent.last.ban.hasUntilUnixMs(), isFalse);
    });

    testWidgets('a single-source album can be requested whole', (tester) async {
      final server = await _tree(
        tester,
        [_artist('1', 'Abba')],
        permissions: const LibraryPermissions(
          request: true,
          requestAlbum: true,
        ),
      );
      await _open(
        tester,
        server,
        'Abba',
        BrowseResult(
          nodes: [
            _album('7', 'Gold', source: 'local'),
            _album('8', 'Mixed'),
          ],
        ),
      );
      expect(
        find.ancestor(
          of: find.text('Mixed'),
          matching: find.byType(QueueTileChrome),
        ),
        findsNothing,
      );
      await tester.longPress(find.text('Gold'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('library-action-requestAlbum')));
      await tester.pumpAndSettle();
      expect(
        server.sent.last.request.album,
        AlbumRef(source: 'local', id: '7'),
      );
    });

    testWidgets('the owner can add the rest of a Spotify album', (
      tester,
    ) async {
      final asked = <String>[];
      final server = await _tree(
        tester,
        [_artist('1', 'Abba')],
        permissions: const LibraryPermissions(requestAlbum: true),
        addRestOfAlbum: (id) async {
          asked.add(id);
          return (message: 'Imported. Added 3.', ok: true);
        },
      );
      await _open(
        tester,
        server,
        'Abba',
        BrowseResult(
          nodes: [
            _album('7', 'Gold', source: 'spotify'),
            _album('8', 'Arrival', source: 'local'),
          ],
        ),
      );
      await tester.longPress(find.text('Arrival'));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('library-action-requestAlbum')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('library-action-addRestOfAlbum')),
        findsNothing,
      );
      await tester.tapAt(Offset.zero);
      await tester.pumpAndSettle();
      await tester.longPress(find.text('Gold'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('library-action-addRestOfAlbum')));
      await tester.pumpAndSettle();
      expect(asked, ['7']);
      expect(find.text('Imported. Added 3.'), findsOneWidget);
      await tester.pump(const Duration(seconds: 7));
    });

    testWidgets('without the owner callback a Spotify album has no add-rest', (
      tester,
    ) async {
      final server = await _tree(tester, [
        _artist('1', 'Abba'),
      ], permissions: const LibraryPermissions(requestAlbum: true));
      await _open(
        tester,
        server,
        'Abba',
        BrowseResult(nodes: [_album('7', 'Gold', source: 'spotify')]),
      );
      await tester.longPress(find.text('Gold'));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('library-action-requestAlbum')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('library-action-addRestOfAlbum')),
        findsNothing,
      );
    });

    testWidgets('a failed request toasts the server reason', (tester) async {
      final server = await _pump(tester);
      server.answer = (_) => throw CommandError(
        Error(code: ErrorCode.ERROR_CODE_QUOTA, detail: 'quota used up'),
      );
      await _type(tester, 'x');
      server.reply(
        SearchResult(
          groups: [
            _g('library', [_t('local', '1')]),
          ],
        ),
      );
      await _settle(tester);
      await tester.tap(find.text('Request'));
      await _settle(tester);
      expect(
        find.text('Could not request local 1: quota used up'),
        findsOneWidget,
      );
      await tester.pump(const Duration(seconds: 7));
    });
  });

  group('history', () {
    testWidgets('a settled search pushes, refinements replace, buttons step', (
      tester,
    ) async {
      final server = await _pump(tester);
      await _type(tester, 'bl');
      await _type(tester, 'blu');
      expect(_host.navigations.map((n) => (n.$1.query, n.$2)), [
        ('bl', false),
        ('blu', true),
      ]);
      await tester.tap(find.byKey(const Key('library-back')));
      await tester.tap(find.byKey(const Key('library-forward')));
      expect(_host.history, [-1, 1]);
      server.reply(SearchResult());
    });

    testWidgets('going back to another query searches it', (tester) async {
      final server = await _pump(tester);
      await _type(tester, 'blue');
      server.reply(SearchResult());
      await _settle(tester);
      _host.update(
        () => _host.location = const LibraryLocation(music: true, query: 'red'),
      );
      await _settle(tester);
      expect(server.searches.last.search.query, 'red');
      expect(
        tester
            .widget<TextField>(find.byKey(const Key('search')))
            .controller!
            .text,
        'red',
      );
      _host.update(() => _host.location = const LibraryLocation(music: true));
      await _settle(tester);
      expect(find.byKey(const Key('library-tree')), findsOneWidget);
      server.reply(SearchResult());
    });
  });

  group('typing', () {
    TextEditingValue box(WidgetTester tester) => tester
        .widget<TextField>(find.byKey(const Key('search')))
        .controller!
        .value;

    testWidgets('a letter typed before the location catches up stays', (
      tester,
    ) async {
      final server = await _pump(tester);
      await tester.enterText(find.byKey(const Key('search')), 'bl');
      await tester.binding.delayed(const Duration(milliseconds: 300));
      expect(_host.navigations.single.$1.query, 'bl');
      tester.testTextInput.enterText('blu');
      await tester.pump();
      expect(box(tester).text, 'blu');
      expect(box(tester).selection, const TextSelection.collapsed(offset: 3));
      await tester.pump(const Duration(milliseconds: 300));
      expect(_host.location.query, 'blu');
      server.reply(SearchResult());
      await tester.pump();
      server.reply(SearchResult());
    });

    testWidgets('back and forward set the focused box without selecting it', (
      tester,
    ) async {
      final server = await _pump(tester);
      await _type(tester, 'blue');
      for (final query in ['', 'blue', 'red']) {
        _host.update(
          () => _host.location = LibraryLocation(music: true, query: query),
        );
        await _settle(tester);
        expect(box(tester).text, query);
        expect(
          box(tester).selection,
          TextSelection.collapsed(offset: query.length),
        );
      }
      server.reply(SearchResult());
      await tester.pump();
      server.reply(SearchResult());
    }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));
  });

  group('covers', () {
    final artist = _artist('ar', 'Abba'), album = _album('al', 'Gold');
    SearchResult found({List<Track> tracks = const []}) => SearchResult(
      groups: [
        _g('library', []),
        _g('spotify', tracks)..nodes.addAll([artist, album]),
      ],
    );
    Finder cover(String id) => find.byKey(ValueKey('cover-spotify-$id'));

    Future<_Server> search(
      WidgetTester tester, {
      String skin = 'neo-gel',
    }) async {
      final server = await _pump(
        tester,
        skin: skin,
        canRate: true,
        permissions: const LibraryPermissions(
          request: true,
          requestAlbum: true,
          tags: true,
        ),
      );
      server.browse(BrowseResult());
      await _type(tester, 'abba');
      server.reply(found(tracks: [_t('spotify', 's1')]));
      await _settle(tester);
      return server;
    }

    for (final skin in ['neo-gel', 'minimal']) {
      testWidgets('$skin: an artist opens to albums, then tracks to request', (
        tester,
      ) async {
        final server = await search(tester, skin: skin);
        final before = server.browses.length;
        await tester.tap(cover('ar'));
        await _settle(tester);
        expect(server.browses, hasLength(before + 1));
        expect(server.browses.last.browse.source, 'spotify');
        expect(server.browses.last.browse.node, artist.ref);
        server.browse(
          BrowseResult(
            nodes: [
              _album('a1', 'Arrival')
                ..year = 1976
                ..subtitle = 'Single',
            ],
          ),
        );
        await _settle(tester);
        expect(
          find.textContaining(RegExp('1976 · single', caseSensitive: false)),
          findsOneWidget,
        );
        expect(
          find.ancestor(
            of: find.text('Arrival'),
            matching: find.byType(QueueTileChrome),
          ),
          findsNothing,
        );
        await tester.tap(find.text('Arrival'));
        await _settle(tester);
        expect(server.browses.last.browse.node.id, 'a1');
        server.browse(BrowseResult(tracks: [_t('spotify', 't1')]));
        await _settle(tester);
        expect(_host.navigations.where((n) => n.$1.artistId != null), isEmpty);
        await tester.tap(
          find
              .descendant(
                of: find.byKey(const ValueKey('track-spotify/t1')),
                matching: find.byWidgetPredicate(
                  (w) => w is ButtonStyleButton || w is IconButton,
                ),
              )
              .first,
        );
        await _settle(tester);
        expect(server.sent.last.request.track.id, 't1');
        await _frames(tester);
      });
    }

    testWidgets(
      'another cover replaces the open one, and a second tap closes',
      (tester) async {
        final server = await search(tester);
        await tester.tap(cover('ar'));
        await _settle(tester);
        server.browse(BrowseResult(nodes: [_album('a1', 'Arrival')]));
        await _settle(tester);
        await tester.tap(cover('al'));
        await _settle(tester);
        expect(find.text('Arrival'), findsNothing);
        server.browse(BrowseResult(tracks: [_t('spotify', 't1')]));
        await _settle(tester);
        expect(find.text('spotify t1'), findsOneWidget);
        await tester.tap(cover('al'));
        await _settle(tester);
        expect(find.text('spotify t1'), findsNothing);
        expect(find.text('spotify s1'), findsOneWidget);
      },
    );

    testWidgets('a rerun keeps the open cover; a new search closes it', (
      tester,
    ) async {
      final server = await search(tester);
      await tester.tap(cover('al'));
      await _settle(tester);
      server.browse(BrowseResult(tracks: [_t('spotify', 't1')]));
      await _settle(tester);
      _host.update(() => _host.ratingsGen++);
      await _settle(tester);
      server.reply(found());
      await _settle(tester);
      expect(find.text('spotify t1'), findsOneWidget);
      await _type(tester, 'abba gold');
      server.reply(found());
      await _settle(tester);
      expect(cover('al'), findsOneWidget);
      expect(find.text('spotify t1'), findsNothing);
      expect(find.text('no matches'), findsOneWidget);
    });

    testWidgets('a cover that fails says why and retries', (tester) async {
      final server = await search(tester);
      await tester.tap(cover('al'));
      await _settle(tester);
      server.failBrowse(
        CommandError(
          Error(
            code: ErrorCode.ERROR_CODE_UNAVAILABLE,
            detail: 'Spotify is resting for the rest of the hour',
          ),
        ),
      );
      await _settle(tester);
      final row = find.text(
        'Spotify is resting for the rest of the hour · tap to retry',
      );
      expect(row, findsOneWidget);
      final asked = server.browses.length;
      await tester.tap(row);
      await _settle(tester);
      expect(server.browses, hasLength(asked + 1));
    });
  });

  group('search', () {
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
      await _settle(tester);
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
      await _settle(tester);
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
      await _settle(tester);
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
      expect(server.searches.map((c) => c.search.query), ['a']);
      server.reply(
        SearchResult(
          groups: [
            _g('library', [_t('local', '1')]),
          ],
        ),
      );
      await _settle(tester);
      expect(server.searches.map((c) => c.search.query), ['a', 'abc']);
      expect(find.text('local 1'), findsNothing);
      server.reply(
        SearchResult(
          groups: [
            _g('library', [_t('local', '3')]),
          ],
        ),
      );
      await _settle(tester);
      expect(find.text('local 3'), findsOneWidget);
    });

    testWidgets('pages an older server the old way', (tester) async {
      final server = await _pump(tester);
      await _type(tester, 'x');
      server.reply(SearchResult(tracks: [_t('local', '1')], total: 21));
      await _settle(tester);
      await tester.tap(find.byKey(const Key('more-library')));
      await tester.pump();
      final more = server.searches.last.search;
      expect(more.hasSource(), isFalse);
      expect(more.page, 1);
      expect(more.pageSize, 20);
      server.reply(
        SearchResult(tracks: [_t('local', '2')], total: 21, page: 1),
      );
      await _settle(tester);
      expect(find.byKey(const Key('more-library')), findsNothing);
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
      await _settle(tester);
      expect(server.searches.map((c) => c.search.query), ['a']);
      await tester.pump(const Duration(milliseconds: 300));
      expect(server.searches.map((c) => c.search.query), ['a', 'abc']);
      server.reply(SearchResult());
      await tester.pump();
    });

    testWidgets('a source change during the first search reruns it', (
      tester,
    ) async {
      final server = await _pump(tester);
      await _type(tester, 'x');
      _host.update(() => _host.sources = 2);
      await tester.pump();
      server.reply(
        SearchResult(
          groups: [
            _g('spotify', [_t('spotify', 's')]),
          ],
        ),
      );
      await _settle(tester);
      expect(server.searches, hasLength(2));
      server.reply(
        SearchResult(
          groups: [
            _g('library', [_t('local', '1')]),
          ],
        ),
      );
      await _settle(tester);
      expect(find.text('spotify s'), findsNothing);
      expect(find.text('local 1'), findsOneWidget);
    });

    testWidgets('a source change while offline reruns once live', (
      tester,
    ) async {
      final server = await _pump(tester);
      await _type(tester, 'x');
      server.reply(
        SearchResult(
          groups: [
            _g('library', [_t('local', '1')]),
          ],
        ),
      );
      await _settle(tester);
      _host.update(() {
        _host.sources = 2;
        _host.live = false;
      });
      await tester.pump();
      expect(server.searches, hasLength(1));
      _host.update(() => _host.live = true);
      await tester.pump();
      expect(server.searches, hasLength(2));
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
      await _settle(tester);
      await tester.tap(find.byKey(const Key('more-library')));
      await tester.pump();
      server.reply(
        SearchResult(
          groups: [
            _g('library', [_t('subsonic:home', 'n2')]),
          ],
        ),
      );
      await _settle(tester);
      expect(find.textContaining('also on Spotify'), findsOneWidget);
    });

    testWidgets('a search lost to a disconnection reruns once live', (
      tester,
    ) async {
      final server = await _pump(tester);
      await _type(tester, 'x');
      server.drop();
      await _settle(tester);
      _host.update(() => _host.live = false);
      await tester.pump();
      expect(server.searches, hasLength(1));
      _host.update(() => _host.live = true);
      await tester.pump();
      expect(server.searches, hasLength(2));
      server.reply(SearchResult());
      await tester.pump();
    });

    testWidgets(
      'a find from the queue searches, and again for the same query',
      (tester) async {
        final finder = LibraryFinder();
        addTearDown(finder.dispose);
        final server = await _pump(tester, finder: finder);
        finder.find('Blur Song 2');
        await tester.pump();
        expect(server.searches.single.search.query, 'Blur Song 2');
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
        expect(server.searches, hasLength(2));
        server.reply(SearchResult());
      },
    );

    testWidgets('renders in the minimal skin too', (tester) async {
      final server = await _pump(tester, skin: 'minimal');
      server.browse(
        BrowseResult(
          nodes: [
            _artist('1', 'Abba', added: DateTime.now().millisecondsSinceEpoch),
          ],
        ),
      );
      await _settle(tester);
      expect(find.text('Abba'), findsOneWidget);
      expect(find.textContaining('NEW'), findsOneWidget);
    });
  });

  group('review fixes', () {
    testWidgets('collapsing the open artist clears it, and Back collapses', (
      tester,
    ) async {
      final server = await _tree(tester, [
        _artist('1', 'Abba'),
        _artist('2', 'Blur'),
      ]);
      await _open(tester, server, 'Abba', BrowseResult());
      expect(_host.location.artistId, '1');
      await tester.tap(find.text('Abba'));
      await _settle(tester);
      expect(_host.location.artistId, isNull);
      expect(_host.navigations.last.$2, isTrue);

      await _open(
        tester,
        server,
        'Blur',
        BrowseResult(nodes: [_album('5', 'Parklife')]),
      );
      expect(find.text('Parklife'), findsOneWidget);
      _host.update(() => _host.location = const LibraryLocation(music: true));
      await _settle(tester);
      expect(find.text('Parklife'), findsNothing);
      expect(server.pendingBrowses, 0);
    });

    testWidgets('reselecting the active filter keeps the search', (
      tester,
    ) async {
      final server = await _pump(tester);
      await tester.enterText(find.byKey(const Key('search')), 'blu');
      await _pick(tester, 'filter-all');
      expect(server.searches.single.search.query, 'blu');
      server.reply(SearchResult());
      await tester.pump();
    });

    testWidgets('a hidden tab waits to search and browse until shown', (
      tester,
    ) async {
      final server = await _pump(
        tester,
        active: false,
        location: const LibraryLocation(music: true, query: 'blur'),
      );
      expect(server.searches, isEmpty);
      expect(server.browses, isEmpty);
      _host.update(() => _host.active = true);
      await _settle(tester);
      expect(server.searches.single.search.query, 'blur');
      server.reply(SearchResult());
      await tester.pump();
    });

    testWidgets('a requested catalogue track reloads the tree', (tester) async {
      final server = await _tree(tester, [_artist('1', 'Abba')]);
      await _type(tester, 'x');
      server.reply(
        SearchResult(
          groups: [
            _g('spotify', [_t('spotify', 's1')]),
          ],
        ),
      );
      await _settle(tester);
      await tester.tap(find.text('Request'));
      await _settle(tester);
      expect(server.sent.last.hasRequest(), isTrue);
      await tester.tap(find.byKey(const Key('search-clear')));
      await tester.pump(const Duration(milliseconds: 300));
      await _settle(tester);
      expect(server.browses, hasLength(2));
      await tester.pump(const Duration(seconds: 3));
    });

    testWidgets('a dedication over 280 code points cannot be sent', (
      tester,
    ) async {
      final server = await _pump(tester);
      await _type(tester, 'x');
      server.reply(
        SearchResult(
          groups: [
            _g('library', [_t('local', '1')]),
          ],
        ),
      );
      await _settle(tester);
      await tester.longPress(find.text('local 1'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('library-action-request')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('request-dedication')),
        '🇬🇧' * 141,
      );
      await tester.pump();
      final confirm = find.byKey(const Key('request-confirm'));
      expect(tester.widget<FilledButton>(confirm).onPressed, isNull);
      expect(find.text('Too long'), findsOneWidget);
    });
  });

  testWidgets(
    'a history artist keeps its place when the root page lands later',
    (tester) async {
      final server = await _pump(
        tester,
        location: const LibraryLocation(
          music: true,
          artistId: '500',
          artistName: 'Muse',
        ),
      );
      await _settle(tester);
      final seek = server.browses.indexWhere((c) => c.browse.seek.isNotEmpty);
      server._browses
          .removeAt(seek)
          .complete(
            Result(
              browse: BrowseResult(
                nodes: [
                  _artist('500', 'Muse'),
                  for (var i = 501; i < 520; i++) _artist('$i', 'N$i'),
                ],
                offset: 500,
                matched: true,
                more: true,
              ),
            ),
          );
      server.browse(
        BrowseResult(
          nodes: [for (var i = 0; i < 100; i++) _artist('$i', 'A$i')],
          more: true,
        ),
      );
      await _settle(tester);
      await tester.pump();
      expect(find.text('Muse'), findsOneWidget);
      expect(find.text('A0'), findsNothing);
    },
  );

  group('row fit', () {
    setUpAll(() async {
      final font = File('assets/fonts/Figtree-Variable.ttf').readAsBytesSync();
      await (FontLoader(
        'Figtree',
      )..addFont(Future.value(ByteData.sublistView(font)))).load();
    });

    Future<void> pumpRow(
      WidgetTester tester, {
      required String skin,
      required double width,
      required double scale,
      String source = 'spotify',
      bool banned = true,
      bool spaced = false,
    }) async {
      tester.view.physicalSize = Size(width, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final t = _t(source, 's1', added: DateTime.now().millisecondsSinceEpoch)
        ..rating = 3
        ..link = source == 'spotify' ? 'https://open.spotify.com/track/s1' : '';
      await pumpSkinned(
        tester,
        MediaQuery.withClampedTextScaling(
          minScaleFactor: scale,
          maxScaleFactor: scale,
          child: Builder(
            builder: (context) => MediaQuery(
              data: MediaQueryData(
                size: MediaQuery.sizeOf(context),
                textScaler: MediaQuery.textScalerOf(context),
                letterSpacingOverride: spaced ? 4 : null,
                wordSpacingOverride: spaced ? 6 : null,
              ),
              child: SizedBox(
                height: MediaQuery.textScalerOf(context)
                    .scale(context.skin.libraryRowExtent),
                child: context.skin.libraryRow(
                  context,
                  LibraryRowData(
                    kind: LibraryRowKind.track,
                    title: 'A rather long track title that goes on',
                    subtitle: '3m',
                    depth: 2,
                    track: t,
                    queued: 'Requested',
                    isNew: true,
                    banned: banned ? 'Banned until Mon 8:00 AM' : null,
                    requestable: true,
                    onRequest: () {},
                    sourceBadge: SourceBadge(t),
                    menu: true,
                  ),
                ),
              ),
            ),
          ),
        ),
        skin: skin,
      );
      await tester.pump();
    }

    Finder folded() => find.byWidgetPredicate(
      (w) => w is RichText && w.text.toPlainText().contains(' · '),
    );

    for (final skin in ['neo-gel', 'minimal']) {
      for (final scale in [1.3, 2.0]) {
        for (final width in [360.0, 480.0, 490.0, 550.0, 640.0, 800.0]) {
          for (final source in ['spotify', 'local']) {
            testWidgets(
              'a deep $skin $source row fits ${width}px at ${scale}x with every badge',
              (tester) async {
                await pumpRow(
                  tester,
                  skin: skin,
                  width: width,
                  scale: scale,
                  source: source,
                );
                expect(tester.takeException(), isNull);
                expect(
                  find.textContaining(
                    RegExp('requested', caseSensitive: false),
                    findRichText: true,
                  ),
                  findsOneWidget,
                );
              },
            );
          }
        }
      }
    }

    testWidgets('neo-gel keeps status pills when a wide row has room', (
      tester,
    ) async {
      await pumpRow(
        tester,
        skin: 'neo-gel',
        width: 800,
        scale: 1,
        banned: false,
      );
      expect(tester.takeException(), isNull);
      expect(find.text('Requested'), findsOneWidget);
      expect(folded(), findsNothing);
      expect(find.widgetWithText(FilledButton, 'Request'), findsOneWidget);
    });

    testWidgets('neo-gel folds statuses into the subtitle when pills crowd', (
      tester,
    ) async {
      await pumpRow(tester, skin: 'neo-gel', width: 550, scale: 1.3);
      expect(tester.takeException(), isNull);
      expect(folded(), findsOneWidget);
      expect(find.widgetWithText(FilledButton, 'Request'), findsOneWidget);
    });

    testWidgets('neo-gel folds statuses under accessibility text spacing', (
      tester,
    ) async {
      await pumpRow(
        tester,
        skin: 'neo-gel',
        width: 800,
        scale: 1,
        spaced: true,
      );
      expect(tester.takeException(), isNull);
      expect(folded(), findsOneWidget);
    });

    testWidgets('neo-gel uses the icon Request button for huge text', (
      tester,
    ) async {
      await pumpRow(tester, skin: 'neo-gel', width: 490, scale: 3);
      expect(tester.takeException(), isNull);
      expect(folded(), findsOneWidget);
      expect(find.widgetWithText(FilledButton, 'Request'), findsNothing);
      expect(find.byTooltip('Request'), findsOneWidget);
    });
  });

  testWidgets('a compact artist row without a subtitle has no stray dot', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await pumpSkinned(
      tester,
      Builder(
        builder: (context) => SizedBox(
          height: 52,
          child: context.skin.libraryRow(
            context,
            const LibraryRowData(
              kind: LibraryRowKind.artist,
              title: 'Abba',
              isNew: true,
            ),
          ),
        ),
      ),
    );
    expect(find.text('New'), findsOneWidget);
  });

  testWidgets('neo-gel pills paint the label their contrast pair models', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(600, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await pumpSkinned(
      tester,
      Builder(
        builder: (context) => SizedBox(
          height: 52,
          child: context.skin.libraryRow(
            context,
            const LibraryRowData(
              kind: LibraryRowKind.artist,
              title: 'Abba',
              isNew: true,
              banned: 'Banned',
            ),
          ),
        ),
      ),
    );
    final t = tester.element(find.text('New')).tokens;
    Color? ink(String label) =>
        tester.widget<Text>(find.text(label)).style?.color;
    expect(ink('New'), pillLabel(Tk.accent).color(t));
    expect(ink('Banned'), pillLabel(Tk.danger).color(t));
    expect(ink('New'), isNot(t.color(Tk.accent)));
  });

  testWidgets('neo-gel tree rows sit flat, tinted only when selected', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(600, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await pumpSkinned(
      tester,
      Builder(
        builder: (context) => Column(
          children: [
            for (final (kind, selected) in [
              (LibraryRowKind.artist, null),
              (LibraryRowKind.album, null),
              (LibraryRowKind.track, false),
              (LibraryRowKind.track, true),
            ])
              SizedBox(
                height: 52,
                child: context.skin.libraryRow(
                  context,
                  LibraryRowData(
                    kind: kind,
                    title: '$kind $selected',
                    selected: selected,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
    expect(find.byType(GlassPanel), findsNothing);
    Color? fill(String title) =>
        (tester
                    .widget<DecoratedBox>(
                      find
                          .ancestor(
                            of: find.text(title),
                            matching: find.byType(DecoratedBox),
                          )
                          .first,
                    )
                    .decoration
                as BoxDecoration)
            .color;
    expect(fill('${LibraryRowKind.artist} null'), isNull);
    expect(fill('${LibraryRowKind.track} false'), isNull);
    expect(fill('${LibraryRowKind.track} true'), isNotNull);
  });

  group('ratings', () {
    testWidgets('rating filters apply to the tree and the search', (
      tester,
    ) async {
      final server = await _tree(tester, [_artist('1', 'Abba')]);
      await _pick(tester, 'filter-2');
      expect(_host.navigations.last.$1.filter, LibraryFilter.two);
      expect(
        server.browses.last.browse.filter,
        SearchFilter.SEARCH_FILTER_TWO_STARS,
      );
      expect(server.browses.last.browse.hasRatedBy(), isFalse);
      server.browse(BrowseResult());
      await _settle(tester);
      expect(
        find.text("You haven't rated any tracks like that"),
        findsOneWidget,
      );
      await _type(tester, 'x');
      expect(
        server.searches.last.search.filter,
        SearchFilter.SEARCH_FILTER_TWO_STARS,
      );
    });

    testWidgets("another listener's public ratings", (tester) async {
      final server = await _pump(
        tester,
        raters: [ActorData(userId: 'u2', name: 'Ben')],
      );
      server.browse(BrowseResult(nodes: [_artist('1', 'Abba')]));
      await _settle(tester);
      await _pick(tester, 'rated-by-u2');
      final loc = _host.navigations.last.$1;
      expect((loc.filter, loc.ratedBy), (LibraryFilter.rated, 'u2'));
      expect(loc.toQuery()['by'], 'u2');
      expect(server.browses.last.browse.ratedBy, 'u2');
      expect(find.textContaining("Ben's ratings"), findsOneWidget);

      await _type(tester, 'x');
      expect(server.searches.last.search.ratedBy, 'u2');
      server.reply(
        SearchResult(
          groups: [
            _g('library', [_t('local', '1', added: 5)..rating = 2]),
          ],
        ),
      );
      await _settle(tester);
      final theirs = tester.widget<StarRater>(
        find.byKey(const Key('row-stars')),
      );
      expect((theirs.value, theirs.label), (2, 'Their rating'));

      await _pick(tester, 'rated-by-me');
      expect(
        find.byKey(const Key('row-stars')),
        findsNothing,
        reason: "Ben's results are not shown as mine",
      );

      await _pick(tester, 'filter-all');
      expect(_host.navigations.last.$1.ratedBy, isEmpty);
      expect(server.searches.last.search.hasRatedBy(), isFalse);
    });

    testWidgets('rates a track from its menu and shows the stars', (
      tester,
    ) async {
      final server = await _pump(tester, canRate: true);
      server.answer = (c) => Result(rate: RateResult(tracks: 1));
      await _type(tester, 'x');
      server.reply(
        SearchResult(
          groups: [
            _g('library', [_t('local', '1', added: 5), _t('spotify', 's1')]),
          ],
        ),
      );
      await _settle(tester);
      await tester.longPress(find.text('spotify s1'));
      await _frames(tester);
      expect(
        find.byKey(const Key('library-action-rate')),
        findsNothing,
        reason: 'not in the library',
      );
      await tester.tapAt(Offset.zero);
      await _frames(tester);

      await tester.longPress(find.text('local 1'));
      await _frames(tester);
      await tester.tap(find.byKey(const Key('library-action-rate')));
      await _frames(tester);
      await tester.tap(find.byKey(const Key('rate-2')));
      await _frames(tester);
      final rate = server.sent.last.rate;
      expect(
        (rate.stars, rate.track.id, rate.hasNowPlaying()),
        (2, '1', false),
      );
      final mine = tester.widget<StarRater>(find.byKey(const Key('row-stars')));
      expect((mine.value, mine.label), (2, 'Your rating'));
      expect(server.searches, hasLength(1), reason: 'updated in place');
      final browses = server.browses.length;
      await _type(tester, '');
      await _frames(tester);
      expect(
        server.browses.length,
        browses + 1,
        reason: 'the tree may hold the old rating',
      );
    });

    testWidgets('rating an album cascades, reloads and reports the playing '
        'rating', (tester) async {
      final playing = QueueEntry(id: 'np', track: _t('local', '9', added: 5));
      final server = await _pump(
        tester,
        room: _room(nowPlaying: playing),
        canRate: true,
      );
      server.browse(BrowseResult(nodes: [_artist('1', 'Abba')]));
      await _settle(tester);
      await _open(
        tester,
        server,
        'Abba',
        BrowseResult(nodes: [_album('7', 'Gold')]),
      );
      final browses = server.browses.length;
      server.answer = (c) =>
          Result(rate: RateResult(tracks: 12, nowPlayingRating: 3));
      await tester.longPress(find.text('Gold'));
      await _frames(tester);
      await tester.tap(find.byKey(const Key('library-action-rate')));
      await _frames(tester);
      expect(find.text('Applies to every track on the album.'), findsOneWidget);
      await tester.tap(find.byKey(const Key('rate-3')));
      await _frames(tester);
      final rate = server.sent.lastWhere((c) => c.hasRate()).rate;
      expect(
        rate.node,
        BrowseNode(kind: BrowseKind.BROWSE_KIND_ALBUM, id: '7'),
      );
      expect(rate.nowPlaying, playing.track.ref);
      expect(_host.rated, [('np', 3)]);
      expect(server.browses.length, greaterThan(browses), reason: 'reloaded');
    });

    testWidgets('the unknown artist cannot be rated', (tester) async {
      final server = await _pump(tester, canRate: true);
      server.browse(BrowseResult(nodes: [_artist('', 'Unknown artist')]));
      await _settle(tester);
      await tester.longPress(find.text('Unknown artist'));
      await _frames(tester);
      expect(find.byKey(const Key('library-action-rate')), findsNothing);
    });

    testWidgets('without rating there is no Rate action', (tester) async {
      final server = await _pump(tester);
      await _type(tester, 'x');
      server.reply(
        SearchResult(
          groups: [
            _g('library', [_t('local', '1', added: 5)]),
          ],
        ),
      );
      await _settle(tester);
      await tester.longPress(find.text('local 1'));
      await _frames(tester);
      expect(find.byKey(const Key('library-action-rate')), findsNothing);
    });

    testWidgets('a listener who stops sharing is dropped from the filter', (
      tester,
    ) async {
      final server = await _pump(
        tester,
        raters: [ActorData(userId: 'u2', name: 'Ben')],
        location: const LibraryLocation(
          music: true,
          filter: LibraryFilter.rated,
          ratedBy: 'u2',
        ),
      );
      expect(server.browses.single.browse.ratedBy, 'u2');
      _host.update(() => _host.raters = null);
      await _frames(tester);
      expect(_host.navigations, isEmpty, reason: 'members not known yet');
      expect(find.textContaining("Someone's ratings"), findsOneWidget);
      _host.update(() => _host.raters = const []);
      await _frames(tester);
      final (loc, replace) = _host.navigations.single;
      expect(
        (loc.filter, loc.ratedBy, replace),
        (LibraryFilter.rated, '', true),
      );
      expect(server.browses.last.browse.hasRatedBy(), isFalse);
    });

    testWidgets('rating elsewhere refreshes the tree and the search', (
      tester,
    ) async {
      final server = await _pump(tester, canRate: true);
      server.browse(BrowseResult(nodes: [_artist('1', 'Abba')]));
      await _settle(tester);
      final before = server.browses.length;
      _host.update(() => _host.ratingsGen++);
      await _frames(tester);
      expect(server.browses.length, before + 1);

      await _type(tester, 'x');
      server.reply(
        SearchResult(
          groups: [
            _g('library', [_t('local', '1')]),
          ],
        ),
      );
      await _settle(tester);
      _host.update(() => _host.ratingsGen++);
      await _frames(tester);
      expect(server.searches, hasLength(2));
    });
  });

  group('tags', () {
    const owner = LibraryPermissions(request: true, tags: true);

    Result tagged(Command c) => c.hasListTags()
        ? Result(
            listTags: ListTagsResult(
              tags: [
                LibraryTag(name: 'christmas', seasonal: true, tracks: 3),
                LibraryTag(name: 'party', tracks: 5),
              ],
            ),
          )
        : c.hasTagSummary()
        ? Result(
            tagSummary: TagSummaryResult(
              tracks: 2,
              tags: [TagCount(name: 'party', tracks: 1)],
            ),
          )
        : c.hasApplyTags()
        ? Result(applyTags: ApplyTagsResult(tracks: 2))
        : Result();

    Future<_Server> tagged_(
      WidgetTester tester, {
      LibraryPermissions permissions = owner,
      LibraryLocation location = const LibraryLocation(music: true),
    }) async {
      final server = _Server()..answer = tagged;
      await pumpSkinned(
        tester,
        _Host(
          key: _key,
          server: server,
          room: _room(),
          permissions: permissions,
          location: location,
        ),
      );
      await _settle(tester);
      return server;
    }

    testWidgets('the sheet filters the listing by a tag', (tester) async {
      final server = await tagged_(tester);
      expect(server.sent.where((c) => c.hasListTags()), hasLength(1));
      expect(find.byKey(const Key('tag-christmas')), findsNothing);
      expect(server.browses.single.browse.hasTag(), isFalse);

      await _openFilters(tester);
      expect(find.byKey(const Key('tag-christmas')), findsOneWidget);
      await tester.tap(find.byKey(const Key('tag-party')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('filter-2')));
      await tester.pump();
      _host.update(() => _host.location = _host.location.copyWith(tag: ''));
      await _frames(tester);
      ChoiceChip chip(String key) => tester.widget(find.byKey(Key(key)));
      expect(chip('tag-party').selected, isFalse);
      expect(chip('filter-2').selected, isTrue);
      await tester.tap(find.byKey(const Key('tag-party')));
      await _closeFilters(tester);
      expect(_host.location.listing.filter, LibraryFilter.two);
      expect(_host.location.tag, 'party');
      expect(server.browses.last.browse.tag, 'party');

      await _type(tester, 'abba');
      expect(server.searches.last.search.tag, 'party');

      await _pick(tester, 'tag-party');
      expect(_host.location.tag, '');
      expect(_host.location.filter, LibraryFilter.two);
    });

    testWidgets('active filters show as chips that remove them', (
      tester,
    ) async {
      tester.view
        ..physicalSize = const Size(390, 844)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tagged_(tester);
      final filter = find.byKey(const Key('active-filter'));
      final tag = find.byKey(const Key('active-tag'));
      expect(filter, findsNothing);
      expect(tag, findsNothing);

      _host.update(
        () => _host
          ..raters = [ActorData(userId: 'u2', name: 'Ben')]
          ..location = LibraryLocation.fromQuery(const {
            'tab': 'music',
            'f': '2',
            'by': 'u2',
            't': 'party',
          }),
      );
      await _frames(tester);
      expect(find.bySemanticsLabel(RegExp('Rated 2 stars')), findsOneWidget);
      expect(find.textContaining("Ben's ratings"), findsOneWidget);

      Finder remove(Finder chip) =>
          find.descendant(of: chip, matching: find.byIcon(Icons.clear));
      await tester.tap(remove(filter));
      await _frames(tester);
      expect(filter, findsNothing);
      expect(_host.location.toQuery(), {'tab': 'music', 't': 'party'});
      await tester.tap(remove(tag));
      await _frames(tester);
      expect(tag, findsNothing);
      expect(_host.location.toQuery(), {'tab': 'music'});
    });

    testWidgets('a narrow phone keeps room to read the search', (tester) async {
      tester.view
        ..physicalSize = const Size(360, 780)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tagged_(tester);
      await _type(tester, 'fleetwood');
      expect(tester.getSize(find.byType(EditableText)).width, greaterThan(85));
    });

    testWidgets('a tag that no longer exists drops from the listing', (
      tester,
    ) async {
      await tagged_(
        tester,
        location: const LibraryLocation(music: true, tag: 'gone'),
      );
      await _settle(tester);
      expect(_host.location.tag, '');
      expect(_host.navigations.last.$2, isFalse);
    });

    testWidgets('rows show their tags', (tester) async {
      final server = await tagged_(tester);
      await _type(tester, 'abba');
      server.reply(
        SearchResult(
          groups: [
            _g('local', [
              _t('local', '1', added: 1)..tags.addAll(['party', 'disco']),
            ]),
          ],
        ),
      );
      await _settle(tester);
      expect(find.text('party'), findsWidgets);
      expect(find.text('disco'), findsOneWidget);
    });

    testWidgets('owners tag a selection through the tri-state sheet', (
      tester,
    ) async {
      final server = await tagged_(tester);
      await _type(tester, 'abba');
      server.reply(
        SearchResult(
          groups: [
            _g('local', [
              _t('local', '1', added: 1),
              _t('local', '2', added: 1),
            ]),
          ],
        ),
      );
      await _settle(tester);

      await tester.tap(find.byKey(const Key('library-select')));
      await tester.pump();
      expect(find.byKey(const Key('selection-bar')), findsOneWidget);
      await tester.tap(find.text('local 1'));
      await tester.tap(find.text('local 2'));
      await tester.pump();
      expect(find.text('2 tracks selected'), findsOneWidget);
      expect(server.sent.where((c) => c.hasRequest()), isEmpty);

      await tester.tap(find.byKey(const Key('selection-tags')));
      await tester.pumpAndSettle();
      final summary = server.sent.lastWhere((c) => c.hasTagSummary());
      expect(summary.tagSummary.targets.map((t) => t.track.id), ['1', '2']);
      expect(find.byTooltip('Some tracks have party'), findsOneWidget);

      await tester.tap(find.byKey(const Key('tag-toggle-party')));
      await tester.tap(find.byKey(const Key('tag-toggle-christmas')));
      await tester.enterText(find.byKey(const Key('tag-new')), 'Road Trip!');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();
      await tester.enterText(find.byKey(const Key('tag-new')), 'Summer');
      await tester.tap(find.byKey(const Key('tag-apply')));
      await tester.pumpAndSettle();

      final apply = server.sent.lastWhere((c) => c.hasApplyTags()).applyTags;
      expect(apply.add, ['christmas', 'party', 'road-trip', 'summer']);
      expect(apply.remove, isEmpty);
      expect(apply.targets, hasLength(2));
      expect(find.text('0 tracks selected'), findsNothing);
      expect(find.text('Tap tracks to select them'), findsOneWidget);
    });

    testWidgets('the row menu tags an album', (tester) async {
      final server = _Server()..answer = tagged;
      await pumpSkinned(
        tester,
        _Host(key: _key, server: server, room: _room(), permissions: owner),
      );
      await _settle(tester);
      server.browse(BrowseResult(nodes: [_artist('1', 'Abba')]));
      await _settle(tester);
      await _open(
        tester,
        server,
        'Abba',
        BrowseResult(nodes: [_album('7', 'Gold')]),
      );
      await tester.longPress(find.text('Gold'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('library-action-tags')));
      await tester.pumpAndSettle();
      final summary = server.sent.lastWhere((c) => c.hasTagSummary());
      expect(summary.tagSummary.targets.single.node.id, '7');
    });

    testWidgets('the sheet explains a refused summary', (tester) async {
      final server = await tagged_(tester);
      server.answer = (c) => c.hasTagSummary()
          ? throw CommandError(
              Error(
                code: ErrorCode.ERROR_CODE_INVALID,
                detail: 'more than 5000 tracks',
              ),
            )
          : tagged(c);
      await _type(tester, 'abba');
      server.reply(
        SearchResult(
          groups: [
            _g('local', [_t('local', '1', added: 1)]),
          ],
        ),
      );
      await _settle(tester);
      await tester.longPress(find.text('local 1'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('library-action-tags')));
      await tester.pumpAndSettle();
      expect(find.text('more than 5000 tracks'), findsOneWidget);
    });

    testWidgets('long tags fit a phone row', (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final server = await tagged_(tester);
      await _type(tester, 'abba');
      server.reply(
        SearchResult(
          groups: [
            _g('local', [
              _t('local', '1', added: 1)
                ..tags.addAll([for (var i = 0; i < 5; i++) '$i${'x' * 39}']),
            ]),
          ],
        ),
      );
      await _settle(tester);
      expect(find.text('+2'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('listeners neither select nor tag', (tester) async {
      final server = await tagged_(
        tester,
        permissions: const LibraryPermissions(request: true),
      );
      expect(find.byKey(const Key('library-select')), findsNothing);
      await _type(tester, 'abba');
      server.reply(
        SearchResult(
          groups: [
            _g('local', [_t('local', '1', added: 1)]),
          ],
        ),
      );
      await _settle(tester);
      await tester.longPress(find.text('local 1'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('library-action-tags')), findsNothing);
      expect(find.byKey(const Key('library-action-select')), findsNothing);
    });

    testWidgets('a tags change refetches the tags, listing and search', (
      tester,
    ) async {
      final server = await tagged_(tester);
      final browses = server.browses.length;
      await _type(tester, 'abba');
      server.reply(SearchResult());
      await _settle(tester);
      _host.update(() => _host.tagsGen++);
      await _settle(tester);
      expect(server.sent.where((c) => c.hasListTags()), hasLength(2));
      expect(server.searches, hasLength(2));
      await tester.tap(find.byKey(const Key('search-clear')));
      await _settle(tester);
      expect(server.browses.length, browses + 1);
    });
  });
}
