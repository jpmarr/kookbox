import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:kookbox_client/domain/library_location.dart';
import 'package:kookbox_client/domain/poll.dart';
import 'package:kookbox_client/domain/roster.dart';
import 'package:kookbox_client/features/room/member_sheet.dart';
import 'package:kookbox_client/features/room/queue_menu.dart';
import 'package:kookbox_client/features/room/charts/charts_panel.dart';
import 'package:kookbox_client/fx/fx_cue.dart';
import 'package:kookbox_client/fx/fx_host.dart';
import 'package:kookbox_client/motion/fx_level.dart';
import 'package:kookbox_client/net/room_connection.dart';
import 'package:kookbox_client/protocol/protocol.dart';
import 'package:kookbox_client/state/api.dart';
import 'package:kookbox_client/ui/source_badge.dart';
import 'package:material_ui/material_ui.dart';

import '../support/skinned.dart';

final _charts = [
  ChartInfo(
    id: 'top-requesters',
    name: 'All Time Highest Requesters',
    entity: ChartEntity.CHART_ENTITY_USER,
    drillTo: [userRequestsChart],
  ),
  ChartInfo(
    id: userRequestsChart,
    name: "{0}'s Requests",
    entity: ChartEntity.CHART_ENTITY_TRACK,
    parent: ChartEntity.CHART_ENTITY_USER,
    drillTo: [requestersChart],
  ),
  ChartInfo(
    id: narkyChart,
    name: 'Narky Chart',
    entity: ChartEntity.CHART_ENTITY_USER,
    drillTo: [userRequestsChart],
  ),
];

ChartEntry _user(int rank, String id, String name, [String caption = '']) =>
    ChartEntry(
      rank: rank,
      id: id,
      name: name,
      caption: caption.isEmpty ? '$rank requests' : caption,
    );

GetChartResult _chart(String id, String title, List<ChartEntry> entries) =>
    GetChartResult(
      chart: _charts.firstWhere((c) => c.id == id),
      title: title,
      entries: entries,
    );

class _Server {
  final sent = <Command>[];
  final pending = <(GetChart, Completer<Result>)>[];
  Object? listError;

  Future<Result> send(Command c) {
    sent.add(c);
    if (c.hasListCharts()) {
      final e = listError;
      if (e != null) return Future.error(e);
      return Future.value(
        Result(listCharts: ListChartsResult(charts: _charts)),
      );
    }
    if (c.hasGetChart()) {
      final done = Completer<Result>();
      pending.add((c.getChart, done));
      return done.future;
    }
    return Future.value(Result());
  }

  void reply(GetChartResult r) =>
      pending.removeAt(0).$2.complete(Result(getChart: r));

  void fail(Object e) => pending.removeAt(0).$2.completeError(e);
}

class _Host extends StatefulWidget {
  const _Host({required this.server, required this.location, this.live = true});

  final _Server server;
  final LibraryLocation location;
  final bool live;

  @override
  State<_Host> createState() => _HostState();
}

class _HostState extends State<_Host> {
  late var location = widget.location;
  var active = true;
  late var live = widget.live;
  final history = <int>[];
  final navigations = <(LibraryLocation, bool)>[];
  final found = <String>[];

  void update(VoidCallback f) => setState(f);

  @override
  Widget build(BuildContext context) => ChartsPanel(
    roomId: 'main',
    send: widget.server.send,
    location: location,
    active: active,
    live: live,
    canRequest: true,
    onNavigate: (to, {replace = false}) => setState(() {
      navigations.add((to, replace));
      location = to;
    }),
    onHistory: history.add,
    onFind: found.add,
  );
}

_HostState _host(WidgetTester tester) =>
    tester.state<_HostState>(find.byType(_Host));

Future<_Server> _pump(
  WidgetTester tester, {
  LibraryLocation location = const LibraryLocation(charts: true),
  FxLevel fx = FxLevel.off,
  bool reduced = false,
  String skin = 'neo-gel',
}) async {
  final server = _Server();
  await pumpSkinned(
    tester,
    _Host(server: server, location: location),
    skin: skin,
    fx: fx,
    reduced: reduced,
    overrides: [
      roomMembersProvider('main').overrideWith(
        (ref) async => {
          'u1': const RoomMember(
            userId: 'u1',
            name: 'Amy',
            avatar: 'star:pink',
          ),
        },
      ),
    ],
  );
  await tester.pump();
  return server;
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 60; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

ChartEntry _track(int rank, String source, String art) {
  final ref = TrackRef(source: source, id: 't$rank');
  return ChartEntry(
    rank: rank,
    id: 't$rank',
    name: 'Song $rank',
    detail: 'Artist — Album',
    track: ref,
    trackInfo: Track(
      ref: ref,
      title: 'Song $rank',
      artist: 'Artist',
      album: 'Album',
      artUrl: art,
      link: source == 'spotify' ? 'https://open.spotify.com/track/t$rank' : '',
    ),
  );
}

Finder _inRow(int row, Finder f) =>
    find.descendant(of: find.byKey(Key('chart-row-$row')), matching: f);

double _dx(WidgetTester tester, int row) =>
    tester.getTopLeft(find.byKey(Key('chart-row-$row'))).dx;

void main() {
  testWidgets('opens the first top-level chart in place of no chart', (
    tester,
  ) async {
    final server = await _pump(tester);
    await tester.pump();
    final h = _host(tester);
    expect(h.navigations.single.$2, isTrue, reason: 'a replace, not a push');
    expect(h.location.chart, const ChartPlace('top-requesters'));
    expect(server.pending.single.$1.chartId, 'top-requesters');
    server.reply(
      _chart('top-requesters', 'All Time Highest Requesters', [
        _user(1, 'u1', 'Amy', '142 requests'),
        _user(2, 'u2', 'Bob'),
      ]),
    );
    await _settle(tester);
    expect(find.text('All Time Highest Requesters'), findsOneWidget);
    expect(find.text('Amy'), findsOneWidget);
    expect(find.text('142 requests'), findsOneWidget);
  });

  testWidgets('a row drills down; back and forward use the history', (
    tester,
  ) async {
    final server = await _pump(
      tester,
      location: const LibraryLocation(
        charts: true,
        chart: ChartPlace('top-requesters'),
      ),
    );
    server.reply(_chart('top-requesters', 'Top', [_user(1, 'u1', 'Amy')]));
    await _settle(tester);
    await tester.tap(find.text('Amy'));
    await tester.pump();
    final h = _host(tester);
    expect(h.navigations.last, (
      const LibraryLocation(
        charts: true,
        chart: ChartPlace(userRequestsChart, of: 'u1'),
      ),
      false,
    ));
    final q = server.pending.single.$1;
    expect(
      (q.chartId, q.parentId, q.hasParentTrack()),
      (userRequestsChart, 'u1', false),
    );
    server.reply(_chart(userRequestsChart, "Amy's Requests", []));
    await _settle(tester);
    expect(find.text("Amy's Requests"), findsOneWidget);
    expect(find.textContaining('Nothing to chart yet'), findsOneWidget);
    await tester.tap(find.byKey(const Key('charts-back')));
    await tester.tap(find.byKey(const Key('charts-forward')));
    expect(h.history, [-1, 1]);
  });

  testWidgets('the picker lists only top-level charts and pushes the pick', (
    tester,
  ) async {
    final server = await _pump(
      tester,
      location: const LibraryLocation(
        charts: true,
        chart: ChartPlace('top-requesters'),
      ),
    );
    server.reply(_chart('top-requesters', 'Top', [_user(1, 'u1', 'Amy')]));
    await _settle(tester);
    await tester.tap(find.byKey(const Key('chart-picker')));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const Key('chart-pick-$userRequestsChart')),
      findsNothing,
    );
    await tester.tap(find.byKey(const Key('chart-pick-$narkyChart')));
    await tester.pumpAndSettle();
    expect(_host(tester).navigations.last, (
      const LibraryLocation(charts: true, chart: ChartPlace(narkyChart)),
      false,
    ));
  });

  testWidgets('a track parent goes as a ref', (tester) async {
    final server = await _pump(
      tester,
      location: LibraryLocation(
        charts: true,
        chart: requestersOf(TrackRef(source: 'spotify', id: 'sp1')),
      ),
    );
    final q = server.pending.single.$1;
    expect(
      (q.chartId, q.hasParentId(), q.parentTrack.source, q.parentTrack.id),
      (requestersChart, false, 'spotify', 'sp1'),
    );
  });

  testWidgets('a stale reply is dropped', (tester) async {
    final server = await _pump(
      tester,
      location: const LibraryLocation(
        charts: true,
        chart: ChartPlace('top-requesters'),
      ),
    );
    _host(tester).update(
      () => _host(tester).location = const LibraryLocation(
        charts: true,
        chart: ChartPlace(narkyChart),
      ),
    );
    await tester.pump();
    server.reply(_chart('top-requesters', 'Top', [_user(1, 'u1', 'Amy')]));
    await tester.pump();
    expect(find.text('Amy'), findsNothing);
    server.reply(_chart(narkyChart, 'Narky Chart', [_user(1, 'u2', 'Bob')]));
    await _settle(tester);
    expect(find.text('Bob'), findsOneWidget);
  });

  testWidgets('an error offers a retry', (tester) async {
    final server = await _pump(
      tester,
      location: const LibraryLocation(
        charts: true,
        chart: ChartPlace(requestersChart, of: '9'),
      ),
    );
    server.fail(
      CommandError(
        Error(
          code: ErrorCode.ERROR_CODE_INVALID,
          detail: 'unknown chart parent',
        ),
      ),
    );
    await tester.pump();
    expect(find.text('Nobody has requested this here yet.'), findsOneWidget);
    await tester.tap(find.byKey(const Key('charts-retry')));
    await tester.pump();
    expect(server.pending, hasLength(1));
  });

  testWidgets('rows slide in from alternating sides, staggered', (
    tester,
  ) async {
    final server = await _pump(
      tester,
      location: const LibraryLocation(
        charts: true,
        chart: ChartPlace('top-requesters'),
      ),
    );
    server.reply(
      _chart('top-requesters', 'Top', [
        _user(1, 'u1', 'Amy'),
        _user(2, 'u2', 'Bob'),
        _user(3, 'u3', 'Cat'),
      ]),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 40));
    expect(_dx(tester, 0), lessThan(0), reason: 'even rows come from the left');
    expect(_dx(tester, 1), greaterThan(100), reason: 'odd rows from the right');
    final early = _dx(tester, 2);
    await _settle(tester);
    expect(_dx(tester, 0), 0);
    expect(_dx(tester, 1), 0);
    expect(early, lessThan(_dx(tester, 0)), reason: 'the third row lags');
  });

  testWidgets('a refresh of the same chart updates in place', (tester) async {
    final server = await _pump(
      tester,
      location: const LibraryLocation(
        charts: true,
        chart: ChartPlace('top-requesters'),
      ),
    );
    server.reply(_chart('top-requesters', 'Top', [_user(1, 'u1', 'Amy')]));
    await _settle(tester);
    await tester.tap(find.byKey(const Key('charts-refresh')));
    await tester.pump();
    server.reply(
      _chart('top-requesters', 'Top', [_user(1, 'u1', 'Amy', '143 requests')]),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 16));
    expect(find.text('143 requests'), findsOneWidget);
    expect(_dx(tester, 0), 0);
  });

  testWidgets('reconnecting refetches the chart', (tester) async {
    final server = await _pump(
      tester,
      location: const LibraryLocation(
        charts: true,
        chart: ChartPlace('top-requesters'),
      ),
    );
    server.reply(_chart('top-requesters', 'Top', [_user(1, 'u1', 'Amy')]));
    await _settle(tester);
    _host(tester).update(() => _host(tester).live = false);
    await tester.pump();
    _host(tester).update(() => _host(tester).live = true);
    await tester.pump();
    expect(server.pending, hasLength(1));
  });

  testWidgets('the Narky Chart cries once its rows land', (tester) async {
    final server = await _pump(
      tester,
      fx: FxLevel.lite,
      location: const LibraryLocation(
        charts: true,
        chart: ChartPlace(narkyChart),
      ),
    );
    server.reply(
      _chart(narkyChart, 'Narky Chart', [
        _user(
          1,
          'u1',
          'Amy',
          'Amy is shedding, on average, 0.4 tears per second',
        ),
        _user(
          2,
          'u2',
          'Bob',
          'Bob is shedding, on average, 0.1 tears per second',
        ),
      ]),
    );
    await _settle(tester);
    List<FxCue> cues() =>
        tester.state<FxHostState>(find.byType(FxHost)).emitted;
    expect(cues().whereType<Tears>(), hasLength(2));
    expect(find.byKey(const Key('chart-tear')), findsNothing);
    await tester.tap(find.byKey(const Key('charts-refresh')));
    await tester.pump();
    server.reply(_chart(narkyChart, 'Narky Chart', [_user(1, 'u1', 'Amy')]));
    await _settle(tester);
    expect(
      cues().whereType<Tears>(),
      hasLength(2),
      reason: 'no tears on refresh',
    );
  });

  testWidgets('with effects off the Narky numerals hold a still tear', (
    tester,
  ) async {
    final server = await _pump(
      tester,
      location: const LibraryLocation(
        charts: true,
        chart: ChartPlace(narkyChart),
      ),
    );
    server.reply(_chart(narkyChart, 'Narky Chart', [_user(1, 'u1', 'Amy')]));
    await _settle(tester);
    expect(find.byKey(const Key('chart-tear')), findsOneWidget);
  });

  testWidgets('reduced motion fades rows in place', (tester) async {
    final server = await _pump(
      tester,
      reduced: true,
      location: const LibraryLocation(
        charts: true,
        chart: ChartPlace('top-requesters'),
      ),
    );
    server.reply(
      _chart('top-requesters', 'Top', [
        _user(1, 'u1', 'Amy'),
        _user(2, 'u2', 'Bob'),
      ]),
    );
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    expect(_dx(tester, 0), 0);
    expect(_dx(tester, 1), 0);
    final opacity = tester
        .widgetList<Opacity>(
          find.ancestor(
            of: find.byKey(const Key('chart-row-1')),
            matching: find.byType(Opacity),
          ),
        )
        .first
        .opacity;
    expect(opacity, inExclusiveRange(0, 1));
  });

  testWidgets('a track row menu finds it in the library', (tester) async {
    final server = await _pump(
      tester,
      location: const LibraryLocation(
        charts: true,
        chart: ChartPlace(userRequestsChart, of: 'u1'),
      ),
    );
    server.reply(
      _chart(userRequestsChart, "Amy's Requests", [
        ChartEntry(
          rank: 1,
          id: '7',
          name: 'Dreams',
          detail: 'Fleetwood Mac — Rumours',
          caption: '3 requests',
          track: TrackRef(source: 'local', id: '7'),
        ),
      ]),
    );
    await _settle(tester);
    final before = browserMenuSuppressors;
    await tester.longPress(find.text('Dreams'));
    await tester.pumpAndSettle();
    expect(browserMenuSuppressors, before + 1);
    await tester.tap(find.byKey(const Key('chart-menu-find')));
    await tester.pumpAndSettle();
    expect(browserMenuSuppressors, before);
    expect(_host(tester).found, ['Fleetwood Mac Dreams']);
  });

  test('the queue menu and member sheet offer a requests chart', () {
    List<QueueAction> queue({required bool chart}) => queueActions(
      played: false,
      canSkip: false,
      votes: VoteOptions.none,
      chart: chart,
    );
    expect(queue(chart: true), contains(QueueAction.chart));
    expect(queue(chart: false), isNot(contains(QueueAction.chart)));
    const amy = Person(userId: 'u1', name: 'Amy', online: true);
    expect(
      memberActions(amy, canHandoff: false, chart: true),
      contains(MemberAction.chart),
    );
    expect(memberActions(amy, canHandoff: false), isEmpty);
    expect(requestsOf('u1'), const ChartPlace(userRequestsChart, of: 'u1'));
  });

  testWidgets('going back while a drill-down loads keeps the chart shown', (
    tester,
  ) async {
    final server = await _pump(
      tester,
      location: const LibraryLocation(
        charts: true,
        chart: ChartPlace('top-requesters'),
      ),
    );
    server.reply(_chart('top-requesters', 'Top', [_user(1, 'u1', 'Amy')]));
    await _settle(tester);
    await tester.tap(find.text('Amy'));
    await tester.pump();
    _host(tester).update(
      () => _host(tester).location = const LibraryLocation(
        charts: true,
        chart: ChartPlace('top-requesters'),
      ),
    );
    await tester.pump();
    server.reply(_chart(userRequestsChart, "Amy's Requests", []));
    await _settle(tester);
    expect(find.text('Top'), findsOneWidget);
    expect(server.pending, isEmpty);
  });

  testWidgets('nothing loads until the room is live', (tester) async {
    final server = _Server();
    await pumpSkinned(
      tester,
      _Host(
        server: server,
        location: const LibraryLocation(
          charts: true,
          chart: ChartPlace('top-requesters'),
        ),
        live: false,
      ),
      overrides: [
        roomMembersProvider('main').overrideWith((ref) async => const {}),
      ],
    );
    await tester.pump();
    expect(server.sent, isEmpty);
    _host(tester).update(() => _host(tester).live = true);
    await tester.pump();
    expect(server.pending.single.$1.chartId, 'top-requesters');
  });

  for (final skin in ['neo-gel', 'minimal']) {
    testWidgets('$skin: track rows show album art, else a placeholder', (
      tester,
    ) async {
      final server = await _pump(
        tester,
        skin: skin,
        location: const LibraryLocation(
          charts: true,
          chart: ChartPlace(userRequestsChart, of: 'u1'),
        ),
      );
      server.reply(
        _chart(userRequestsChart, "Amy's Requests", [
          _track(1, 'local', 'asset:assets/demo/cover-sunset.png'),
          _track(2, 'local', ''),
          _track(3, 'spotify', 'https://art.invalid/x.jpg'),
        ]),
      );
      await _settle(tester);

      final art = tester.widget<Image>(_inRow(0, find.byType(Image)));
      expect(
        (art.image as ResizeImage).imageProvider,
        const AssetImage('assets/demo/cover-sunset.png'),
      );
      expect(_inRow(1, find.byType(Image)), findsNothing);
      expect(_inRow(1, find.byIcon(Icons.music_note)), findsOneWidget);

      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 200)),
      );
      await tester.pump();
      expect(
        _inRow(2, find.byIcon(Icons.music_note)),
        findsOneWidget,
        reason: 'art still loading or failed shows the placeholder',
      );

      expect(_inRow(0, find.byType(SourceBadge)), findsOneWidget);
      expect(_inRow(2, find.byType(SourceBadge)), findsOneWidget);
    });
  }

  testWidgets('user rows keep their avatars and no source badge', (
    tester,
  ) async {
    final server = await _pump(
      tester,
      location: const LibraryLocation(
        charts: true,
        chart: ChartPlace('top-requesters'),
      ),
    );
    server.reply(_chart('top-requesters', 'Top', [_user(1, 'u1', 'Amy')]));
    await _settle(tester);
    expect(_inRow(0, find.byType(SourceBadge)), findsNothing);
    expect(_inRow(0, find.byType(Image)), findsNothing);
  });
}
