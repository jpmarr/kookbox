import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../domain/library_location.dart';
import '../../../domain/library_tree.dart';
import '../../../net/room_connection.dart';
import '../../../protocol/protocol.dart';

const _libraryPage = 20;
const _remotePage = 10;

class ResultGroup {
  ResultGroup(SearchGroup g)
    : source = g.source,
      label = g.label,
      status = g.status,
      detail = g.detail,
      nodes = g.nodes,
      tracks = [...g.tracks],
      more = g.more;

  final String source;
  final String label;
  final SearchGroupStatus status;
  final String detail;

  /// Matching artists and albums, shown as covers.
  final List<LibraryNode> nodes;
  final List<Track> tracks;

  /// What is under the open cover.
  LibraryTree? tree;
  bool more;
  int page = 0;
  bool loading = false;

  bool get flat => source.isEmpty;

  bool get library => source == 'library' || flat;

  String get id => flat ? 'library' : source;

  int get pageSize => library ? _libraryPage : _remotePage;

  String? get note => switch (status) {
    SearchGroupStatus.SEARCH_GROUP_STATUS_TIMED_OUT => "didn't answer in time",
    SearchGroupStatus.SEARCH_GROUP_STATUS_UNAVAILABLE => detail,
    SearchGroupStatus.SEARCH_GROUP_STATUS_FAILED => 'search failed',
    _ => tracks.isEmpty && nodes.isEmpty ? 'no matches' : null,
  };

  bool isOpen(LibraryNode n) => tree?.root == n.ref;
}

/// Groups a result. A server without merged search answers with one flat library page.
List<SearchGroup> groupsOf(SearchResult r) => r.groups.isNotEmpty
    ? r.groups
    : [
        SearchGroup(
          label: 'Library',
          tracks: r.tracks,
          more: r.total > r.tracks.length,
          status: SearchGroupStatus.SEARCH_GROUP_STATUS_OK,
        ),
      ];

sealed class ResultRow {
  const ResultRow();
}

final class GroupHeaderRow extends ResultRow {
  const GroupHeaderRow(this.group);

  final ResultGroup group;
}

final class CoversRow extends ResultRow {
  const CoversRow(this.group);

  final ResultGroup group;
}

final class OpenCoverRow extends ResultRow {
  const OpenCoverRow(this.group, this.row);

  final ResultGroup group;
  final TreeRow row;
}

final class ResultTrackRow extends ResultRow {
  const ResultTrackRow(this.group, this.track);

  final ResultGroup group;
  final Track track;
}

final class MoreRow extends ResultRow {
  const MoreRow(this.group);

  final ResultGroup group;
}

String trackKey(Track t) => '${t.ref.source}/${t.ref.id}';

/// A merged search across the room's sources: the latest query wins, one search runs at a time and "more" pages
/// one group without ever showing a track twice.
class LibrarySearch extends ChangeNotifier {
  LibrarySearch(this.send, {required this.onFailure});

  static const debounce = Duration(milliseconds: 250);

  Future<Result> Function(Command) send;
  final void Function(String message) onFailure;

  int _generation = 0;
  List<ResultGroup> _groups = const [];
  String? _error;
  bool _searching = false;
  String? _queued;
  String _text = '', _shownText = '';
  var _filter = const ListingFilter();
  bool refreshWhenLive = false;
  List<ResultRow>? _rows;
  var _disposed = false;

  List<ResultGroup> get groups => _groups;
  String? get error => _error;
  bool get searching => _searching;
  bool get active => _groups.isNotEmpty || _searching;
  String get text => _text;

  List<ResultRow> get rows => _rows ??= [
    for (final g in _groups) ...[
      if (_groups.length > 1 || g.note != null) GroupHeaderRow(g),
      if (g.nodes.isNotEmpty) CoversRow(g),
      for (final r in g.tree?.rows ?? const <TreeRow>[]) OpenCoverRow(g, r),
      for (final t in g.tracks) ResultTrackRow(g, t),
      if (g.more) MoreRow(g),
    ],
  ];

  /// The query is being edited: answers to the old text are no longer wanted.
  void typing() {
    _generation++;
    _queued = null;
  }

  Future<void> search(String text, {required ListingFilter filter}) async {
    _text = text;
    if (filter.ratedBy != _filter.ratedBy) _set(const [], null);
    _filter = filter;
    final generation = ++_generation;
    if (text.trim().isEmpty) {
      _queued = null;
      _set(const [], null);
      return;
    }
    if (_searching) {
      _queued = text;
      return;
    }
    _searching = true;
    try {
      final res = await send(
        Command(
          search: Search(
            query: text,
            merged: true,
            filter: filter.proto,
            ratedBy: filter.ratedByOrNull,
            tag: filter.tagOrNull,
          ),
        ),
      );
      if (_disposed || generation != _generation) return;
      final seen = <String>{};
      final groups = [
        for (final g in groupsOf(res.search))
          ResultGroup(g)..tracks.retainWhere((t) => seen.add(trackKey(t))),
      ];
      if (text == _shownText) _keepOpen(groups);
      _shownText = text;
      _set(groups, null);
    } catch (e) {
      if (e is Disconnected) refreshWhenLive = true;
      if (_disposed || generation != _generation) return;
      _set(const [], '$e');
    } finally {
      _searching = false;
      final next = _queued;
      _queued = null;
      if (next != null && !_disposed) {
        unawaited(search(next, filter: _filter));
      }
    }
  }

  void _keepOpen(List<ResultGroup> groups) {
    for (final g in groups) {
      for (final old in _groups.where((o) => o.source == g.source)) {
        if (g.nodes.any(old.isOpen)) {
          g.tree = old.tree;
          old.tree = null;
        }
      }
    }
  }

  /// Opens a cover in place of the group's open one, or closes it.
  void toggle(ResultGroup g, LibraryNode node) {
    final wasOpen = g.isOpen(node);
    g.tree?.dispose();
    g.tree = wasOpen
        ? null
        : (LibraryTree(
            (b) async =>
                (await send(Command(browse: b..source = g.source))).browse,
            root: node.ref,
          )..addListener(_changed));
    _changed();
  }

  void _closeAll() {
    for (final g in _groups) {
      g.tree?.dispose();
    }
  }

  void _set(List<ResultGroup> groups, String? error) {
    _closeAll();
    _groups = groups;
    _error = error;
    _changed();
  }

  Set<String> get _shown => {
    for (final g in _groups)
      for (final t in g.tracks) trackKey(t),
  };

  Future<void> more(ResultGroup g) async {
    if (_searching || g.loading) return;
    final generation = _generation;
    g.loading = true;
    _changed();
    try {
      final res = await send(
        Command(
          search: Search(
            query: _text,
            source: g.flat ? null : g.source,
            page: g.page + 1,
            pageSize: g.pageSize,
            filter: g.library ? _filter.proto : null,
            ratedBy: g.library ? _filter.ratedByOrNull : null,
            tag: g.library ? _filter.tagOrNull : null,
          ),
        ),
      );
      if (_disposed || generation != _generation || !_groups.contains(g)) {
        return;
      }
      final next = groupsOf(res.search).first;
      final offset = (g.page + 1) * g.pageSize;
      g.page++;
      if (g.source == 'library') {
        final incoming = {for (final t in next.tracks) trackKey(t): t};
        for (final other in _groups.where((o) => o != g)) {
          other.tracks.removeWhere((t) {
            final lib = incoming[trackKey(t)];
            if (lib == null) return false;
            if (lib.artUrl.isEmpty) lib.artUrl = t.artUrl;
            lib.alsoOn.addAll(t.alsoOn.where((s) => !lib.alsoOn.contains(s)));
            return true;
          });
        }
      }
      final shown = _shown;
      g.tracks.addAll(next.tracks.where((t) => shown.add(trackKey(t))));
      g.more = g.flat
          ? res.search.total > offset + res.search.tracks.length
          : next.more;
      g.loading = false;
      _changed();
    } catch (e) {
      if (_disposed || generation != _generation) return;
      g.loading = false;
      _changed();
      onFailure('Could not load more: $e');
    }
  }

  void _changed() {
    _rows = null;
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _closeAll();
    super.dispose();
  }
}
