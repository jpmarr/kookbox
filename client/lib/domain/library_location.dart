/// Where the room page is: the tab, and the Music tab's search, filter and the artist last opened.
/// It lives in the room URL's query so the browser's history steps through it.
class LibraryLocation {
  const LibraryLocation({
    this.music = false,
    this.users = false,
    this.query = '',
    this.recent = false,
    this.artistId,
    this.artistName = '',
  });

  factory LibraryLocation.fromQuery(Map<String, String> q) {
    final artist = q['artist'];
    return LibraryLocation(
      music: q['tab'] == 'music',
      users: q['tab'] == 'users',
      query: q['q'] ?? '',
      recent: q['f'] == 'recent',
      artistId: artist == null ? null : (artist == _unknown ? '' : artist),
      artistName: artist == null ? '' : q['name'] ?? '',
    );
  }

  static const _unknown = 'unknown';

  final bool music;
  final bool users;
  final String query;
  final bool recent;

  /// The artist last opened in the tree; '' is the unknown artist.
  final String? artistId;
  final String artistName;

  Map<String, String> toQuery() => {
    if (music) 'tab': 'music',
    if (users && !music) 'tab': 'users',
    if (query.isNotEmpty) 'q': query,
    if (recent) 'f': 'recent',
    if (artistId case final id?) 'artist': id.isEmpty ? _unknown : id,
    if (artistId != null && artistName.isNotEmpty) 'name': artistName,
  };

  LibraryLocation copyWith({
    bool? music,
    bool? users,
    String? query,
    bool? recent,
    String? Function()? artist,
    String? artistName,
  }) => LibraryLocation(
    music: music ?? this.music,
    users: users ?? (music == true ? false : this.users),
    query: query ?? this.query,
    recent: recent ?? this.recent,
    artistId: artist == null ? artistId : artist(),
    artistName: artistName ?? (artist == null ? this.artistName : ''),
  );

  @override
  bool operator ==(Object other) =>
      other is LibraryLocation &&
      other.music == music &&
      other.users == users &&
      other.query == query &&
      other.recent == recent &&
      other.artistId == artistId &&
      other.artistName == artistName;

  @override
  int get hashCode =>
      Object.hash(music, users, query, recent, artistId, artistName);
}
