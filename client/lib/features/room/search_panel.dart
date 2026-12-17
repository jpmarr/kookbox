import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../net/room_connection.dart';
import '../../protocol/protocol.dart';
import 'queue_view.dart';

const _libraryPage = 20;
const _remotePage = 10;

class SearchPanel extends StatefulWidget {
  const SearchPanel({super.key, required this.send, this.enabled = true});

  final Future<Result> Function(Command) send;
  final bool enabled;

  @override
  State<SearchPanel> createState() => _SearchPanelState();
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

  int get pageSize => source == 'library' ? _libraryPage : _remotePage;

  String? get note => switch (status) {
    SearchGroupStatus.SEARCH_GROUP_STATUS_TIMED_OUT => "didn't answer in time",
    SearchGroupStatus.SEARCH_GROUP_STATUS_UNAVAILABLE => detail,
    SearchGroupStatus.SEARCH_GROUP_STATUS_FAILED => 'search failed',
    _ => tracks.isEmpty ? 'no matches' : null,
  };
}

/// Groups a result, treating a server without merged search as one library group.
List<SearchGroup> groupsOf(SearchResult r) => r.groups.isNotEmpty
    ? r.groups
    : [
        SearchGroup(
          source: 'library',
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

  SearchFilter get _filter => _recent
      ? SearchFilter.SEARCH_FILTER_RECENTLY_ADDED
      : SearchFilter.SEARCH_FILTER_UNSPECIFIED;

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    super.dispose();
  }

  void _onChanged(String text) {
    _generation++;
    _debounce?.cancel();
    _debounce = Timer(debounce, () => _search(text));
  }

  Future<void> _search(String text) async {
    final generation = ++_generation;
    if (text.trim().isEmpty && !_recent) {
      setState(() {
        _groups = const [];
        _error = null;
      });
      return;
    }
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
      setState(() {
        _groups = groupsOf(res.search).map(_Group.new).toList();
        _error = null;
      });
    } catch (e) {
      if (!mounted || generation != _generation) return;
      setState(() {
        _groups = const [];
        _error = '$e';
      });
    }
  }

  Future<void> _more(_Group g) async {
    final generation = _generation;
    setState(() => g.loading = true);
    try {
      final res = await widget.send(
        Command(
          search: Search(
            query: _controller.text,
            source: g.source,
            page: g.page + 1,
            pageSize: g.pageSize,
            filter: g.source == 'library' && _recent ? _filter : null,
          ),
        ),
      );
      if (!mounted || generation != _generation) return;
      final next = groupsOf(res.search).first;
      setState(() {
        g.page++;
        g.tracks.addAll(next.tracks);
        g.more = next.more;
        g.loading = false;
      });
    } catch (e) {
      if (!mounted || generation != _generation) return;
      setState(() => g.loading = false);
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Could not load more: $e')));
    }
  }

  Future<void> _request(Track t) async {
    final key = '${t.ref.source}/${t.ref.id}';
    setState(() => _requesting.add(key));
    final messenger = ScaffoldMessenger.of(context);
    String message;
    try {
      await widget.send(
        Command(
          request: Request(
            track: t.ref,
            nonAutoplay: _nonAutoplay ? true : null,
          ),
        ),
      );
      message = 'Requested ${t.title}';
    } on CommandError catch (e) {
      message = 'Could not request ${t.title}: $e';
    } catch (_) {
      message =
          'Lost the connection; check the queue before requesting ${t.title} again';
    }
    if (!mounted) return;
    setState(() => _requesting.remove(key));
    messenger.showSnackBar(SnackBar(content: Text(message)));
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
              style: const TextStyle(color: Colors.redAccent),
            ),
          ),
        for (final g in _groups) ..._group(g),
      ],
    );
  }

  Iterable<Widget> _group(_Group g) sync* {
    if (_groups.length > 1 || g.note != null) {
      yield ListTile(
        key: ValueKey('group-${g.source}'),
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
          key: ValueKey('more-${g.source}'),
          onPressed: widget.enabled && !g.loading ? () => _more(g) : null,
          child: Text('More from ${g.label}'),
        ),
      );
    }
  }

  Widget _result(Track t) {
    final key = '${t.ref.source}/${t.ref.id}';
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
