import 'dart:async';
import 'dart:collection';

import 'package:flutter/foundation.dart';

import '../protocol/protocol.dart';
import 'library_location.dart';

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
    this.error,
  });

  final String branch;
  final int offset, limit;
  final Object? error;

  bool get failed => error != null;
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
  final errors = <int, Object>{};
  int? total;

  /// Rows already loaded keep their object when the window has the same item there; returns the row now at
  /// [offset].
  Object? insert(int offset, List<Object> items, bool more) {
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
    for (var i = 0; i < items.length; i++) {
      final had = merged[offset - start + i];
      if (had == null || !_same(had, items[i])) {
        merged[offset - start + i] = items[i];
      }
    }
    final kept = items.isEmpty ? null : merged[offset - start];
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
    return kept;
  }
}

bool _same(Object a, Object b) => switch ((a, b)) {
  (LibraryNode a, LibraryNode b) => nodeKey(a.ref) == nodeKey(b.ref),
  (Track a, Track b) => a.ref.source == b.ref.source && a.ref.id == b.ref.id,
  _ => false,
};

int _min(int a, int b) => a < b ? a : b;
int _max(int a, int b) => a > b ? a : b;

class _Fetch {
  _Fetch(this.branch, this.offset, this.limit, this.gen);

  final String branch;
  final int offset, limit, gen;

  String get id => '$branch@$offset';
}

/// The library, or what is under [root], as a flattened list of visible rows, loaded a window at a time as rows
/// come into view.
class LibraryTree extends ChangeNotifier {
  LibraryTree(
    this._browse, {
    this.root,
    this.pageSize = 100,
    this.maxInFlight = 2,
  });

  final BrowseCall _browse;
  final BrowseNode? root;
  final int pageSize, maxInFlight;

  var _filter = const ListingFilter();
  late var _branches = <String, _Branch>{'': _Branch(root)};
  final _expanded = <String>{};
  var _gen = 0;
  List<TreeRow>? _rows;

  final _waiting = Queue<_Fetch>();
  final _inFlight = <String>{};
  var _running = 0;

  String? _seekNext;
  var _seeking = false;
  Completer<LibraryNode?>? _seekDone;
  var _disposed = false;

  ListingFilter get filter => _filter;

  List<TreeRow> get rows => _rows ??= _build();

  bool get empty => _branches['']!.total == 0;

  /// Drops everything loaded, for a new filter or after the library may have changed.
  void reset({ListingFilter? filter}) {
    _gen++;
    if (filter != null) _filter = filter;
    _branches = {'': _Branch(root)};
    _expanded.clear();
    _waiting.clear();
    _inFlight.clear();
    _changed();
  }

  /// Reloads everything loaded, keeping what is open.
  void refresh() {
    _gen++;
    _branches = {
      for (final e in _branches.entries) e.key: _Branch(e.value.ref),
    };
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
    _branches[row.branch]?.errors.remove(row.offset);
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
          filter: _filter.proto,
          ratedBy: _filter.ratedByOrNull,
          tag: _filter.tagOrNull,
        ),
      );
      if (f.gen == _gen && branch != null) {
        branch.insert(f.offset, _items(res), res.more);
      }
    } catch (e) {
      if (f.gen == _gen) branch?.errors[f.offset] = e;
    } finally {
      _running--;
      if (f.gen == _gen) {
        _inFlight.remove(f.id);
        _changed();
      }
      if (!_disposed) _pump();
    }
  }

  static List<Object> _items(BrowseResult r) => [...r.nodes, ...r.tracks];

  /// Finds the first artist starting with [prefix], loading its window if needed; null when no artist starts
  /// with it. Overlapping calls share the answer to the latest prefix.
  Future<LibraryNode?> seek(String prefix) {
    prefix = _clip(prefix);
    final local = _seekLoaded(prefix);
    if (local != null) return Future.value(local);
    _seekNext = prefix;
    final done = _seekDone ??= Completer<LibraryNode?>();
    if (!_seeking) unawaited(_drainSeeks());
    return done.future;
  }

  /// The server takes at most [maxSeekBytes] of UTF-8.
  static String _clip(String prefix) {
    var bytes = 0, end = 0;
    for (final r in prefix.runes) {
      bytes += r < 0x80 ? 1 : (r < 0x800 ? 2 : (r < 0x10000 ? 3 : 4));
      if (bytes > maxSeekBytes) break;
      end += r < 0x10000 ? 1 : 2;
    }
    return prefix.substring(0, end);
  }

  static const maxSeekBytes = 64;

  LibraryNode? _seekLoaded(String prefix) {
    final fold = prefix.toLowerCase();
    final root = _branches['']!;
    for (final s in root.segments) {
      for (var i = 0; i < s.items.length; i++) {
        final n = s.items[i] as LibraryNode;
        if (!n.title.toLowerCase().startsWith(fold)) continue;
        final first = s.start + i == 0 || i > 0;
        return first ? n : null;
      }
    }
    return null;
  }

  Future<void> _drainSeeks() async {
    _seeking = true;
    LibraryNode? found;
    while (_seekNext != null) {
      final prefix = _seekNext!;
      _seekNext = null;
      final gen = _gen;
      found = null;
      try {
        final res = await _browse(
          Browse(
            seek: prefix,
            limit: pageSize,
            filter: _filter.proto,
            ratedBy: _filter.ratedByOrNull,
            tag: _filter.tagOrNull,
          ),
        );
        if (gen != _gen) continue;
        final first = _branches['']!.insert(res.offset, _items(res), res.more);
        _changed();
        if (res.matched && res.nodes.isNotEmpty) found = first as LibraryNode;
      } catch (_) {
        found = null;
      }
    }
    _seeking = false;
    final done = _seekDone;
    _seekDone = null;
    done?.complete(found);
  }

  /// Opens the artist with [id], seeking by [name] to load it, and returns its node once loaded. The unknown
  /// artist ('') sorts last outside the name index, so it is opened without being found.
  Future<LibraryNode?> reveal(String id, String name) async {
    if (id.isEmpty) {
      _open(BrowseNode(kind: BrowseKind.BROWSE_KIND_ARTIST));
      return null;
    }
    if (name.isEmpty || await seek(name) == null || _disposed) return null;
    for (final s in _branches['']!.segments) {
      for (final item in s.items) {
        if (item case LibraryNode n when n.ref.id == id) {
          _open(n.ref);
          return n;
        }
      }
    }
    return null;
  }

  void _open(BrowseNode ref) {
    final key = nodeKey(ref);
    if (!_expanded.add(key)) return;
    _branches.putIfAbsent(key, () => _Branch(ref));
    _changed();
  }

  void collapseArtist(String id) {
    final key = nodeKey(
      BrowseNode(kind: BrowseKind.BROWSE_KIND_ARTIST, id: id),
    );
    if (_expanded.remove(key)) _changed();
  }

  int? rowOf(Object item) {
    final all = rows;
    for (var i = 0; i < all.length; i++) {
      final shown = switch (all[i]) {
        NodeRow(:final node) => node,
        TrackRow(:final track) => track,
        LoaderRow() => null,
      };
      if (identical(shown, item)) return i;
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
      error: b.errors[offset],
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
