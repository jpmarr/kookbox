import 'package:clock/clock.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../state/api.dart';
import '../../state/providers.dart';

Future<void> showSpotifySettings(BuildContext context, String roomId) =>
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => SpotifySettingsSheet(roomId: roomId),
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
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          key: const Key('spotify-link-result'),
          content: Text(spotifyLinkMessage(widget.result)),
        ),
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
  const SpotifySettingsSheet({super.key, required this.roomId});

  final String roomId;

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

  KookboxApi get _api => ref.read(apiProvider);
  bool get _owner => ref.read(sessionProvider).serverOwner;

  @override
  void initState() {
    super.initState();
    _load();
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
      if (status?.linked ?? false) await _loadDevices();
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
              const Text(
                'Spotify is switched off on this server. The host can turn it '
                'on with KOOKBOX_SPOTIFY_CLIENT_ID.',
              )
            else if (room != null) ...[
              if (_status case final status?) ..._account(status),
              ..._roomSettings(room),
            ],
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  _error!,
                  key: const Key('spotify-error'),
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
          ],
        ),
      ),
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
          'Spotify sends you back to ${Uri.parse(s.redirectUri).origin}, so '
          'open Kookbox there to link it.',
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
