import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../net/room_connection.dart';
import '../../protocol/protocol.dart';
import 'queue_view.dart';

class SearchPanel extends StatefulWidget {
  const SearchPanel({
    super.key,
    required this.send,
    this.enabled = true,
    this.spotify = false,
  });

  final Future<Result> Function(Command) send;
  final bool enabled;

  final bool spotify;

  @override
  State<SearchPanel> createState() => _SearchPanelState();
}

class _SearchPanelState extends State<SearchPanel>
    with AutomaticKeepAliveClientMixin {
  static const debounce = Duration(milliseconds: 250);

  final _controller = TextEditingController();
  Timer? _debounce;
  int _generation = 0;
  List<Track> _results = const [];
  String? _error;
  final _requesting = <String>{};
  String _source = '';

  String get _activeSource => widget.spotify ? _source : '';

  @override
  void didUpdateWidget(SearchPanel old) {
    super.didUpdateWidget(old);
    if (old.spotify && !widget.spotify && _source.isNotEmpty) {
      _switchSource('');
    }
  }

  void _switchSource(String source) {
    _debounce?.cancel();
    setState(() {
      _source = source;
      _results = const [];
      _error = null;
    });
    _search(_controller.text);
  }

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
    if (text.trim().isEmpty) {
      setState(() {
        _results = const [];
        _error = null;
      });
      return;
    }
    try {
      final res = await widget.send(
        Command(
          search: Search(
            query: text,
            pageSize: _activeSource.isEmpty ? 20 : 10,
            source: _activeSource,
          ),
        ),
      );
      if (!mounted || generation != _generation) return;
      setState(() {
        _results = res.search.tracks;
        _error = null;
      });
    } catch (e) {
      if (!mounted || generation != _generation) return;
      setState(() {
        _results = const [];
        _error = '$e';
      });
    }
  }

  Future<void> _request(Track t) async {
    final key = '${t.ref.source}/${t.ref.id}';
    setState(() => _requesting.add(key));
    final messenger = ScaffoldMessenger.of(context);
    String message;
    try {
      await widget.send(Command(request: Request(track: t.ref)));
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
        if (widget.spotify)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: SegmentedButton<String>(
              key: const Key('search-source'),
              segments: const [
                ButtonSegment(
                  value: '',
                  icon: Icon(Icons.library_music),
                  label: Text('Library'),
                ),
                ButtonSegment(
                  value: 'spotify',
                  icon: Icon(Icons.music_note),
                  label: Text('Spotify'),
                ),
              ],
              selected: {_activeSource},
              onSelectionChanged: (s) => _switchSource(s.single),
            ),
          ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: TextField(
            key: const Key('search'),
            controller: _controller,
            enabled: widget.enabled,
            decoration: InputDecoration(
              labelText: _activeSource.isEmpty
                  ? 'Search the library'
                  : 'Search Spotify',
              prefixIcon: const Icon(Icons.search),
            ),
            onChanged: _onChanged,
            onSubmitted: (text) {
              _debounce?.cancel();
              _search(text);
            },
          ),
        ),
        if (_error != null)
          ListTile(
            title: Text(
              _error!,
              style: const TextStyle(color: Colors.redAccent),
            ),
          ),
        for (final t in _results)
          ListTile(
            key: ValueKey('result-${t.ref.source}/${t.ref.id}'),
            dense: true,
            title: Text(t.title),
            subtitle: Text(describeTrack(t)),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                ?SourceLink.of(t),
                FilledButton(
                  onPressed:
                      widget.enabled &&
                          !_requesting.contains('${t.ref.source}/${t.ref.id}')
                      ? () => _request(t)
                      : null,
                  child: const Text('Request'),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
