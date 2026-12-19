import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../state/api.dart';
import 'join_requests.dart';

enum RoomMenuItem {
  joinRequests,
  display,
  selfPair,
  handoff,
  devices,
  joinSettings,
  theme,
  spotify,
  signOut,
}

class RoomMenu extends ConsumerStatefulWidget {
  const RoomMenu({
    super.key,
    required this.roomId,
    required this.items,
    required this.onSelected,
    this.signOutLabel = 'Sign out',
  });

  final String roomId;

  final Set<RoomMenuItem> items;
  final ValueChanged<RoomMenuItem> onSelected;
  final String signOutLabel;

  @override
  ConsumerState<RoomMenu> createState() => _RoomMenuState();
}

class _RoomMenuState extends ConsumerState<RoomMenu> {
  JoinRequestsPoller? _poller;

  @override
  void initState() {
    super.initState();
    _syncPoller();
  }

  @override
  void didUpdateWidget(RoomMenu old) {
    super.didUpdateWidget(old);
    if (old.roomId != widget.roomId) {
      _poller?.dispose();
      _poller = null;
    }
    _syncPoller();
  }

  void _syncPoller() {
    final wanted = widget.items.contains(RoomMenuItem.joinRequests);
    if (wanted && _poller == null) {
      final api = ref.read(apiProvider);
      final room = widget.roomId;
      _poller = JoinRequestsPoller(() => api.joinRequests(room))..refresh();
    } else if (!wanted && _poller != null) {
      _poller!.dispose();
      _poller = null;
    }
  }

  @override
  void dispose() {
    _poller?.dispose();
    super.dispose();
  }

  void _select(RoomMenuItem item) {
    final poller = _poller;
    if (item == RoomMenuItem.joinRequests && poller != null) {
      showJoinRequests(context, widget.roomId, poller);
      return;
    }
    widget.onSelected(item);
  }

  PopupMenuEntry<RoomMenuItem> _entry(
    RoomMenuItem item,
    IconData icon,
    String label, {
    Widget? trailing,
  }) => PopupMenuItem(
    key: Key('room-menu-${item.name}'),
    value: item,
    child: ListTile(
      leading: Icon(icon),
      title: Text(label),
      trailing: trailing,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final poller = _poller;
    final items = widget.items;
    Widget button(int pending) => PopupMenuButton<RoomMenuItem>(
      key: const Key('room-menu'),
      tooltip: 'More',
      icon: Badge.count(
        key: const Key('room-menu-badge'),
        count: pending,
        isLabelVisible: pending > 0,
        child: const Icon(Icons.more_vert),
      ),
      onSelected: _select,
      itemBuilder: (_) => [
        if (items.contains(RoomMenuItem.joinRequests))
          PopupMenuItem(
            key: const Key('join-requests'),
            value: RoomMenuItem.joinRequests,
            child: ListTile(
              leading: const Icon(Icons.person_add_alt),
              title: const Text('Join requests'),
              trailing: pending > 0
                  ? Badge.count(
                      key: const Key('join-requests-count'),
                      count: pending,
                    )
                  : null,
            ),
          ),
        if (items.contains(RoomMenuItem.display))
          _entry(RoomMenuItem.display, Icons.tv, 'Display'),
        if (items.contains(RoomMenuItem.selfPair))
          PopupMenuItem(
            key: const Key('self-pair'),
            value: RoomMenuItem.selfPair,
            child: const ListTile(
              leading: Icon(Icons.tv),
              title: Text('Turn this browser into a display'),
            ),
          ),
        if (items.contains(RoomMenuItem.handoff))
          _entry(RoomMenuItem.handoff, Icons.devices, 'Add another device'),
        if (items.contains(RoomMenuItem.devices))
          _entry(RoomMenuItem.devices, Icons.key, 'My devices & passkeys'),
        if (items.contains(RoomMenuItem.joinSettings))
          _entry(RoomMenuItem.joinSettings, Icons.qr_code, 'Join QR settings'),
        if (items.contains(RoomMenuItem.theme))
          _entry(RoomMenuItem.theme, Icons.palette, 'Theme & events'),
        if (items.contains(RoomMenuItem.spotify))
          _entry(RoomMenuItem.spotify, Icons.music_note, 'Spotify'),
        if (items.contains(RoomMenuItem.signOut)) ...[
          const PopupMenuDivider(),
          _entry(RoomMenuItem.signOut, Icons.logout, widget.signOutLabel),
        ],
      ],
    );
    if (poller == null) return button(0);
    return ValueListenableBuilder(
      valueListenable: poller,
      builder: (context, state, _) => button(state.requests.length),
    );
  }
}
