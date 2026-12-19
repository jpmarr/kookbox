import 'package:flutter_test/flutter_test.dart';
import 'package:kookbox_client/domain/library_location.dart';

void main() {
  test('round-trips through the query', () {
    for (final loc in [
      const LibraryLocation(),
      const LibraryLocation(music: true),
      const LibraryLocation(
        music: true,
        query: 'blue',
        filter: LibraryFilter.recent,
      ),
      const LibraryLocation(music: true, filter: LibraryFilter.two),
      const LibraryLocation(
        music: true,
        filter: LibraryFilter.rated,
        ratedBy: 'u-9',
      ),
      const LibraryLocation(music: true, artistId: '12', artistName: 'Björk'),
      const LibraryLocation(music: true, tag: 'road-trip', query: 'a'),
      const LibraryLocation(music: true, artistId: ''),
      const LibraryLocation(query: 'kept while on the playlist'),
    ]) {
      expect(LibraryLocation.fromQuery(loc.toQuery()), loc);
    }
  });

  test('rating filters spell f and by; by needs a rating filter', () {
    expect(
      const LibraryLocation(
        music: true,
        filter: LibraryFilter.three,
        ratedBy: 'u1',
      ).toQuery(),
      {'tab': 'music', 'f': '3', 'by': 'u1'},
    );
    expect(
      LibraryLocation.fromQuery({'f': 'recent', 'by': 'u1'}).ratedBy,
      isEmpty,
    );
    expect(
      LibraryLocation.fromQuery({'f': 'nonsense'}).filter,
      LibraryFilter.all,
    );
    expect(
      LibraryLocation.fromQuery({'f': '1', 'by': 'u1'}).listing,
      const ListingFilter(LibraryFilter.one, 'u1'),
    );
  });

  test('the playlist tab is the default and spells nothing', () {
    expect(const LibraryLocation().toQuery(), isEmpty);
    expect(
      LibraryLocation.fromQuery({'spotify': 'linked'}),
      const LibraryLocation(),
    );
  });

  test('changing the artist clears its name unless given', () {
    const loc = LibraryLocation(music: true, artistId: '1', artistName: 'A');
    expect(loc.copyWith(artist: () => null).artistName, '');
    expect(loc.copyWith(query: 'x').artistName, 'A');
    expect(loc.copyWith(artist: () => '2', artistName: 'B').toQuery(), {
      'tab': 'music',
      'artist': '2',
      'name': 'B',
    });
  });

  test('the users tab round-trips and gives way to the music tab', () {
    const loc = LibraryLocation(users: true);
    expect(loc.toQuery(), {'tab': 'users'});
    expect(LibraryLocation.fromQuery(loc.toQuery()), loc);
    expect(loc.copyWith(music: true).users, isFalse);
  });

  test('the charts tab carries the chart and its parent', () {
    const loc = LibraryLocation(
      charts: true,
      chart: ChartPlace('track-requesters', of: 'sp1', source: 'spotify'),
    );
    expect(loc.toQuery(), {
      'tab': 'charts',
      'chart': 'track-requesters',
      'of': 'sp1',
      'src': 'spotify',
    });
    expect(LibraryLocation.fromQuery(loc.toQuery()), loc);
    expect(LibraryLocation.fromQuery({'tab': 'charts'}).chart, isNull);
    expect(loc.tab, 3);
  });

  test('picking a tab turns the others off and keeps the chart', () {
    const loc = LibraryLocation(charts: true, chart: ChartPlace('narky'));
    final music = loc.copyWith(music: true);
    expect((music.music, music.charts, music.tab), (true, false, 1));
    expect(music.chart, const ChartPlace('narky'));
    expect(music.copyWith(charts: true).tab, 3);
    expect(loc.copyWith(music: false, users: false).tab, 3);
  });

  test('the tag joins the listing as t', () {
    const loc = LibraryLocation(music: true, tag: 'xmas');
    expect(loc.toQuery()['t'], 'xmas');
    expect(loc.listing, const ListingFilter(LibraryFilter.all, '', 'xmas'));
    expect(loc.listing.tagOrNull, 'xmas');
    expect(const LibraryLocation(music: true).listing.tagOrNull, isNull);
  });
}
