import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../domain/tag_edit.dart';
import '../../protocol/protocol.dart';
import '../../state/api.dart';
import '../../state/providers.dart';

Future<void> showSpotifyImport(
  BuildContext context, {
  Future<Result> Function(Command)? send,
}) => showModalBottomSheet<void>(
  context: context,
  showDragHandle: true,
  isScrollControlled: true,
  builder: (_) => SpotifyImportSheet(send: send),
);

String importSummary(PlaylistImport i) {
  final parts = [
    'Added ${i.added}',
    if (i.existing > 0) '${i.existing} already in the library',
    if (i.skipped > 0) '${i.skipped} skipped',
    if (i.untagged > 0) "${i.untagged} couldn't take every tag",
  ];
  return '${parts.join(', ')}.';
}

String importOutcome(PlaylistImport i) => switch (i.state) {
  PlaylistImportState.done => 'Imported. ${importSummary(i)}',
  PlaylistImportState.cancelled => 'Stopped. ${importSummary(i)}',
  PlaylistImportState.failed => '${i.error}. ${importSummary(i)}',
  PlaylistImportState.running ||
  PlaylistImportState.idle => 'Still importing in the background.',
};

/// Starts adding the rest of a library album from Spotify and waits for that import to finish.
Future<PlaylistImport> importSpotifyAlbum(
  KookboxApi api,
  String albumId,
) async {
  var job = await api.importSpotifyAlbum(albumId);
  while (job.running) {
    await Future<void>.delayed(const Duration(seconds: 1));
    final next = await api.spotifyImport();
    if (next.id != job.id) break;
    job = next;
  }
  return job;
}

/// Imports one of the linked account's Spotify playlists into the library, tagging its tracks.
class SpotifyImportSheet extends ConsumerStatefulWidget {
  const SpotifyImportSheet({super.key, this.send});

  /// Lists the library's tags to choose from; without it, only new tags can be typed.
  final Future<Result> Function(Command)? send;

  @override
  ConsumerState<SpotifyImportSheet> createState() => _SpotifyImportSheetState();
}

class _SpotifyImportSheetState extends ConsumerState<SpotifyImportSheet> {
  final _link = TextEditingController();
  final _newTag = TextEditingController();
  final List<SpotifyPlaylist> _playlists = [];
  var _more = false;
  var _next = 0;
  var _loadingPlaylists = true;
  String? _selected;
  List<String> _knownTags = const [];
  final Set<String> _tags = {};
  PlaylistImport? _import;
  Timer? _poll;
  var _polling = false;
  var _busy = false;
  String? _error;

  KookboxApi get _api => ref.read(apiProvider);

  @override
  void initState() {
    super.initState();
    _link.addListener(() => setState(() {}));
    _start();
  }

  @override
  void dispose() {
    _poll?.cancel();
    _link.dispose();
    _newTag.dispose();
    super.dispose();
  }

  Future<void> _start() async {
    try {
      final current = await _api.spotifyImport();
      if (!mounted) return;
      if (current.running) {
        _track(current);
      }
    } catch (_) {}
    if (!mounted) return;
    await Future.wait([_loadPlaylists(), _loadTags()]);
  }

  Future<void> _loadPlaylists() async {
    setState(() => _loadingPlaylists = true);
    try {
      final page = await _api.spotifyPlaylists(offset: _next);
      if (!mounted) return;
      setState(() {
        _playlists.addAll(page.playlists);
        _more = page.more && page.next > _next;
        _next = page.next;
      });
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _loadingPlaylists = false);
    }
  }

  Future<void> _loadTags() async {
    final send = widget.send;
    if (send == null) return;
    try {
      final res = await send(Command(listTags: ListTags()));
      if (!mounted) return;
      setState(
        () => _knownTags = {
          for (final t in res.listTags.tags) t.name,
          ..._knownTags,
        }.toList(),
      );
    } catch (_) {}
  }

  void _track(PlaylistImport i) {
    setState(() => _import = i);
    _poll?.cancel();
    if (!i.running) return;
    _poll = Timer.periodic(const Duration(seconds: 1), (poll) async {
      if (_polling) return;
      _polling = true;
      try {
        final next = await _api.spotifyImport();
        if (!mounted || !poll.isActive || next.id != i.id) return;
        setState(() => _import = next);
        if (!next.running) poll.cancel();
      } catch (_) {
      } finally {
        _polling = false;
      }
    });
  }

  String? get _target {
    final link = _link.text.trim();
    return link.isNotEmpty ? link : _selected;
  }

  void _addTag() {
    final name = slugify(_newTag.text);
    if (name.isEmpty) return;
    _newTag.clear();
    setState(() {
      if (!_knownTags.contains(name)) _knownTags = [..._knownTags, name];
      _tags.add(name);
    });
  }

  Future<void> _run(Future<void> Function() action) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _importNow() => _run(() async {
    _addTag();
    final tags = _tags.toList()..sort();
    final started = await _api.importSpotifyPlaylist(_target!, tags);
    if (mounted) _track(started);
  });

  Future<void> _cancel(int id) => _run(() async {
    _poll?.cancel();
    await _api.cancelSpotifyImport(id);
    final now = await _api.spotifyImport();
    if (mounted) _track(now);
  });

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final current = _import;
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Import a Spotify playlist', style: text.titleLarge),
              const SizedBox(height: 8),
              if (current != null && current.state != PlaylistImportState.idle)
                ..._progress(current)
              else
                ..._chooser(),
              if (_error case final error?)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    error,
                    key: const Key('spotify-import-error'),
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _chooser() {
    final text = Theme.of(context).textTheme;
    final linkTyped = _link.text.trim().isNotEmpty;
    return [
      const Text(
        'Every track joins the library with filler on, ready for background '
        'play. Spotify only shares playlists this account owns or '
        'collaborates on.',
      ),
      const SizedBox(height: 12),
      ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * .35,
        ),
        child: ListView(
          key: const Key('spotify-playlists'),
          shrinkWrap: true,
          children: [
            for (final p in _playlists) _playlistTile(p, linkTyped),
            if (_loadingPlaylists)
              const Padding(
                padding: EdgeInsets.all(12),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_more)
              TextButton(
                key: const Key('spotify-playlists-more'),
                onPressed: _loadPlaylists,
                child: const Text('Show more playlists'),
              )
            else if (_playlists.isEmpty)
              const ListTile(title: Text('This account has no playlists.')),
          ],
        ),
      ),
      const SizedBox(height: 8),
      TextField(
        key: const Key('spotify-import-link'),
        controller: _link,
        autocorrect: false,
        enableSuggestions: false,
        decoration: const InputDecoration(
          labelText: 'Or paste a playlist link',
          helperText: 'open.spotify.com/playlist/…',
        ),
      ),
      const SizedBox(height: 16),
      Text('Tag every track', style: text.titleSmall),
      const SizedBox(height: 4),
      Wrap(
        spacing: 8,
        runSpacing: 6,
        children: [
          for (final name in _knownTags)
            FilterChip(
              key: Key('spotify-import-tag-$name'),
              label: Text(name),
              selected: _tags.contains(name),
              onSelected: _busy
                  ? null
                  : (on) => setState(
                      () => on ? _tags.add(name) : _tags.remove(name),
                    ),
            ),
        ],
      ),
      TextField(
        key: const Key('spotify-import-new-tag'),
        controller: _newTag,
        decoration: InputDecoration(
          labelText: 'New tag',
          helperText: 'Lowercase letters, digits and dashes',
          suffixIcon: IconButton(
            tooltip: 'Add tag',
            icon: const Icon(Icons.add),
            onPressed: _addTag,
          ),
        ),
        onSubmitted: (_) => _addTag(),
      ),
      const SizedBox(height: 16),
      Row(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Close'),
          ),
          const SizedBox(width: 8),
          FilledButton(
            key: const Key('spotify-import-start'),
            onPressed: _busy || _target == null ? null : _importNow,
            child: const Text('Import'),
          ),
        ],
      ),
    ];
  }

  Widget _playlistTile(SpotifyPlaylist p, bool linkTyped) {
    final tracks = p.tracks == 1 ? '1 track' : '${p.tracks} tracks';
    return ListTile(
      key: Key('spotify-playlist-${p.id}'),
      contentPadding: EdgeInsets.zero,
      enabled: p.importable && !linkTyped && !_busy,
      selected: p.importable && !linkTyped && _selected == p.id,
      leading: Icon(
        p.importable
            ? (_selected == p.id && !linkTyped
                  ? Icons.radio_button_checked
                  : Icons.radio_button_unchecked)
            : Icons.lock_outline,
      ),
      title: Text(p.name, maxLines: 1, overflow: TextOverflow.ellipsis),
      trailing: IconButton(
        key: Key('spotify-playlist-open-${p.id}'),
        tooltip: 'Open in Spotify',
        icon: const Icon(Icons.open_in_new),
        onPressed: () => ref
            .read(browserProvider)
            .openExternal('https://open.spotify.com/playlist/${p.id}'),
      ),
      subtitle: Text(
        p.importable
            ? (p.collaborative ? '$tracks · collaborative' : tracks)
            : "$tracks · by ${p.owner}. Spotify won't share it; add its "
                  'songs to a playlist of your own to import them.',
      ),
      onTap: () => setState(() => _selected = p.id),
    );
  }

  List<Widget> _progress(PlaylistImport i) {
    final text = Theme.of(context).textTheme;
    final total = i.total > 0 ? i.total : null;
    final finished = !i.running;
    return [
      Text(i.playlist, style: text.titleMedium),
      if (i.tags.isNotEmpty)
        Text('Tagging ${i.tags.join(', ')}', style: text.bodySmall),
      const SizedBox(height: 12),
      LinearProgressIndicator(
        key: const Key('spotify-import-progress'),
        value: finished
            ? 1
            : total == null
            ? null
            : (i.done / total).clamp(0.0, 1.0),
      ),
      const SizedBox(height: 8),
      Text(
        i.running
            ? total == null
                  ? 'Read ${i.done} tracks so far'
                  : 'Read ${i.done} of $total tracks'
            : importOutcome(i),
        key: const Key('spotify-import-summary'),
      ),
      const SizedBox(height: 16),
      Row(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          if (i.running)
            OutlinedButton(
              key: const Key('spotify-import-cancel'),
              onPressed: _busy ? null : () => _cancel(i.id),
              child: const Text('Stop'),
            )
          else ...[
            TextButton(
              key: const Key('spotify-import-another'),
              onPressed: () => setState(() {
                _import = null;
                _link.clear();
                _selected = null;
              }),
              child: const Text('Import another'),
            ),
            const SizedBox(width: 8),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Done'),
            ),
          ],
        ],
      ),
    ];
  }
}
