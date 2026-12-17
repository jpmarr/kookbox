import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../net/room_connection.dart';
import '../../protocol/protocol.dart';
import 'queue_view.dart';
import '../../skin/skin.dart';
import '../../skin/skin_scope.dart';

const _libraryPage = 20;
const _remotePage = 10;

class SearchPanel extends StatefulWidget {
  const SearchPanel({
    super.key,
    required this.send,
    this.enabled = true,
    this.sources,
    this.finder,
  });

  final Future<Result> Function(Command) send;
  final bool enabled;
  final LibraryFinder? finder;

  /// Changes when the room's searchable sources may have changed, which reruns the search.
  final Object? sources;

  @override
  State<SearchPanel> createState() => _SearchPanelState();
}

class LibraryFinder extends ChangeNotifier {
  String _query = '';

  String get query => _query;

  void find(String query) {
    _query = query;
    notifyListeners();
  }
}

class _Group {
  _Group(SearchGroup g)
    : source = g.source,
      label = g.label,
      status = g.status,
      detail = g.detail,
      tracks = [...g.tracks],
      more = g.more;

  final String source;
  final String label;
  final SearchGroupStatus status;
  final String detail;
  final List<Track> tracks;
  bool more;
  int page = 0;
  bool loading = false;

  bool get flat => source.isEmpty;

  int get pageSize => source == 'library' || flat ? _libraryPage : _remotePage;

  String? get note => switch (status) {
    SearchGroupStatus.SEARCH_GROUP_STATUS_TIMED_OUT => "didn't answer in time",
    SearchGroupStatus.SEARCH_GROUP_STATUS_UNAVAILABLE => detail,
    SearchGroupStatus.SEARCH_GROUP_STATUS_FAILED => 'search failed',
    _ => tracks.isEmpty ? 'no matches' : null,
  };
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

class _SearchPanelState extends State<SearchPanel>
    with AutomaticKeepAliveClientMixin {
  static const debounce = Duration(milliseconds: 250);

  final _controller = TextEditingController();
  Timer? _debounce;
  int _generation = 0;
  List<_Group> _groups = const [];
  String? _error;
  final _requesting = <String>{};
  bool _recent = false;
  bool _nonAutoplay = false;
  bool _searching = false;
  String? _queued;
  bool _refreshWhenLive = false;

  SearchFilter get _filter => _recent
      ? SearchFilter.SEARCH_FILTER_RECENTLY_ADDED
      : SearchFilter.SEARCH_FILTER_UNSPECIFIED;

  @override
  void didUpdateWidget(SearchPanel old) {
    super.didUpdateWidget(old);
    if (old.finder != widget.finder) {
      old.finder?.removeListener(_find);
      widget.finder?.addListener(_find);
    }
    final active = _groups.isNotEmpty || _searching;
    if (old.sources != widget.sources && active) _refreshWhenLive = true;
    if (_refreshWhenLive && widget.enabled) {
      _refreshWhenLive = false;
      _debounce?.cancel();
      _search(_controller.text);
    }
  }

  @override
  void initState() {
    super.initState();
    widget.finder?.addListener(_find);
  }

  @override
  void dispose() {
    widget.finder?.removeListener(_find);
    _debounce?.cancel();
    _controller.dispose();
    super.dispose();
  }

  void _find() {
    final query = widget.finder!.query;
    _controller.text = query;
    _debounce?.cancel();
    if (_recent) setState(() => _recent = false);
    _search(query);
  }

  void _onChanged(String text) {
    _generation++;
    _queued = null;
    _debounce?.cancel();
    _debounce = Timer(debounce, () => _search(text));
  }

  Future<void> _search(String text) async {
    final generation = ++_generation;
    if (text.trim().isEmpty && !_recent) {
      _queued = null;
      setState(() {
        _groups = const [];
        _error = null;
      });
      return;
    }
    if (_searching) {
      _queued = text;
      return;
    }
    _searching = true;
    try {
      final res = await widget.send(
        Command(
          search: Search(
            query: text,
            merged: true,
            filter: _recent ? _filter : null,
          ),
        ),
      );
      if (!mounted || generation != _generation) return;
      final seen = <String>{};
      setState(() {
        _groups = [
          for (final g in groupsOf(res.search))
            _Group(g)..tracks.retainWhere((t) => seen.add(_key(t))),
        ];
        _error = null;
      });
    } catch (e) {
      if (e is Disconnected) _refreshWhenLive = true;
      if (!mounted || generation != _generation) return;
      setState(() {
        _groups = const [];
        _error = '$e';
      });
    } finally {
      _searching = false;
      final next = _queued;
      _queued = null;
      if (next != null && mounted) unawaited(_search(next));
    }
  }

  Set<String> get _shown => {
    for (final g in _groups)
      for (final t in g.tracks) _key(t),
  };

  Future<void> _more(_Group g) async {
    if (_searching) return;
    final generation = _generation;
    setState(() => g.loading = true);
    try {
      final res = await widget.send(
        Command(
          search: Search(
            query: _controller.text,
            source: g.flat ? null : g.source,
            page: g.page + 1,
            pageSize: g.pageSize,
            filter: (g.source == 'library' || g.flat) && _recent
                ? _filter
                : null,
          ),
        ),
      );
      if (!mounted || generation != _generation || !_groups.contains(g)) {
        return;
      }
      final next = groupsOf(res.search).first;
      final offset = (g.page + 1) * g.pageSize;
      setState(() {
        g.page++;
        if (g.source == 'library') {
          final incoming = {for (final t in next.tracks) _key(t): t};
          for (final other in _groups.where((o) => o != g)) {
            other.tracks.removeWhere((t) {
              final lib = incoming[_key(t)];
              if (lib == null) return false;
              if (lib.artUrl.isEmpty) lib.artUrl = t.artUrl;
              lib.alsoOn.addAll(t.alsoOn.where((s) => !lib.alsoOn.contains(s)));
              return true;
            });
          }
        }
        final shown = _shown;
        g.tracks.addAll(next.tracks.where((t) => shown.add(_key(t))));
        g.more = g.flat
            ? res.search.total > offset + res.search.tracks.length
            : next.more;
        g.loading = false;
      });
    } catch (e) {
      if (!mounted || generation != _generation) return;
      setState(() => g.loading = false);
      showToast(
        context,
        ToastData('Could not load more: $e', kind: ToastKind.error),
      );
    }
  }

  static String _key(Track t) => '${t.ref.source}/${t.ref.id}';

  Future<void> _request(Track t) async {
    final key = _key(t);
    setState(() => _requesting.add(key));
    final messenger = ScaffoldMessenger.of(context);
    ToastData toast;
    try {
      await widget.send(
        Command(
          request: Request(
            track: t.ref,
            nonAutoplay: _nonAutoplay ? true : null,
          ),
        ),
      );
      toast = ToastData('Requested ${t.title}');
    } on CommandError catch (e) {
      toast = ToastData(switch (e.error.code) {
        ErrorCode.ERROR_CODE_QUOTA => 'Request limit reached',
        ErrorCode.ERROR_CODE_BANNED => "You can't request right now",
        _ => 'Could not request ${t.title}: $e',
      }, kind: ToastKind.error);
    } catch (_) {
      toast = ToastData(
        'Lost the connection; check the queue before requesting ${t.title} again',
        kind: ToastKind.error,
      );
    }
    if (!mounted) return;
    setState(() => _requesting.remove(key));
    toastVia(messenger, toast);
  }

  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: TextField(
            key: const Key('search'),
            controller: _controller,
            enabled: widget.enabled,
            decoration: const InputDecoration(
              labelText: 'Search',
              prefixIcon: Icon(Icons.search),
            ),
            onChanged: _onChanged,
            onSubmitted: (text) {
              _debounce?.cancel();
              _search(text);
            },
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: Wrap(
            spacing: 8,
            children: [
              FilterChip(
                key: const Key('filter-recent'),
                label: const Text('Recently added'),
                selected: _recent,
                onSelected: widget.enabled
                    ? (v) {
                        _debounce?.cancel();
                        setState(() => _recent = v);
                        _search(_controller.text);
                      }
                    : null,
              ),
              FilterChip(
                key: const Key('non-autoplay'),
                label: const Text('Keep my requests out of background play'),
                selected: _nonAutoplay,
                onSelected: (v) => setState(() => _nonAutoplay = v),
              ),
            ],
          ),
        ),
        if (_error != null)
          ListTile(
            title: Text(
              _error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
        for (final g in _groups) ..._group(g),
      ],
    );
  }

  Iterable<Widget> _group(_Group g) sync* {
    if (_groups.length > 1 || g.note != null) {
      yield ListTile(
        key: ValueKey('group-${g.flat ? 'library' : g.source}'),
        dense: true,
        title: Text(g.label, style: Theme.of(context).textTheme.titleSmall),
        subtitle: g.note == null ? null : Text(g.note!),
      );
    }
    for (final t in g.tracks) {
      yield _result(t);
    }
    if (g.more) {
      yield Align(
        alignment: Alignment.centerLeft,
        child: TextButton(
          key: ValueKey('more-${g.flat ? 'library' : g.source}'),
          onPressed: widget.enabled && !g.loading && !_searching
              ? () => _more(g)
              : null,
          child: Text('More from ${g.label}'),
        ),
      );
    }
  }

  Widget _result(Track t) {
    final key = _key(t);
    final also = t.alsoOn.isEmpty ? '' : ' · also on ${t.alsoOn.join(', ')}';
    return ListTile(
      key: ValueKey('result-$key'),
      dense: true,
      title: Text(t.title),
      subtitle: Text('${describeTrack(t)}$also'),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          ?SourceLink.of(t),
          FilledButton(
            onPressed: widget.enabled && !_requesting.contains(key)
                ? () => _request(t)
                : null,
            child: const Text('Request'),
          ),
        ],
      ),
    );
  }
}
