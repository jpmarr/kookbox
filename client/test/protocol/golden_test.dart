import 'dart:io';

import 'package:fixnum/fixnum.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kookbox_client/protocol/protocol.dart';

const goldenDir = '../testdata/protocol';
final bigInt = Int64.parseInt('9007199254740993');
final atMs = Int64.parseInt('1797427200123');

QueueEntry entry(String id, String user, int n) {
  final e = QueueEntry(
    id: id,
    track: Track(
      ref: TrackRef(source: 'local', id: 't-$id'),
      title: 'Jóga 🎵 $id',
      artist: 'Björk',
      album: 'Homogenic',
      durationMs: 305000 + n,
      artUrl: '/art/$id',
    ),
  );
  if (user.isNotEmpty) {
    e
      ..requestedByUserId = user
      ..requestedByAvatar = 'music_note:teal'
      ..dedication = 'für dich'
      ..dedicatedToUserId = 'u-bob'
      ..dedicatedToName = 'Bøb'
      ..dedicatedToAvatar = 'bolt:amber'
      ..locked = true
      ..nonAutoplay = true;
  }
  return e;
}

Envelope command(Command c) => Envelope(protocol: protocolVersion, command: c);

Envelope result(Result r) => Envelope(protocol: protocolVersion, result: r);

Envelope event(Event e) => Envelope(protocol: protocolVersion, event: e);

Event roomEvent(Int64 seq) => Event(roomId: 'room-1', seq: seq, atUnixMs: atMs);

Map<String, Envelope> goldens() => {
  'event_policy_window': event(
    Event(
      roomId: 'room-1',
      atUnixMs: atMs,
      policyWindow: PolicyWindow(
        windows: [
          PermissionWindow(
            permission: 'request_track',
            limited: true,
            limit: 2,
            windowMinutes: 60,
            resetsAtUnixMs: atMs,
            nextChangeAtUnixMs: bigInt,
            retryAtUnixMs: atMs,
          ),
          PermissionWindow(permission: 'skip', allowed: true),
        ],
      ),
    ),
  ),
  'command_join_room_policy_windows': command(
    Command(
      id: 'c6',
      joinRoom: JoinRoom(roomId: 'room-1', policyWindows: true),
    ),
  ),
  'command_set_policy': command(
    Command(
      id: 'c7',
      setPolicy: SetPolicy(
        permission: 'request_track',
        role: 'listener',
        spec: PolicySpec(
          rules: [
            PolicyRule(
              days: [Weekday.WEEKDAY_MONDAY, Weekday.WEEKDAY_FRIDAY],
              fromMinute: 0,
              toMinute: 1050,
              quotaCount: 2,
              quotaWindowMinutes: 60,
            ),
            PolicyRule(deny: true),
          ],
        ),
      ),
    ),
  ),
  'command_set_policy_legacy': command(
    Command(
      id: 'c8',
      setPolicy: SetPolicy(
        permission: 'skip',
        userId: 'u-2',
        legacy: 'Mon-Fri;08:00-17:30;allow,2,60|;;disallow',
      ),
    ),
  ),
  'command_set_room_time_zone': command(
    Command(
      id: 'c9',
      setRoomTimeZone: SetRoomTimeZone(timeZone: 'Europe/London'),
    ),
  ),
  'command_ban_track': command(
    Command(
      id: 'c5',
      ban: Ban(
        target: BanTarget(
          track: TrackRef(source: 'local', id: 't-42'),
        ),
        untilUnixMs: atMs,
      ),
    ),
  ),
  'command_update_room_theme': command(
    Command(
      id: 'c10',
      updateRoomTheme: UpdateRoomTheme(
        skinId: 'neo-gel',
        tokensJson: '{"color.accent":"#FF8800"}',
      ),
    ),
  ),
  'event_theme_changed': event(
    roomEvent(Int64(12))
      ..themeChanged = ThemeChanged(
        theme: ResolvedTheme(
          skinId: 'neo-gel',
          tokens: {
            'bg.artTint': TokenValue(flag: true),
            'brightness': TokenValue(choice: 'dark'),
            'color.accent': TokenValue(color: '#FFFF8800'),
            'gel.gloss': TokenValue(number: 0.75),
          }.entries,
          fx: ['glow', 'snow'],
          activeEventId: 'christmas',
          libraryLimit: LibraryLimit(
            eventName: 'Christmas',
            onlyTags: ['christmas'],
            neverTags: ['loud'],
            librarySearchOnly: true,
          ),
        ),
      ),
  ),
  'event_banned': event(
    roomEvent(Int64(10))
      ..banned = Banned(
        ban: BanInfo(
          target: BanTarget(userId: 'u-2'),
          untilUnixMs: bigInt,
          byUserId: 'u-1',
        ),
      ),
  ),
  'event_my_rating': event(
    Event(roomId: 'room-1', atUnixMs: atMs)
      ..myRating = MyRating(
        entryId: 'e2',
        track: TrackRef(source: 'local', id: 't-42'),
        stars: 2,
      ),
  ),
  'event_progress_changed': event(
    Event(roomId: 'room-1', atUnixMs: atMs)
      ..progressChanged = ProgressChanged(
        entryId: 'e2',
        progress: Progress(
          atStreamPosMs: bigInt,
          elapsedMs: 4294967295,
          running: true,
          atUnixMs: Int64(1797000000000),
        ),
      ),
  ),
  'command_join_room': command(
    Command(
      id: 'c1',
      joinRoom: JoinRoom(roomId: 'room-1', epoch: 'ep-ä', lastSeq: bigInt),
    ),
  ),
  'command_request_track': command(
    Command(
      id: 'c2',
      request: Request(
        dedication: 'für dich 🎵',
        locked: true,
        nonAutoplay: true,
        dedicatedToUserId: 'u-bob',
        track: TrackRef(source: 'local', id: 't-42'),
      ),
    ),
  ),
  'command_clear_dedication': command(
    Command(
      id: 'c9',
      clearDedication: ClearDedication(entryId: 'e-7'),
    ),
  ),
  'command_request_album': command(
    Command(
      id: 'c3',
      request: Request(
        album: AlbumRef(source: 'subsonic', id: 'al-7'),
      ),
    ),
  ),
  'command_search': command(
    Command(
      id: 'c4',
      search: Search(query: 'Björk', page: 2, pageSize: 50),
    ),
  ),
  'command_search_merged': command(
    Command(
      id: 'c5',
      search: Search(
        merged: true,
        filter: SearchFilter.SEARCH_FILTER_RECENTLY_ADDED,
      ),
    ),
  ),
  'result_ok_search_merged': result(
    Result(
      commandId: 'c5',
      search: SearchResult(
        groups: [
          SearchGroup(
            source: 'library',
            label: 'Library',
            status: SearchGroupStatus.SEARCH_GROUP_STATUS_OK,
            tracks: [
              Track(
                ref: TrackRef(source: 'local', id: '1'),
                title: 'Jóga',
                alsoOn: ['Spotify'],
              ),
            ],
          ),
          SearchGroup(
            source: 'spotify',
            label: 'Spotify',
            more: true,
            status: SearchGroupStatus.SEARCH_GROUP_STATUS_UNAVAILABLE,
            detail: 'resting',
          ),
        ],
      ),
    ),
  ),
  'command_rate_track': command(
    Command(
      id: 'c13',
      rate: Rate(
        stars: 2,
        nowPlaying: TrackRef(source: 'local', id: '1'),
        track: TrackRef(source: 'local', id: '1'),
      ),
    ),
  ),
  'command_rate_album': command(
    Command(
      id: 'c14',
      rate: Rate(
        node: BrowseNode(kind: BrowseKind.BROWSE_KIND_ALBUM, id: '7'),
      ),
    ),
  ),
  'result_ok_rate': result(
    Result(commandId: 'c13', rate: RateResult(tracks: 12, nowPlayingRating: 0)),
  ),
  'command_search_rated_by': command(
    Command(
      id: 'c15',
      search: Search(
        merged: true,
        filter: SearchFilter.SEARCH_FILTER_THREE_STARS,
        ratedBy: 'u-ä',
      ),
    ),
  ),
  'command_browse_rated': command(
    Command(
      id: 'c16',
      browse: Browse(filter: SearchFilter.SEARCH_FILTER_RATED, ratedBy: 'u2'),
    ),
  ),
  'command_list_charts': command(Command(id: 'c17', listCharts: ListCharts())),
  'result_ok_list_charts': result(
    Result(
      commandId: 'c17',
      listCharts: ListChartsResult(
        charts: [
          ChartInfo(
            id: 'top-requesters',
            name: 'All Time Highest Requesters',
            entity: ChartEntity.CHART_ENTITY_USER,
            drillTo: ['user-requests'],
          ),
          ChartInfo(
            id: 'user-requests',
            name: "{0}'s Requests",
            entity: ChartEntity.CHART_ENTITY_TRACK,
            parent: ChartEntity.CHART_ENTITY_USER,
          ),
        ],
      ),
    ),
  ),
  'command_get_stats_track': command(
    Command(
      id: 'c19',
      getStats: GetStats(
        track: TrackRef(source: 'spotify', id: 'spotify:track:ä'),
      ),
    ),
  ),
  'command_get_stats_node': command(
    Command(
      id: 'c20',
      getStats: GetStats(
        node: BrowseNode(kind: BrowseKind.BROWSE_KIND_ALBUM, id: '42'),
      ),
    ),
  ),
  'command_get_stats_user': command(
    Command(
      id: 'c21',
      getStats: GetStats(userId: 'u-ä'),
    ),
  ),
  'result_ok_get_stats': result(
    Result(
      commandId: 'c21',
      getStats: GetStatsResult(
        played: 12,
        requested: 300,
        skipped: 4,
        votedOff: 1,
      ),
    ),
  ),
  'result_ok_get_stats_zero': result(
    Result(commandId: 'c19', getStats: GetStatsResult()),
  ),
  'command_get_chart': command(
    Command(
      id: 'c18',
      getChart: GetChart(chartId: 'user-requests', parentId: 'u-ä'),
    ),
  ),
  'result_ok_get_chart': result(
    Result(
      commandId: 'c18',
      getChart: GetChartResult(
        chart: ChartInfo(
          id: 'user-requests',
          name: "{0}'s Requests",
          entity: ChartEntity.CHART_ENTITY_TRACK,
          parent: ChartEntity.CHART_ENTITY_USER,
        ),
        title: "Zoë's Requests",
        parentAvatar: 'mic:indigo',
        entries: [
          ChartEntry(
            rank: 1,
            id: '1',
            name: 'Jóga',
            detail: 'Björk — Homogenic',
            caption: '3 requests',
            value: 3,
            track: TrackRef(source: 'local', id: '1'),
            trackInfo: Track(
              ref: TrackRef(source: 'local', id: '1'),
              title: 'Jóga',
              artist: 'Björk',
              album: 'Homogenic',
              artUrl: '/art/local/7?v=r1',
            ),
          ),
          ChartEntry(
            rank: 1,
            id: '2',
            name: 'Hunter',
            caption: '3 requests',
            value: 3,
            track: TrackRef(source: 'spotify', id: 'spotify:track:x'),
          ),
          ChartEntry(
            rank: 3,
            id: 'u2',
            name: 'Narky',
            avatar: 'pets:pink',
            caption: 'Narky is shedding, on average, 0.005 tears per second',
            value: 0.005,
          ),
        ],
      ),
    ),
  ),
  'result_ok_search_rated': result(
    Result(
      commandId: 'c15',
      search: SearchResult(
        groups: [
          SearchGroup(
            source: 'library',
            label: 'Library',
            status: SearchGroupStatus.SEARCH_GROUP_STATUS_OK,
            tracks: [
              Track(
                ref: TrackRef(source: 'local', id: '1'),
                title: 'Jóga',
                rating: 3,
              ),
              Track(
                ref: TrackRef(source: 'local', id: '2'),
                title: 'Hunter',
              ),
            ],
          ),
        ],
      ),
    ),
  ),
  'result_ok_join_room': result(
    Result(
      commandId: 'c1',
      joinRoom: JoinRoomResult(epoch: 'ep-ä', seq: bigInt, resumed: true),
    ),
  ),
  'result_ok_request': result(
    Result(
      commandId: 'c2',
      request: RequestResult(entryIds: ['e1', 'e2']),
    ),
  ),
  'command_browse_source': command(
    Command(
      id: 'c11',
      browse: Browse(
        source: 'spotify',
        node: BrowseNode(
          kind: BrowseKind.BROWSE_KIND_ALBUM,
          id: '4aawyAB9vmqN3uQ7FjRGTy',
        ),
      ),
    ),
  ),
  'result_ok_search_nodes': result(
    Result(
      commandId: 'c5',
      search: SearchResult(
        groups: [
          SearchGroup(
            source: 'spotify',
            label: 'Spotify',
            status: SearchGroupStatus.SEARCH_GROUP_STATUS_OK,
            nodes: [
              LibraryNode(
                ref: BrowseNode(
                  kind: BrowseKind.BROWSE_KIND_ALBUM,
                  id: '4aawyAB9vmqN3uQ7FjRGTy',
                ),
                title: 'Début',
                year: 1993,
                subtitle: 'Björk',
                artUrl: '/art/spotify/ab',
                link: 'https://open.spotify.com/album/4aawyAB9vmqN3uQ7FjRGTy',
              ),
            ],
          ),
        ],
      ),
    ),
  ),
  'command_browse': command(
    Command(
      id: 'c11',
      browse: Browse(
        node: BrowseNode(kind: BrowseKind.BROWSE_KIND_ARTIST, id: '42'),
        offset: 100,
        limit: 50,
        filter: SearchFilter.SEARCH_FILTER_RECENTLY_ADDED,
      ),
    ),
  ),
  'command_browse_seek': command(
    Command(
      id: 'c12',
      browse: Browse(seek: 'Bjö'),
    ),
  ),
  'result_ok_browse': result(
    Result(
      commandId: 'c11',
      browse: BrowseResult(
        nodes: [
          LibraryNode(
            ref: BrowseNode(kind: BrowseKind.BROWSE_KIND_LOOSE, id: '42'),
            title: 'Other tracks',
            newestAddedUnixMs: bigInt,
          ),
          LibraryNode(
            ref: BrowseNode(kind: BrowseKind.BROWSE_KIND_ALBUM, id: '7'),
            title: 'Début',
            year: 1993,
            album: AlbumRef(source: 'local', id: '7'),
          ),
        ],
        tracks: [
          Track(
            ref: TrackRef(source: 'local', id: '1'),
            title: 'Jóga',
            addedUnixMs: bigInt,
          ),
        ],
        more: true,
        offset: 100,
        matched: true,
      ),
    ),
  ),
  'result_ok_search': result(
    Result(
      commandId: 'c4',
      search: SearchResult(
        tracks: [entry('e1', '', 1).track, entry('e2', '', 2).track],
        total: 1234,
        page: 2,
      ),
    ),
  ),
  'result_error_quota': result(
    Result(
      commandId: 'c2',
      error: Error(
        code: ErrorCode.ERROR_CODE_QUOTA,
        retryAtUnixMs: atMs,
        detail: '3 per hour',
      ),
    ),
  ),
  'result_error_banned_permanent': result(
    Result(
      commandId: 'c2',
      error: Error(code: ErrorCode.ERROR_CODE_BANNED, detail: 'banned'),
    ),
  ),
  'result_error_unavailable': result(
    Result(
      commandId: 'c3',
      error: Error(code: ErrorCode.ERROR_CODE_UNAVAILABLE, source: 'subsonic'),
    ),
  ),
  'event_snapshot': event(
    roomEvent(bigInt)
      ..snapshot = Snapshot(
        epoch: 'ep-ä',
        nowPlaying: entry('e1', 'u-1', 1),
        nowPlayingStartsAtStreamPosMs: Int64(183000),
        nowPlayingMyRating: 0,
        queue: [entry('e2', 'u-2', 2), entry('e3', '', 3)],
      ),
  ),
  'event_snapshot_idle': event(
    roomEvent(Int64(11))
      ..snapshot = Snapshot(
        epoch: 'ep-ä',
        idle: IdleBoundary(
          atStreamPosMs: bigInt,
          ending: TrackEnding(
            entryId: 'e1',
            reason: QueueChangeReason.QUEUE_CHANGE_REASON_TRACK_SKIPPED,
            byUserId: 'u-1',
            byName: 'Amy',
            elapsedMs: 12000,
          ),
          entry: entry('e1', 'u-1', 1),
          progress: Progress(
            atStreamPosMs: Int64(183000),
            elapsedMs: 5000,
            atUnixMs: bigInt,
          ),
        ),
      ),
  ),
  'event_track_changed': event(
    roomEvent(Int64(7))
      ..trackChanged = TrackChanged(
        entry: entry('e2', 'u-2', 2),
        startsAtStreamPosMs: bigInt,
        myRating: 3,
      ),
  ),
  'event_track_changed_filler': event(
    roomEvent(Int64(8))..trackChanged = TrackChanged(entry: entry('e3', '', 3)),
  ),
  'event_queue_changed': event(
    roomEvent(Int64(9))
      ..queueChanged = QueueChanged(
        reason: QueueChangeReason.QUEUE_CHANGE_REASON_TRACK_REQUESTED,
        byUserId: 'u-1',
        ops: [
          QueueOp(insert: QueueInsert(index: 1, entry: entry('e4', 'u-1', 4))),
          QueueOp(remove: QueueRemove(entryId: 'e9')),
          QueueOp(move: QueueMove(entryId: 'e3', toIndex: 2)),
          QueueOp(update: QueueUpdate(entry: entry('e2', 'u-2', 2))),
        ],
      ),
  ),
  'envelope_reload': event(
    Event(reload: Reload(serverProtocol: protocolVersion)),
  ),
  'command_join_room_tags': command(
    Command(
      id: 'c22',
      joinRoom: JoinRoom(roomId: 'main', tags: true),
    ),
  ),
  'command_search_tag': command(
    Command(
      id: 'c23',
      search: Search(merged: true, tag: '80s'),
    ),
  ),
  'command_browse_tag': command(
    Command(
      id: 'c24',
      browse: Browse(tag: 'xmas'),
    ),
  ),
  'result_ok_browse_tagged': result(
    Result(
      commandId: 'c24',
      browse: BrowseResult(
        tracks: [
          Track(
            ref: TrackRef(source: 'local', id: '1'),
            title: 'Jóga',
            tags: ['chill', 'xmas'],
          ),
        ],
      ),
    ),
  ),
  'command_list_tags': command(Command(id: 'c25', listTags: ListTags())),
  'result_ok_list_tags': result(
    Result(
      commandId: 'c25',
      listTags: ListTagsResult(
        tags: [
          LibraryTag(name: '80s', tracks: 212),
          LibraryTag(name: 'xmas', seasonal: true, tracks: 48),
          LibraryTag(name: 'empty'),
        ],
      ),
    ),
  ),
  'command_create_tag': command(
    Command(
      id: 'c26',
      createTag: CreateTag(name: 'xmas', seasonal: true),
    ),
  ),
  'result_ok_create_tag': result(
    Result(commandId: 'c26', createTag: CreateTagResult()),
  ),
  'command_apply_tags': command(
    Command(
      id: 'c27',
      applyTags: ApplyTags(
        targets: [
          TagTarget(
            track: TrackRef(source: 'local', id: '1'),
          ),
          TagTarget(
            node: BrowseNode(kind: BrowseKind.BROWSE_KIND_ALBUM, id: '7'),
          ),
        ],
        add: ['80s', 'party'],
        remove: ['xmas'],
      ),
    ),
  ),
  'result_ok_apply_tags': result(
    Result(commandId: 'c27', applyTags: ApplyTagsResult(tracks: 13)),
  ),
  'command_tag_summary': command(
    Command(
      id: 'c28',
      tagSummary: TagSummary(
        targets: [
          TagTarget(
            node: BrowseNode(kind: BrowseKind.BROWSE_KIND_ARTIST, id: '42'),
          ),
        ],
      ),
    ),
  ),
  'result_ok_tag_summary': result(
    Result(
      commandId: 'c28',
      tagSummary: TagSummaryResult(
        tracks: 2,
        tags: [
          TagCount(name: '80s', tracks: 2),
          TagCount(name: 'xmas', tracks: 1),
        ],
      ),
    ),
  ),
  'command_rename_tag': command(
    Command(
      id: 'c29',
      renameTag: RenameTag(from: 'xmas', to: 'christmas'),
    ),
  ),
  'result_ok_rename_tag': result(
    Result(commandId: 'c29', renameTag: RenameTagResult(merged: true)),
  ),
  'command_delete_tag': command(
    Command(
      id: 'c30',
      deleteTag: DeleteTag(name: 'party'),
    ),
  ),
  'result_ok_delete_tag': result(
    Result(commandId: 'c30', deleteTag: DeleteTagResult()),
  ),
  'command_set_tag_seasonal': command(
    Command(
      id: 'c31',
      setTagSeasonal: SetTagSeasonal(name: 'xmas', seasonal: true),
    ),
  ),
  'result_ok_set_tag_seasonal': result(
    Result(commandId: 'c31', setTagSeasonal: SetTagSeasonalResult()),
  ),
  'command_get_room_tag_filter': command(
    Command(id: 'c32', getRoomTagFilter: GetRoomTagFilter()),
  ),
  'result_ok_get_room_tag_filter': result(
    Result(
      commandId: 'c32',
      getRoomTagFilter: RoomTagFilterResult(
        only: ['kids'],
        never: ['loud'],
        matching: 12,
      ),
    ),
  ),
  'command_set_room_tag_filter': command(
    Command(
      id: 'c33',
      setRoomTagFilter: SetRoomTagFilter(only: ['kids'], never: ['loud']),
    ),
  ),
  'result_ok_set_room_tag_filter': result(
    Result(
      commandId: 'c33',
      setRoomTagFilter: RoomTagFilterResult(only: ['kids'], never: ['loud']),
    ),
  ),
  'event_tags_changed': event(
    Event(roomId: 'room-1', atUnixMs: atMs, tagsChanged: TagsChanged()),
  ),
  'command_get_policies': command(
    Command(
      id: 'c34',
      getPolicies: GetPolicies(previewUserId: 'u-2'),
    ),
  ),
  'result_ok_get_policies': result(
    Result(
      commandId: 'c34',
      getPolicies: GetPoliciesResult(
        policies: [
          ScopedPolicy(
            permission: 'request_track',
            spec: PolicySpec(rules: [PolicyRule()]),
            roomDefault: true,
          ),
          ScopedPolicy(
            permission: 'skip',
            spec: PolicySpec(
              rules: [
                PolicyRule(
                  days: [Weekday.WEEKDAY_SATURDAY],
                  fromMinute: 480,
                  toMinute: 1050,
                  quotaCount: 2,
                  quotaWindowMinutes: 60,
                ),
              ],
            ),
            role: 'listener',
          ),
          ScopedPolicy(
            permission: 'vote',
            spec: PolicySpec(rules: [PolicyRule(deny: true)]),
            userId: 'u-2',
          ),
        ],
        timeZone: 'Europe/London',
        nowLocal: '2026-12-18T15:12',
        preview: PolicyPreview(
          role: 'listener',
          window: PolicyWindow(
            windows: [
              PermissionWindow(
                permission: 'request_track',
                allowed: true,
                limited: true,
                remaining: 1,
                limit: 2,
                windowMinutes: 60,
                resetsAtUnixMs: atMs,
              ),
              PermissionWindow(permission: 'skip'),
            ],
          ),
          sources: ['role', ''],
        ),
      ),
    ),
  ),
};

const unknownFixtures = {'event_unknown_body', 'event_queue_op_unknown'};

List<int> readGolden(String name) =>
    File('$goldenDir/$name.binpb').readAsBytesSync();

void main() {
  final expected = goldens();

  test('fixture set matches the builders', () {
    final onDisk = Directory(goldenDir)
        .listSync()
        .map((f) => f.uri.pathSegments.last)
        .where((n) => n.endsWith('.binpb'))
        .map((n) => n.substring(0, n.length - '.binpb'.length))
        .toSet();
    expect(onDisk, {...expected.keys, ...unknownFixtures});
  });

  for (final MapEntry(key: name, value: want) in expected.entries) {
    test('golden $name', () {
      final bytes = readGolden(name);
      expect(Envelope.fromBuffer(bytes), want);
      expect(want.writeToBuffer(), bytes);
    });
  }

  test('golden event_unknown_body', () {
    final bytes = readGolden('event_unknown_body');
    final env = Envelope.fromBuffer(bytes);
    expect(env.event.whichBody(), Event_Body.notSet);
    expect(env.event.unknownFields.isEmpty, isFalse);
    expect(requiresResync(env.event), isTrue);
    expect(env.writeToBuffer(), bytes);
  });

  test('golden event_queue_op_unknown', () {
    final bytes = readGolden('event_queue_op_unknown');
    final env = Envelope.fromBuffer(bytes);
    final ops = env.event.queueChanged.ops;
    expect(ops, hasLength(1));
    expect(ops.single.whichOp(), QueueOp_Op.notSet);
    expect(ops.single.unknownFields.isEmpty, isFalse);
    expect(requiresResync(env.event), isTrue);
    expect(env.writeToBuffer(), bytes);
  });
}
