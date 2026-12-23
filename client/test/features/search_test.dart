import 'package:flutter_test/flutter_test.dart';
import 'package:kookbox_client/protocol/protocol.dart';
import 'package:material_ui/material_ui.dart';

import '../support/app.dart';

Track _track(String source, String id, String title, {List<String>? also}) =>
    Track(
      ref: TrackRef(source: source, id: id),
      title: title,
      alsoOn: also,
    );

void main() {
  testWidgets('merged search shows groups, pages one, and requests', (
    tester,
  ) async {
    final browser = await pumpApp(tester);
    await tester.pumpAndSettle();
    final t = browser.transports.single;
    await goLive(tester, t);
    await openMusic(tester, t);

    await tester.enterText(find.byKey(const Key('search')), 'blue');
    await tester.pump(const Duration(milliseconds: 300));
    final search = t.sent.last;
    expect(search.search.merged, isTrue);
    expect(search.search.query, 'blue');
    t.pushResult(
      Result(
        commandId: search.id,
        search: SearchResult(
          groups: [
            SearchGroup(
              source: 'library',
              label: 'Library',
              status: SearchGroupStatus.SEARCH_GROUP_STATUS_OK,
              tracks: [
                _track('local', '1', 'Blue Local', also: ['home']),
              ],
            ),
            SearchGroup(
              source: 'subsonic:home',
              label: 'home',
              more: true,
              status: SearchGroupStatus.SEARCH_GROUP_STATUS_OK,
              tracks: [_track('subsonic:home', 'n1', 'Blue Navidrome')],
            ),
            SearchGroup(
              source: 'spotify',
              label: 'Spotify',
              status: SearchGroupStatus.SEARCH_GROUP_STATUS_TIMED_OUT,
            ),
          ],
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
    expect(find.byKey(const Key('group-library')), findsOneWidget);
    expect(find.byKey(const Key('group-subsonic:home')), findsOneWidget);
    expect(find.text("didn't answer in time"), findsOneWidget);
    expect(find.textContaining('also on home'), findsOneWidget);

    await tester.ensureVisible(find.byKey(const Key('more-subsonic:home')));
    await tester.tap(find.byKey(const Key('more-subsonic:home')));
    await tester.pump();
    final more = t.sent.last;
    expect(more.search.source, 'subsonic:home');
    expect(more.search.page, 1);
    expect(more.search.pageSize, 10);
    t.pushResult(
      Result(
        commandId: more.id,
        search: SearchResult(
          groups: [
            SearchGroup(
              source: 'subsonic:home',
              label: 'home',
              status: SearchGroupStatus.SEARCH_GROUP_STATUS_OK,
              tracks: [_track('subsonic:home', 'n2', 'Blue Two')],
            ),
          ],
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
    expect(find.text('Blue Two'), findsOneWidget);
    expect(find.byKey(const Key('more-subsonic:home')), findsNothing);

    await tester.longPress(find.text('Blue Navidrome'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('library-action-request')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('request-non-autoplay')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('request-confirm')));
    await tester.pumpAndSettle();
    final req = t.sent.last;
    expect(req.request.track.source, 'subsonic:home');
    expect(req.request.track.id, 'n1');
    expect(req.request.nonAutoplay, isTrue);
    t.pushResult(
      Result(
        commandId: req.id,
        request: RequestResult(entryIds: ['r1']),
      ),
    );
    await tester.pump(const Duration(seconds: 11));
  });

  testWidgets('recently added filters the library tree', (tester) async {
    final browser = await pumpApp(tester);
    await tester.pumpAndSettle();
    final t = browser.transports.single;
    await goLive(tester, t);
    await openMusic(
      tester,
      t,
      artists: [
        LibraryNode(
          ref: BrowseNode(kind: BrowseKind.BROWSE_KIND_ARTIST, id: '1'),
          title: 'Abba',
        ),
      ],
    );
    expect(find.text('Abba'), findsOneWidget);
    await tester.tap(find.byKey(const Key('library-filter')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('filter-recent')));
    await tester.pump();
    await tester.pump();
    final browse = t.sent.lastWhere((c) => c.hasBrowse());
    expect(browse.browse.filter, SearchFilter.SEARCH_FILTER_RECENTLY_ADDED);
    expect(find.text('Abba'), findsNothing);
    t.pushResult(Result(commandId: browse.id, browse: BrowseResult()));
    await tester.pump();
    await tester.pump();
    expect(find.text('Nothing added in the last week'), findsOneWidget);
    expect(browser.navigations, isEmpty);
  });
}
