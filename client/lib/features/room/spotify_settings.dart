import 'package:clock/clock.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../protocol/protocol.dart';
import '../../state/api.dart';
import '../../state/providers.dart';
import '../../skin/skin.dart';
import '../../skin/skin_scope.dart';
import 'spotify_import_sheet.dart';

Future<void> showSpotifySettings(
  BuildContext context,
  String roomId, {
  Future<Result> Function(Command)? send,
}) => showModalBottomSheet<void>(
  context: context,
  showDragHandle: true,
  isScrollControlled: true,
  builder: (_) => SpotifySettingsSheet(roomId: roomId, send: send),
);

String spotifyLinkMessage(String result) => switch (result) {
  'linked' =>
    'Spotify is linked. Choose a device for this room in the Spotify settings.',
  'expired' =>
    'That Spotify link attempt expired. Try again from the Spotify settings.',
  'scope' => "Spotify didn't grant the playback permissions Kookbox needs. Try linking again.",
  'denied' => 'Spotify linking was cancelled.',
  _ => 'Linking Spotify failed. Try again from the Spotify settings.',
};

/// Shows how linking went after Spotify sends the owner back, then drops the result from the address.
class SpotifyLinkResult extends StatefulWidget {
  const SpotifyLinkResult({
    super.key,
    required this.roomId,
    required this.result,
    required this.child,
  });

  final String roomId;
  final String result;
  final Widget child;

  @override
  State<SpotifyLinkResult> createState() => _SpotifyLinkResultState();
}

class _SpotifyLinkResultState extends State<SpotifyLinkResult> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      showToast(
        context,
        ToastData(spotifyLinkMessage(widget.result)),
        key: const Key('spotify-link-result'),
      );
      final router = GoRouter.of(context);
      Router.neglect(
        context,
        () => router.go('/room/${Uri.encodeComponent(widget.roomId)}'),
      );
    });
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class SpotifySettingsSheet extends ConsumerStatefulWidget {
  const SpotifySettingsSheet({super.key, required this.roomId, this.send});

  final String roomId;
  final Future<Result> Function(Command)? send;

  @override
  ConsumerState<SpotifySettingsSheet> createState() =>
      _SpotifySettingsSheetState();
}

class _SpotifySettingsSheetState extends ConsumerState<SpotifySettingsSheet> {
  SpotifyStatus? _status;
  RoomSpotify? _room;
  List<SpotifyDevice>? _devices;
  bool _loaded = false;
  bool _busy = false;
  String? _error;
  bool _editingClient = false;
  final _clientId = TextEditingController();

  static final _clientIdPattern = RegExp(r'^[0-9a-fA-F]{32}$');

  KookboxApi get _api => ref.read(apiProvider);
  bool get _owner => ref.read(sessionProvider).serverOwner;

  @override
  void initState() {
    super.initState();
    _clientId.addListener(() => setState(() {}));
    _load();
  }

  @override
  void dispose() {
    _clientId.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final room = await _api.roomSpotify(widget.roomId);
      final status = _owner && room != null ? await _api.spotifyStatus() : null;
      if (!mounted) return;
      setState(() {
        _room = room;
        _status = status;
        _loaded = true;
        _error = null;
      });
      if (status != null && status.configured && status.linked) {
        await _loadDevices();
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _loaded = true;
          _error = 'Loading Spotify settings failed: $e';
        });
      }
    }
  }

  Future<void> _loadDevices() async {
    try {
      final devices = await _api.spotifyDevices(widget.roomId);
      if (mounted) setState(() => _devices = devices);
    } catch (e) {
      if (mounted) {
        setState(() => _error = 'Listing Spotify devices failed: $e');
      }
    }
  }

  Future<void> _act(Future<void> Function() action) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
      if (!mounted) return;
      ref.invalidate(roomSpotifyProvider(widget.roomId));
      await _load();
    } catch (e) {
      if (!mounted) return;
      ref.invalidate(roomSpotifyProvider(widget.roomId));
      await _load();
      if (mounted) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _link() async {
    setState(() => _busy = true);
    try {
      final url = await _api.beginSpotifyLink();
      ref.read(browserProvider).navigate(url);
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = '$e';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final room = _room;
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
              Text('Spotify', style: text.titleLarge),
              const SizedBox(height: 12),
              if (!_loaded)
                const Center(child: CircularProgressIndicator())
              else if (room == null && _error == null)
                const Text('Spotify is switched off on this server.')
              else if (_status case final status? when !status.configured)
                ..._setup(status)
              else if (room != null) ...[
                if (_status case final status?) ...[
                  _app(status),
                  ..._account(status),
                ],
                ..._roomSettings(room),
              ],
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    _error!,
                    key: const Key('spotify-error'),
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

  Future<void> _saveClientId(SpotifyStatus s, String id) async {
    if (s.linked && !await _confirmUnlink(id.isEmpty)) return;
    await _act(() => _api.setSpotifyClientId(id));
    if (mounted && _error == null) {
      _clientId.clear();
      setState(() => _editingClient = false);
    }
  }

  Future<bool> _confirmUnlink(bool removing) async =>
      await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(
            removing ? 'Remove the Spotify app?' : 'Change the Spotify app?',
          ),
          content: const Text(
            'This disconnects Spotify and turns it off in every room.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              key: const Key('confirm'),
              onPressed: () => Navigator.pop(context, true),
              child: Text(removing ? 'Remove' : 'Change'),
            ),
          ],
        ),
      ) ??
      false;

  Widget _clientIdField(SpotifyStatus s) {
    final value = _clientId.text.trim();
    final valid = _clientIdPattern.hasMatch(value);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: TextField(
            key: const Key('spotify-client-id'),
            controller: _clientId,
            autocorrect: false,
            enableSuggestions: false,
            decoration: InputDecoration(
              labelText: 'Client ID',
              helperText: "On your app's Settings page",
              errorText: value.isEmpty || valid
                  ? null
                  : 'A client ID is 32 letters and digits',
            ),
            onSubmitted: valid && !_busy
                ? (_) => _saveClientId(s, value)
                : null,
          ),
        ),
        const SizedBox(width: 8),
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: FilledButton(
            key: const Key('spotify-client-save'),
            onPressed: _busy || !valid ? null : () => _saveClientId(s, value),
            child: const Text('Save'),
          ),
        ),
      ],
    );
  }

  List<Widget> _setup(SpotifyStatus s) {
    final text = Theme.of(context).textTheme;
    Widget step(int n, String title, List<Widget> body) => Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CircleAvatar(radius: 12, child: Text('$n', style: text.labelMedium)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: text.titleSmall),
                const SizedBox(height: 4),
                ...body,
              ],
            ),
          ),
        ],
      ),
    );
    return [
      Text(
        'Spotify plays on your own Spotify app or speaker, and needs Spotify '
        'Premium. Kookbox connects through a Spotify app that you register; '
        'it takes a couple of minutes.',
        key: const Key('spotify-setup'),
      ),
      const SizedBox(height: 16),
      step(1, 'Create an app just for Kookbox', [
        const Text(
          'In the Spotify developer dashboard, create a new app. Use a new '
          'one: an app used elsewhere keeps every permission it was ever '
          'given.',
        ),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            icon: const Icon(Icons.open_in_new),
            label: const Text('Open the dashboard'),
            onPressed: () => ref
                .read(browserProvider)
                .openExternal('https://developer.spotify.com/dashboard'),
          ),
        ),
      ]),
      step(2, 'Add this redirect URI', [
        Row(
          children: [
            Expanded(
              child: SelectableText(
                s.redirectUri,
                key: const Key('spotify-redirect-uri'),
                style: const TextStyle(fontFamily: 'monospace'),
              ),
            ),
            IconButton(
              key: const Key('spotify-copy-redirect'),
              tooltip: 'Copy',
              icon: const Icon(Icons.copy),
              onPressed: () async {
                var copied = true;
                try {
                  await Clipboard.setData(ClipboardData(text: s.redirectUri));
                } catch (_) {
                  copied = false;
                }
                if (!mounted) return;
                showToast(
                  context,
                  ToastData(
                    copied ? 'Redirect URI copied' : "This browser won't copy here; select the redirect URI and copy it.",
                    kind: copied ? ToastKind.info : ToastKind.error,
                  ),
                );
              },
            ),
          ],
        ),
        const Text(
          'Under "Which API/SDKs are you planning to use?", tick '
          'Web API, then save the app.',
        ),
      ]),
      step(3, 'Paste the client ID', [_clientIdField(s)]),
    ];
  }

  Widget _app(SpotifyStatus s) {
    final text = Theme.of(context).textTheme;
    return Column(
      key: const Key('spotify-app'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.apps),
          title: const Text('Spotify app'),
          subtitle: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SelectableText(
                s.clientId,
                style: const TextStyle(fontFamily: 'monospace'),
              ),
              if (s.clientIdFromEnv)
                Text(
                  'Set by KOOKBOX_SPOTIFY_CLIENT_ID on the server',
                  key: const Key('spotify-client-env'),
                  style: text.bodySmall,
                ),
            ],
          ),
          trailing: s.clientIdFromEnv || _editingClient
              ? null
              : Wrap(
                  children: [
                    TextButton(
                      key: const Key('spotify-client-change'),
                      onPressed: _busy
                          ? null
                          : () => setState(() => _editingClient = true),
                      child: const Text('Change'),
                    ),
                    TextButton(
                      key: const Key('spotify-client-remove'),
                      onPressed: _busy ? null : () => _saveClientId(s, ''),
                      child: const Text('Remove'),
                    ),
                  ],
                ),
        ),
        if (_editingClient) ...[
          _clientIdField(s),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: () => setState(() {
                _editingClient = false;
                _clientId.clear();
              }),
              child: const Text('Cancel'),
            ),
          ),
        ],
      ],
    );
  }

  List<Widget> _account(SpotifyStatus s) {
    final text = Theme.of(context).textTheme;
    final warn = TextStyle(color: Theme.of(context).colorScheme.error);
    final now = clock.now();
    return [
      Card(
        key: const Key('spotify-terms'),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Spotify developer terms (${s.termsVersion})',
                style: text.titleSmall,
              ),
              const SizedBox(height: 4),
              const Text(
                'Personal, non-commercial use only. Spotify plays on your own '
                'device with hard cuts: no crossfades or mixing with other '
                'music. Not for businesses or venues.',
              ),
              Row(
                children: [
                  TextButton(
                    onPressed: () =>
                        ref.read(browserProvider).openExternal(s.policyUrl),
                    child: const Text('Read the policy'),
                  ),
                  const Spacer(),
                  if (s.termsAcked)
                    const Chip(label: Text('Acknowledged'))
                  else
                    FilledButton(
                      key: const Key('spotify-ack'),
                      onPressed: _busy
                          ? null
                          : () => _act(_api.acknowledgeSpotifyTerms),
                      child: const Text("I've read them"),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
      ListTile(
        contentPadding: EdgeInsets.zero,
        leading: Icon(s.linked ? Icons.link : Icons.link_off),
        title: Text(
          s.relinkNeeded
              ? 'Spotify needs linking again'
              : s.linked
              ? 'Spotify is linked'
              : 'Spotify is not linked',
        ),
        subtitle: s.expiresAt == null
            ? null
            : Text(
                s.expiresSoon(now)
                    ? 'The link expires ${_date(s.expiresAt!)}. Link again before then.'
                    : 'The link lasts until ${_date(s.expiresAt!)}.',
                style: s.expiresSoon(now) ? warn : null,
              ),
      ),
      if (s.extraScopes.isNotEmpty)
        Text(
          'Spotify granted more access than Kookbox asks for '
          '(${s.extraScopes.join(', ')}). Remove the app at '
          'spotify.com/account/apps and link again, or use a dedicated app.',
          key: const Key('spotify-extra-scopes'),
          style: warn,
        ),
      if (s.quotaUntil != null)
        Text(
          'Spotify paused Kookbox until ${_time(s.quotaUntil!)} (quota reached).',
          style: warn,
        ),
      if (!s.linkHere)
        Text(
          'Open Kookbox at ${s.linkFrom} to connect Spotify.',
          key: const Key('spotify-link-elsewhere'),
          style: text.bodySmall,
        ),
      Wrap(
        spacing: 8,
        children: [
          FilledButton.icon(
            key: const Key('spotify-link'),
            icon: const Icon(Icons.music_note),
            label: Text(s.linked ? 'Link again' : 'Connect Spotify'),
            onPressed: _busy || !s.termsAcked || !s.linkHere ? null : _link,
          ),
          if (s.linked)
            OutlinedButton(
              key: const Key('spotify-unlink'),
              onPressed: _busy ? null : () => _act(_api.unlinkSpotify),
              child: const Text('Unlink'),
            ),
        ],
      ),
      if (s.linked && !s.relinkNeeded) ...[
        const SizedBox(height: 8),
        if (s.playlistsGranted)
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(
              key: const Key('spotify-import'),
              icon: const Icon(Icons.playlist_add),
              label: const Text('Import a playlist into the library'),
              onPressed: _busy
                  ? null
                  : () => showSpotifyImport(context, send: widget.send),
            ),
          )
        else
          Text(
            'Link Spotify again to import your playlists into the library.',
            key: const Key('spotify-playlists-relink'),
            style: text.bodySmall,
          ),
      ],
      const Divider(height: 32),
    ];
  }

  List<Widget> _roomSettings(RoomSpotify r) {
    final text = Theme.of(context).textTheme;
    final devices = _devices;
    final linked = _status?.linked ?? false;
    return [
      Text('This room', style: text.titleMedium),
      ListTile(
        key: const Key('spotify-room-state'),
        contentPadding: EdgeInsets.zero,
        leading: Icon(r.available ? Icons.check_circle : Icons.block),
        title: Text(
          r.available ? 'Guests can request Spotify tracks' : 'Spotify is off',
        ),
        subtitle: r.available ? null : Text(r.reason),
      ),
      if (_owner && linked) ...[
        Row(
          children: [
            Expanded(
              child: DropdownButtonFormField<String>(
                key: const Key('spotify-device'),
                initialValue: devices?.any((d) => d.id == r.deviceId) ?? false
                    ? r.deviceId
                    : null,
                decoration: const InputDecoration(
                  labelText: 'Plays on this Connect device',
                ),
                hint: Text(
                  r.deviceName?.isNotEmpty ?? false
                      ? '${r.deviceName} (offline)'
                      : 'Choose a device',
                ),
                items: [
                  for (final d in devices ?? const <SpotifyDevice>[])
                    DropdownMenuItem(
                      value: d.id,
                      child: Text(
                        d.type.isEmpty ? d.name : '${d.name} · ${d.type}',
                      ),
                    ),
                ],
                onChanged: _busy
                    ? null
                    : (id) {
                        final d = devices!.firstWhere((d) => d.id == id);
                        _act(
                          () => _api.setRoomSpotify(widget.roomId, device: d),
                        );
                      },
              ),
            ),
            IconButton(
              tooltip: 'Refresh devices',
              icon: const Icon(Icons.refresh),
              onPressed: _busy ? null : _loadDevices,
            ),
          ],
        ),
        SwitchListTile(
          key: const Key('spotify-enabled'),
          contentPadding: EdgeInsets.zero,
          title: const Text('Use Spotify in this room'),
          subtitle: const Text('One room at a time can use your Spotify.'),
          value: r.enabled ?? false,
          onChanged: _busy || (r.deviceId?.isEmpty ?? true)
              ? null
              : (v) =>
                    _act(() => _api.setRoomSpotify(widget.roomId, enabled: v)),
        ),
      ],
      if (r.canManage)
        SwitchListTile(
          key: const Key('spotify-venue'),
          contentPadding: EdgeInsets.zero,
          title: const Text('Venue or commercial use'),
          subtitle: const Text(
            "Spotify's terms only allow personal use, so this switches "
            'Spotify off in this room.',
          ),
          value: r.venueUse,
          onChanged: _busy
              ? null
              : (v) =>
                    _act(() => _api.setRoomSpotify(widget.roomId, venueUse: v)),
        ),
    ];
  }

  String _date(DateTime t) =>
      MaterialLocalizations.of(context).formatMediumDate(t);

  String _time(DateTime t) =>
      MaterialLocalizations.of(context)
          .formatTimeOfDay(TimeOfDay.fromDateTime(t));
}
