import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../net/room_connection.dart';
import '../../protocol/protocol.dart' as pb;
import '../../state/api.dart';
import '../../state/providers.dart';
import '../room/join_settings.dart';
import 'events_tab.dart';

class GeneralSection extends StatelessWidget {
  const GeneralSection({super.key, required this.roomId});

  final String roomId;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    Widget title(String s) => Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 12),
      child: Text(s, style: text.titleLarge),
    );
    return SingleChildScrollView(
      padding: const EdgeInsets.only(bottom: 16),
      child: Align(
        alignment: Alignment.topLeft,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              title('Join QR on the display'),
              JoinSettingsPanel(roomId: roomId),
              const SizedBox(height: 24),
              title('Time zone'),
              _TimeZone(roomId: roomId),
              const SizedBox(height: 24),
              title('Stream link'),
              _StreamLink(roomId: roomId),
            ],
          ),
        ),
      ),
    );
  }
}

String _why(Object e) => switch (e) {
  CommandError(:final error) when error.detail.isNotEmpty => error.detail,
  ApiError(:final message) => message,
  _ => '$e',
};

class _TimeZone extends ConsumerStatefulWidget {
  const _TimeZone({required this.roomId});

  final String roomId;

  @override
  ConsumerState<_TimeZone> createState() => _TimeZoneState();
}

class _TimeZoneState extends ConsumerState<_TimeZone> {
  String? _error;
  bool _saving = false;

  Future<void> _set(String zone) async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref
          .read(roomProvider(widget.roomId).notifier)
          .send(
            pb.Command(setRoomTimeZone: pb.SetRoomTimeZone(timeZone: zone)),
          );
      ref.invalidate(roomEventsProvider(widget.roomId));
    } catch (e) {
      if (mounted) setState(() => _error = 'Saving failed: ${_why(e)}');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final list = ref.watch(roomEventsProvider(widget.roomId));
    final zones = {'UTC', ...ref.read(browserProvider).timeZones};
    final current = list.value?.timeZone;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Events and listening limits follow this zone.',
          style: text.bodySmall,
        ),
        const SizedBox(height: 12),
        switch (list) {
          AsyncError(:final error) => Text(
            'Loading the time zone failed: ${_why(error)}',
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
          AsyncData() => Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Currently: $current', key: const Key('time-zone-current')),
              const SizedBox(height: 8),
              DropdownMenu<String>(
                key: ValueKey(('time-zone', current)),
                width: 320,
                enabled: !_saving,
                enableFilter: true,
                requestFocusOnTap: true,
                menuHeight: 320,
                initialSelection: zones.contains(current) ? current : null,
                hintText: 'Choose a zone',
                dropdownMenuEntries: [
                  const DropdownMenuEntry(value: '', label: "Server's zone"),
                  for (final z in zones) DropdownMenuEntry(value: z, label: z),
                ],
                onSelected: (z) {
                  if (z != null && z != current) _set(z);
                },
              ),
            ],
          ),
          _ => const Center(child: CircularProgressIndicator()),
        },
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              _error!,
              key: const Key('time-zone-error'),
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
      ],
    );
  }
}

class _StreamLink extends ConsumerStatefulWidget {
  const _StreamLink({required this.roomId});

  final String roomId;

  @override
  ConsumerState<_StreamLink> createState() => _StreamLinkState();
}

class _StreamLinkState extends ConsumerState<_StreamLink> {
  String? _url;
  String? _error;
  bool _busy = false;
  bool? _copied;

  Future<void> _rotate() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final url = await ref.read(apiProvider).newStreamLink(widget.roomId);
      if (mounted) {
        setState(() {
          _url = url;
          _copied = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = 'Making a link failed: ${_why(e)}');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _copy(String url) async {
    try {
      await Clipboard.setData(ClipboardData(text: url));
      if (mounted) setState(() => _copied = true);
    } catch (_) {
      if (mounted) setState(() => _copied = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final url = _url;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'A speaker or music player can play the room from this link without '
          'signing in. Making a new link stops the old one.',
          style: text.bodySmall,
        ),
        const SizedBox(height: 12),
        Align(
          alignment: Alignment.centerLeft,
          child: OutlinedButton.icon(
            key: const Key('stream-link-new'),
            onPressed: _busy ? null : _rotate,
            icon: const Icon(Icons.link),
            label: const Text('New stream link'),
          ),
        ),
        if (url != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Row(
              children: [
                Expanded(
                  child: SelectableText(url, key: const Key('stream-link-url')),
                ),
                IconButton(
                  key: const Key('stream-link-copy'),
                  tooltip: _copied == true ? 'Copied' : 'Copy',
                  icon: Icon(_copied == true ? Icons.check : Icons.copy),
                  onPressed: () => _copy(url),
                ),
              ],
            ),
          ),
        if (_copied == false)
          Text(
            "This browser won't copy here; select the link and copy it.",
            key: const Key('stream-link-copy-failed'),
            style: text.bodySmall,
          ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              _error!,
              key: const Key('stream-link-error'),
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
      ],
    );
  }
}
