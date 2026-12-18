import 'dart:async';
import 'dart:collection';

import 'package:flutter/foundation.dart';

import '../protocol/protocol.dart';

typedef BrowseCall = Future<BrowseResult> Function(Browse request);

sealed class TreeRow {
  const TreeRow(this.depth);

  final int depth;
}

final class NodeRow extends TreeRow {
  const NodeRow(
    super.depth, {
    required this.node,
    required this.key,
    required this.offset,
    required this.expanded,
  });

  final LibraryNode node;
  final String key;

  /// Position within its parent's listing.
  final int offset;
  final bool expanded;
}

final class TrackRow extends TreeRow {
  const TrackRow(super.depth, {required this.track});

  final Track track;
}

/// A window of a listing that isn't loaded yet; building it asks for it.
final class LoaderRow extends TreeRow {
  const LoaderRow(
    super.depth, {
    required this.branch,
    required this.offset,
    required this.limit,
    required this.failed,
  });

  final String branch;
  final int offset, limit;
  final bool failed;
}

String nodeKey(BrowseNode n) => '${n.kind.value}:${n.id}';

class _Segment {
  _Segment(this.start, this.items);

  final int start;
  final List<Object> items;

  int get end => start + items.length;
}

class _Branch {
  _Branch(this.ref);

  final BrowseNode? ref;
  final segments = <_Segment>[];
  final failed = <int>{};
  int? total;

  void insert(int offset, List<Object> items, bool more) {
    final end = offset + items.length;
    final touching = segments
        .where((s) => s.start <= end && s.end >= offset)
        .toList();
    final start = [offset, for (final s in touching) s.start].reduce(_min);
    final last = [end, for (final s in touching) s.end].reduce(_max);
    final merged = List<Object?>.filled(last - start, null);
    for (final s in touching) {
      merged.setAll(s.start - start, s.items);
    }
    merged.setAll(offset - start, items);
    segments
      ..removeWhere(touching.contains)
      ..add(_Segment(start, merged.cast<Object>().toList()))
      ..sort((a, b) => a.start.compareTo(b.start));
    if (!more) {
      total = end;
      segments.removeWhere((s) => s.start >= end);
      final tail = segments.lastOrNull;
      if (tail != null && tail.end > end) tail.items.length = end - tail.start;
    }
  }
}

int _min(int a, int b) => a < b ? a : b;
int _max(int a, int b) => a > b ? a : b;

class _Fetch {
  _Fetch(this.branch, this.offset, this.limit, this.gen);

  final String branch;
  final int offset, limit, gen;

  String get id => '$branch@$offset';
}

/// The library as a flattened list of visible rows, loaded a window at a time as rows come into view.
class LibraryTree extends ChangeNotifier {
  LibraryTree(this._browse, {this.pageSize = 100, this.maxInFlight = 2});

  final BrowseCall _browse;
  final int pageSize, maxInFlight;

  var _filter = SearchFilter.SEARCH_FILTER_UNSPECIFIED;
  var _branches = <String, _Branch>{'': _Branch(null)};
  final _expanded = <String>{};
  var _gen = 0;
  List<TreeRow>? _rows;

  final _waiting = Queue<_Fetch>();
  final _inFlight = <String>{};
  var _running = 0;

  String? _seekNext;
  var _seeking = false;
  Completer<int?>? _seekDone;
  var _disposed = false;

  SearchFilter get filter => _filter;

  List<TreeRow> get rows => _rows ??= _build();

  bool get empty => _branches['']!.total == 0;

  /// Drops everything loaded, for a new filter or after the library may have changed.
  void reset({SearchFilter? filter}) {
    _gen++;
    if (filter != null) _filter = filter;
    _branches = {'': _Branch(null)};
    _expanded.clear();
    _waiting.clear();
    _inFlight.clear();
    _changed();
  }

  bool isExpanded(String key) => _expanded.contains(key);

  void toggle(NodeRow row) {
    if (!_expanded.remove(row.key)) {
      _expanded.add(row.key);
      _branches.putIfAbsent(row.key, () => _Branch(row.node.ref));
    }
    _changed();
  }

  void load(LoaderRow row) {
    final f = _Fetch(row.branch, row.offset, row.limit, _gen);
    if (row.failed || _inFlight.contains(f.id)) return;
    _inFlight.add(f.id);
    _waiting.add(f);
    _pump();
  }

  void retry(LoaderRow row) {
    _branches[row.branch]?.failed.remove(row.offset);
    _changed();
  }

  void _pump() {
    while (_running < maxInFlight && _waiting.isNotEmpty) {
      unawaited(_run(_waiting.removeLast()));
    }
  }

  Future<void> _run(_Fetch f) async {
    _running++;
    final branch = _branches[f.branch];
    try {
      final res = await _browse(
        Browse(
          node: branch?.ref,
          offset: f.offset == 0 ? null : f.offset,
          limit: f.limit,
          filter: _filterOrNull,
        ),
      );
      if (f.gen == _gen && branch != null) {
        branch.insert(f.offset, _items(res), res.more);
      }
    } catch (_) {
      if (f.gen == _gen) branch?.failed.add(f.offset);
    } finally {
      _running--;
      if (f.gen == _gen) {
        _inFlight.remove(f.id);
        _changed();
      }
      if (!_disposed) _pump();
    }
  }

  SearchFilter? get _filterOrNull =>
      _filter == SearchFilter.SEARCH_FILTER_UNSPECIFIED ? null : _filter;

  static List<Object> _items(BrowseResult r) => [...r.nodes, ...r.tracks];

  /// Finds the first artist starting with [prefix], loading its window if needed, and returns its row; null
  /// when no artist starts with it. Overlapping calls share the answer to the latest prefix.
  Future<int?> seek(String prefix) {
    final local = _seekLoaded(prefix);
    if (local != null) return Future.value(local);
    _seekNext = prefix;
    final done = _seekDone ??= Completer<int?>();
    if (!_seeking) unawaited(_drainSeeks());
    return done.future;
  }

  int? _seekLoaded(String prefix) {
    final fold = prefix.toLowerCase();
    final root = _branches['']!;
    for (final s in root.segments) {
      for (var i = 0; i < s.items.length; i++) {
        final n = s.items[i] as LibraryNode;
        if (!n.title.toLowerCase().startsWith(fold)) continue;
        final first = s.start + i == 0 || i > 0;
        return first ? _rowOfRoot(s.start + i) : null;
      }
    }
    return null;
  }

  Future<void> _drainSeeks() async {
    _seeking = true;
    int? found;
    while (_seekNext != null) {
      final prefix = _seekNext!;
      _seekNext = null;
      final gen = _gen;
      found = null;
      try {
        final res = await _browse(
          Browse(seek: prefix, limit: pageSize, filter: _filterOrNull),
        );
        if (gen != _gen) continue;
        _branches['']!.insert(res.offset, _items(res), res.more);
        _changed();
        if (res.matched) found = _rowOfRoot(res.offset);
      } catch (_) {
        found = null;
      }
    }
    _seeking = false;
    final done = _seekDone;
    _seekDone = null;
    done?.complete(found);
  }

  /// Seeks to the artist named [name], opens the one with [id] and returns its row.
  Future<int?> reveal(String id, String name) async {
    if (name.isEmpty) return null;
    final row = await seek(name);
    if (row == null || _disposed) return null;
    final all = rows;
    for (var i = row; i < all.length && i < row + pageSize; i++) {
      final r = all[i];
      if (r is! NodeRow || r.depth != 0) continue;
      if (r.node.ref.id == id) {
        if (!r.expanded) toggle(r);
        return i;
      }
    }
    return row;
  }

  int? _rowOfRoot(int offset) {
    final all = rows;
    for (var i = 0; i < all.length; i++) {
      if (all[i] case NodeRow(depth: 0, offset: final o) when o == offset) {
        return i;
      }
    }
    return null;
  }

  void _changed() {
    _rows = null;
    if (!_disposed) notifyListeners();
  }

  List<TreeRow> _build() {
    final out = <TreeRow>[];
    _emit(out, '', 0);
    return out;
  }

  void _emit(List<TreeRow> out, String key, int depth) {
    final b = _branches[key];
    if (b == null) return;
    LoaderRow loader(int offset, int limit) => LoaderRow(
      depth,
      branch: key,
      offset: offset,
      limit: limit,
      failed: b.failed.contains(offset),
    );
    var pos = 0;
    for (final s in b.segments) {
      if (s.start > pos) {
        final from = _max(pos, s.start - pageSize);
        out.add(loader(from, s.start - from));
      }
      for (var i = 0; i < s.items.length; i++) {
        switch (s.items[i]) {
          case LibraryNode n:
            final k = nodeKey(n.ref);
            final open = _expanded.contains(k);
            out.add(
              NodeRow(
                depth,
                node: n,
                key: k,
                offset: s.start + i,
                expanded: open,
              ),
            );
            if (open) _emit(out, k, depth + 1);
          case Track t:
            out.add(TrackRow(depth, track: t));
        }
      }
      pos = s.end;
    }
    if (b.total == null || pos < b.total!) out.add(loader(pos, pageSize));
  }

  @override
  void dispose() {
    _disposed = true;
    _gen++;
    super.dispose();
  }
}
