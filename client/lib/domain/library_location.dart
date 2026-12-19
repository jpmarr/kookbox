import '../protocol/protocol.dart';

/// The Music tab's filter chips; the code is the room URL's `f`.
enum LibraryFilter {
  all(null, SearchFilter.SEARCH_FILTER_UNSPECIFIED),
  recent('recent', SearchFilter.SEARCH_FILTER_RECENTLY_ADDED),
  rated('rated', SearchFilter.SEARCH_FILTER_RATED),
  one('1', SearchFilter.SEARCH_FILTER_ONE_STAR),
  two('2', SearchFilter.SEARCH_FILTER_TWO_STARS),
  three('3', SearchFilter.SEARCH_FILTER_THREE_STARS);

  const LibraryFilter(this.code, this.proto);

  final String? code;
  final SearchFilter proto;

  bool get byRating => index >= rated.index;

  static LibraryFilter parse(String? code) =>
      values.where((f) => f.code != null && f.code == code).firstOrNull ?? all;
}

/// A filter, whose ratings it reads (an empty [ratedBy] is the listener's own) and a library tag ('' for any).
class ListingFilter {
  const ListingFilter([
    this.filter = LibraryFilter.all,
    this.ratedBy = '',
    this.tag = '',
  ]);

  final LibraryFilter filter;
  final String ratedBy;
  final String tag;

  SearchFilter? get proto => filter == LibraryFilter.all ? null : filter.proto;

  String? get ratedByOrNull => ratedBy.isEmpty ? null : ratedBy;

  String? get tagOrNull => tag.isEmpty ? null : tag;

  @override
  bool operator ==(Object other) =>
      other is ListingFilter &&
      other.filter == filter &&
      other.ratedBy == ratedBy &&
      other.tag == tag;

  @override
  int get hashCode => Object.hash(filter, ratedBy, tag);
}

/// A chart and its drill-down parent: a user or library id, or a track ref's id when [source] is set.
class ChartPlace {
  const ChartPlace(this.id, {this.of = '', this.source = ''});

  final String id, of, source;

  @override
  bool operator ==(Object other) =>
      other is ChartPlace &&
      other.id == id &&
      other.of == of &&
      other.source == source;

  @override
  int get hashCode => Object.hash(id, of, source);

  @override
  String toString() => 'ChartPlace($id, $of, $source)';
}

/// Where the room page is: the tab, the Music tab's search, filter and the artist last opened, and the chart.
/// It lives in the room URL's query so the browser's history steps through it.
class LibraryLocation {
  const LibraryLocation({
    this.music = false,
    this.users = false,
    this.charts = false,
    this.chart,
    this.query = '',
    this.filter = LibraryFilter.all,
    this.ratedBy = '',
    this.tag = '',
    this.artistId,
    this.artistName = '',
  });

  factory LibraryLocation.fromQuery(Map<String, String> q) {
    final artist = q['artist'];
    final chart = q['chart'];
    return LibraryLocation(
      music: q['tab'] == 'music',
      users: q['tab'] == 'users',
      charts: q['tab'] == 'charts',
      chart: chart == null || chart.isEmpty
          ? null
          : ChartPlace(chart, of: q['of'] ?? '', source: q['src'] ?? ''),
      query: q['q'] ?? '',
      filter: LibraryFilter.parse(q['f']),
      ratedBy: LibraryFilter.parse(q['f']).byRating ? q['by'] ?? '' : '',
      tag: q['t'] ?? '',
      artistId: artist == null ? null : (artist == _unknown ? '' : artist),
      artistName: artist == null ? '' : q['name'] ?? '',
    );
  }

  static const _unknown = 'unknown';

  final bool music;
  final bool users;
  final bool charts;
  final ChartPlace? chart;
  final String query;
  final LibraryFilter filter;

  /// Whose ratings a rating filter reads; '' is the listener's own.
  final String ratedBy;

  /// The library tag the listing keeps; '' for any.
  final String tag;

  bool get recent => filter == LibraryFilter.recent;

  int get tab => music ? 1 : (users ? 2 : (charts ? 3 : 0));

  ListingFilter get listing => ListingFilter(filter, ratedBy, tag);

  /// The artist last opened in the tree; '' is the unknown artist.
  final String? artistId;
  final String artistName;

  Map<String, String> toQuery() => {
    if (music) 'tab': 'music',
    if (users && !music) 'tab': 'users',
    if (charts && !music && !users) 'tab': 'charts',
    if (query.isNotEmpty) 'q': query,
    'f': ?filter.code,
    if (ratedBy.isNotEmpty) 'by': ratedBy,
    if (tag.isNotEmpty) 't': tag,
    if (artistId case final id?) 'artist': id.isEmpty ? _unknown : id,
    if (artistId != null && artistName.isNotEmpty) 'name': artistName,
    if (chart case final c?) ...{
      'chart': c.id,
      if (c.of.isNotEmpty) 'of': c.of,
      if (c.source.isNotEmpty) 'src': c.source,
    },
  };

  /// Turning one tab on turns the others off.
  LibraryLocation copyWith({
    bool? music,
    bool? users,
    bool? charts,
    ChartPlace? chart,
    String? query,
    LibraryFilter? filter,
    String? ratedBy,
    String? tag,
    String? Function()? artist,
    String? artistName,
  }) {
    final picked = music == true || users == true || charts == true;
    bool tab(bool? given, bool current) => given ?? (picked ? false : current);
    return LibraryLocation(
      music: tab(music, this.music),
      users: tab(users, this.users),
      charts: tab(charts, this.charts),
      chart: chart ?? this.chart,
      query: query ?? this.query,
      filter: filter ?? this.filter,
      ratedBy: ratedBy ?? this.ratedBy,
      tag: tag ?? this.tag,
      artistId: artist == null ? artistId : artist(),
      artistName: artistName ?? (artist == null ? this.artistName : ''),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is LibraryLocation &&
      other.music == music &&
      other.users == users &&
      other.charts == charts &&
      other.chart == chart &&
      other.query == query &&
      other.filter == filter &&
      other.ratedBy == ratedBy &&
      other.tag == tag &&
      other.artistId == artistId &&
      other.artistName == artistName;

  @override
  int get hashCode => Object.hash(
    music,
    users,
    charts,
    chart,
    query,
    filter,
    ratedBy,
    tag,
    artistId,
    artistName,
  );
}
