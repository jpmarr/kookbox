import 'package:flutter_test/flutter_test.dart';
import 'package:kookbox_client/domain/library_location.dart';

void main() {
  test('round-trips through the query', () {
    for (final loc in [
      const LibraryLocation(),
      const LibraryLocation(music: true),
      const LibraryLocation(music: true, query: 'blue', recent: true),
      const LibraryLocation(music: true, artistId: '12', artistName: 'Björk'),
      const LibraryLocation(music: true, artistId: ''),
      const LibraryLocation(query: 'kept while on the playlist'),
    ]) {
      expect(LibraryLocation.fromQuery(loc.toQuery()), loc);
    }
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
}
