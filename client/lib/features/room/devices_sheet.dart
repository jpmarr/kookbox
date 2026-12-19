import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../platform/browser.dart';
import '../../state/api.dart';
import '../../state/providers.dart';

Future<void> showDevices(BuildContext context) => showModalBottomSheet<void>(
  context: context,
  showDragHandle: true,
  isScrollControlled: true,
  builder: (_) => const DevicesSheet(),
);

const maxPasskeys = 20;

String ago(DateTime? t) {
  if (t == null) return 'never';
  final d = clock.now().difference(t);
  if (d < const Duration(minutes: 1)) return 'just now';
  if (d < const Duration(hours: 1)) return '${d.inMinutes} min ago';
  if (d < const Duration(days: 1)) return '${d.inHours} h ago';
  if (d < const Duration(days: 2)) return 'yesterday';
  return '${d.inDays} days ago';
}

class DevicesSheet extends ConsumerStatefulWidget {
  const DevicesSheet({super.key});

  @override
  ConsumerState<DevicesSheet> createState() => _DevicesSheetState();
}

class _DevicesSheetState extends ConsumerState<DevicesSheet> {
  List<DeviceInfo>? _devices;
  List<PasskeyInfo>? _passkeys;
  PasskeyCeremony? _ceremony;
  String? _error;
  String? _passkeyError;
  bool _busy = false;
  bool _fetching = false;
  bool _atLimit = false;
  int _generation = 0;
  late final Timer _refresh;

  KookboxApi get _api => ref.read(apiProvider);
  bool get _canAdd =>
      ref.read(sessionProvider).passkeys &&
      ref.read(browserProvider).passkeysSupported;

  @override
  void initState() {
    super.initState();
    _load();
    _refresh = Timer.periodic(const Duration(seconds: 5), (_) => _prefetch());
  }

  @override
  void dispose() {
    _refresh.cancel();
    super.dispose();
  }

  bool get _ready => _ceremony?.fresh ?? false;

  Future<void> _load() async {
    try {
      final devices = await _api.devices();
      final passkeys = ref.read(sessionProvider).passkeys
          ? await _api.passkeys()
          : null;
      if (!mounted) return;
      setState(() {
        _devices = devices;
        _passkeys = passkeys;
        _error = null;
        _ceremony = null;
        _generation++;
        _atLimit = (passkeys?.length ?? 0) >= maxPasskeys;
      });
      _prefetch();
    } catch (e) {
      if (mounted) setState(() => _error = 'Loading failed: $e');
    }
  }

  Future<void> _prefetch() async {
    if (!mounted || _fetching || _busy || _atLimit || !_canAdd || _ready) {
      return;
    }
    _fetching = true;
    final generation = _generation;
    try {
      final c = await _api.beginPasskeyRegistration();
      if (mounted && generation == _generation) setState(() => _ceremony = c);
    } on ApiError catch (e) {
      if (mounted && generation == _generation && e.status == 409) {
        setState(() => _atLimit = true);
      }
    } catch (_) {
    } finally {
      _fetching = false;
    }
  }

  Future<void> _addPasskey() async {
    final c = _ceremony;
    if (c == null || !c.fresh) return;
    setState(() {
      _busy = true;
      _passkeyError = null;
      _ceremony = null;
    });
    final browser = ref.read(browserProvider);
    try {
      final credential = await browser.createPasskey(c.options);
      await _api.finishPasskeyRegistration(c, credential, browser.deviceLabel);
      await ref.read(sessionProvider.notifier).refresh();
      await _load();
    } on PasskeyException catch (e) {
      final msg = switch (e.failure) {
        PasskeyFailure.cancelled => null,
        PasskeyFailure.alreadyRegistered =>
          'This device already has a passkey for you.',
        _ => "This browser couldn't make a passkey.",
      };
      if (mounted) setState(() => _passkeyError = msg);
    } catch (e) {
      if (mounted) {
        setState(() => _passkeyError = 'Adding a passkey failed: $e');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
      _prefetch();
    }
  }

  Future<void> _run(Future<void> Function() action, String what) async {
    setState(() => _busy = true);
    try {
      await action();
      await _load();
    } catch (e) {
      if (mounted) setState(() => _error = '$what failed: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
      _prefetch();
    }
  }

  Future<bool> _confirm(String title, String body, String action) async =>
      await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(title),
          content: Text(body),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              key: const Key('confirm'),
              onPressed: () => Navigator.pop(context, true),
              child: Text(action),
            ),
          ],
        ),
      ) ??
      false;

  Future<void> _signOutDevice(DeviceInfo d) async {
    if (!await _confirm(
      'Sign out ${d.label}?',
      'That device will need a new link, QR code or passkey to get back in.',
      'Sign out',
    )) {
      return;
    }
    await _run(() => _api.revokeDevice(d.id), 'Signing out');
  }

  Future<void> _rename(PasskeyInfo p) async {
    final name = await showDialog<String>(
      context: context,
      builder: (_) => _RenameDialog(initial: p.name),
    );
    if (name == null || name.trim().isEmpty) return;
    await _run(() => _api.renamePasskey(p.id, name.trim()), 'Renaming');
  }

  Future<void> _remove(PasskeyInfo p) async {
    if (!await _confirm(
      'Remove ${p.name}?',
      "You won't be able to sign in with it any more. Devices already signed "
          'in stay signed in. Also delete it from your password manager.',
      'Remove',
    )) {
      return;
    }
    await _run(() => _api.removePasskey(p.id), 'Removing');
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final session = ref.watch(sessionProvider);
    final devices = _devices;
    final passkeys = _passkeys;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 0, 8, 16),
        child: ListView(
          shrinkWrap: true,
          children: [
            ListTile(
              title: Text('My devices', style: theme.textTheme.titleLarge),
            ),
            if (_error case final error?)
              ListTile(
                title: Text(
                  error,
                  style: TextStyle(color: theme.colorScheme.error),
                ),
              ),
            if (devices == null && _error == null)
              const Center(child: CircularProgressIndicator()),
            for (final d in devices ?? const <DeviceInfo>[])
              ListTile(
                key: Key('device-${d.id}'),
                leading: const Icon(Icons.devices),
                title: Text(d.label),
                subtitle: Text(
                  d.current ? 'This device' : 'Last seen ${ago(d.lastSeenAt)}',
                ),
                trailing: d.current
                    ? null
                    : IconButton(
                        key: Key('revoke-${d.id}'),
                        tooltip: 'Sign out ${d.label}',
                        icon: const Icon(Icons.logout),
                        onPressed: _busy ? null : () => _signOutDevice(d),
                      ),
              ),
            if (session.passkeys && passkeys != null) ...[
              const Divider(),
              ListTile(
                title: Text('Passkeys', style: theme.textTheme.titleMedium),
                subtitle: const Text(
                  'Sign in on a new phone or laptop without a QR code.',
                ),
              ),
              for (final p in passkeys)
                ListTile(
                  key: Key('passkey-${p.id}'),
                  leading: const Icon(Icons.key),
                  title: Text(p.name),
                  subtitle: Text(
                    p.otherAddress != null
                        ? "Made for ${p.otherAddress} · can't sign in here"
                        : p.lastUsedAt == null
                        ? 'Added ${ago(p.createdAt)}'
                        : 'Last used ${ago(p.lastUsedAt)}',
                  ),
                  trailing: PopupMenuButton<bool>(
                    key: Key('passkey-menu-${p.id}'),
                    enabled: !_busy,
                    onSelected: (remove) => remove ? _remove(p) : _rename(p),
                    itemBuilder: (_) => const [
                      PopupMenuItem(value: false, child: Text('Rename')),
                      PopupMenuItem(value: true, child: Text('Remove')),
                    ],
                  ),
                ),
              if (_atLimit)
                const ListTile(
                  key: Key('passkey-limit'),
                  subtitle: Text(
                    'You have the most passkeys allowed. Remove one to add '
                    'another.',
                  ),
                )
              else if (_canAdd)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: FilledButton.icon(
                      key: const Key('add-passkey'),
                      onPressed: _busy || !_ready ? null : _addPasskey,
                      icon: const Icon(Icons.add),
                      label: const Text('Add a passkey'),
                    ),
                  ),
                )
              else
                const ListTile(
                  subtitle: Text("This browser can't make passkeys here."),
                ),
              if (_passkeyError case final error?)
                ListTile(
                  key: const Key('passkey-error'),
                  subtitle: Text(
                    error,
                    style: TextStyle(color: theme.colorScheme.error),
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

class _RenameDialog extends StatefulWidget {
  const _RenameDialog({required this.initial});

  final String initial;

  @override
  State<_RenameDialog> createState() => _RenameDialogState();
}

class _RenameDialogState extends State<_RenameDialog> {
  late final _name = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Rename passkey'),
    content: TextField(
      key: const Key('passkey-name'),
      controller: _name,
      autofocus: true,
      maxLength: 40,
      onSubmitted: (v) => Navigator.pop(context, v),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        key: const Key('confirm'),
        onPressed: () => Navigator.pop(context, _name.text),
        child: const Text('Rename'),
      ),
    ],
  );
}
