import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../skin/skin.dart';
import '../../skin/skin_scope.dart';
import '../../state/api.dart';
import '../../state/providers.dart';
import '../../theme/core_tokens.dart';
import '../../ui/avatar.dart';
import '../../ui/room_theme_sync.dart';
import '../signin/signed_out.dart';
import 'events_tab.dart';
import 'filler_tab.dart';
import 'general_section.dart';
import 'join_requests_section.dart';
import 'members_section.dart';
import 'policy_section.dart';
import 'server_sections.dart';
import 'speaker_section.dart';
import 'spotify_section.dart';
import 'tags_tab.dart';
import 'theme_tab.dart';

enum AdminGroup {
  room('Room'),
  people('People'),
  server('Server');

  const AdminGroup(this.label);
  final String label;
}

enum AdminSection {
  general('General & joining', Icons.tune, AdminGroup.room),
  speaker('Speaker', Icons.speaker, AdminGroup.room),
  theme('Theme', Icons.palette, AdminGroup.room),
  events('Events', Icons.event, AdminGroup.room),
  filler('Filler', Icons.queue_music, AdminGroup.room),
  spotifyRoom('Spotify in this room', Icons.music_note, AdminGroup.room),
  members('Members', Icons.people, AdminGroup.people),
  joinRequests('Join requests', Icons.person_add_alt, AdminGroup.people),
  quotas('Quotas & time windows', Icons.schedule, AdminGroup.people),
  rooms('Rooms', Icons.meeting_room, AdminGroup.server),
  sources('Music sources', Icons.library_music, AdminGroup.server),
  spotifyAccount('Spotify account', Icons.link, AdminGroup.server),
  tags('Library tags', Icons.sell, AdminGroup.server);

  const AdminSection(this.label, this.icon, this.group);
  final String label;
  final IconData icon;
  final AdminGroup group;

  static AdminSection parse(String? s) =>
      values.where((t) => t.name == s).firstOrNull ?? general;
}

String adminPath(
  String roomId, {
  AdminSection section = AdminSection.general,
  String? user,
}) {
  final query = {
    if (section != AdminSection.general) 'section': section.name,
    if (section == AdminSection.members && user != null) 'user': user,
  };
  return Uri(
    path: '/admin/${Uri.encodeComponent(roomId)}',
    queryParameters: query.isEmpty ? null : query,
  ).toString();
}

List<AdminSection> adminSections(
  SessionState session,
  String roomId, {
  bool spotify = false,
}) {
  bool may(String perm) => session.serverOwner || session.may(roomId, perm);
  return [
    if (may('manage_room')) ...[
      AdminSection.general,
      if (session.serverOwner) AdminSection.speaker,
      AdminSection.theme,
      AdminSection.events,
      AdminSection.filler,
      if (spotify) AdminSection.spotifyRoom,
    ],
    if (may('manage_members')) AdminSection.members,
    if (may('invite')) AdminSection.joinRequests,
    if (may('manage_room')) AdminSection.quotas,
    if (session.serverOwner) ...[
      AdminSection.rooms,
      AdminSection.sources,
      AdminSection.spotifyAccount,
      AdminSection.tags,
    ],
  ];
}

Future<bool> confirmLeavingAdmin(BuildContext context) async =>
    await _AdminPageState._open?._confirmLeave() ?? true;

const _wideMenu = 720.0;

String _roomName(SessionState session, String slug) {
  final name = session.room(slug)?.name;
  return name == null || name.isEmpty ? slug : name;
}

class AdminPage extends ConsumerStatefulWidget {
  const AdminPage({
    super.key,
    required this.roomId,
    this.section = AdminSection.general,
    this.user,
    this.spotifyResult,
  });

  final String roomId;
  final AdminSection section;
  final String? user;
  final String? spotifyResult;

  @override
  ConsumerState<AdminPage> createState() => _AdminPageState();
}

class _AdminPageState extends ConsumerState<AdminPage> {
  static _AdminPageState? _open;
  final _dirty = ValueNotifier(false);
  final _formDirty = ValueNotifier(false);
  final _fillerDirty = ValueNotifier(false);
  final _policyDirty = ValueNotifier(false);
  final _opened = <AdminSection>{};

  @override
  void initState() {
    super.initState();
    _open = this;
    if (widget.spotifyResult case final result?) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        showToast(
          context,
          ToastData(spotifyLinkMessage(result)),
          key: const Key('spotify-link-result'),
        );
        Router.neglect(
          context,
          () => context.go(
            adminPath(widget.roomId, section: AdminSection.spotifyAccount),
          ),
        );
      });
    }
  }

  @override
  void dispose() {
    if (_open == this) _open = null;
    _dirty.dispose();
    _formDirty.dispose();
    _fillerDirty.dispose();
    _policyDirty.dispose();
    super.dispose();
  }

  Future<bool> _confirmLeave() async {
    if (!_dirty.value &&
        !_formDirty.value &&
        !_fillerDirty.value &&
        !_policyDirty.value) {
      return true;
    }
    if (!ref.read(sessionProvider).signedIn) return true;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Discard unsaved changes?'),
        content: Text(
          _dirty.value
              ? "The room theme draft hasn't been saved."
              : _formDirty.value
              ? "The event you're editing hasn't been saved."
              : _fillerDirty.value
              ? "The filler tags haven't been saved."
              : "The quota rules haven't been saved.",
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Keep editing'),
          ),
          FilledButton(
            key: const Key('admin-discard'),
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Discard'),
          ),
        ],
      ),
    );
    return ok == true;
  }

  void _pick(BuildContext context, AdminSection section) => Router.neglect(
    context,
    () => context.go(adminPath(widget.roomId, section: section)),
  );

  @override
  Widget build(BuildContext context) {
    final roomId = widget.roomId;
    redirectWhenSignedOut(ref, context, roomId, adminPath(roomId));
    final session = ref.watch(sessionProvider);
    final manage = session.may(roomId, 'manage_room') || session.serverOwner;
    final spotify = manage
        ? ref.watch(roomSpotifyProvider(roomId)).value
        : null;
    final sections = adminSections(
      session,
      roomId,
      spotify: spotify?.configured ?? false,
    );
    final roomPath = '/room/${Uri.encodeComponent(roomId)}';
    final roomName = _roomName(session, roomId);
    final t = context.tokens;

    Widget header(String title, {required bool narrow}) => Padding(
      padding: const EdgeInsets.fromLTRB(8, 8, 16, 4),
      child: Row(
        children: [
          if (narrow && sections.isNotEmpty)
            Builder(
              builder: (context) => IconButton(
                key: const Key('admin-menu-open'),
                tooltip: 'Menu',
                icon: const Icon(Icons.menu),
                onPressed: () => Scaffold.of(context).openDrawer(),
              ),
            ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (narrow)
                  Text(
                    roomName,
                    style: TextStyle(
                      color: t.color(Tk.onSurface).withValues(alpha: .6),
                    ),
                  ),
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );

    if (sections.isEmpty) {
      return Scaffold(
        body: SafeArea(
          child: Column(
            children: [
              header('Admin', narrow: true),
              Expanded(
                child: Column(
                  key: const Key('admin-forbidden'),
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Text("You can't manage this room"),
                    TextButton(
                      key: const Key('admin-to-room'),
                      onPressed: () => context.go(roomPath),
                      child: const Text('Go to the room'),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    }

    final section = sections.contains(widget.section)
        ? widget.section
        : sections.first;
    _opened.add(section);

    Widget menu({required bool inDrawer}) => _AdminMenu(
      roomId: roomId,
      sections: sections,
      selected: section,
      onPick: (context, s) {
        if (inDrawer) Scaffold.of(context).closeDrawer();
        _pick(context, s);
      },
    );

    final content = IndexedStack(
      index: sections.indexOf(section),
      children: [
        for (final s in sections)
          if (!_opened.contains(s) ||
              s != section &&
                  (s == AdminSection.joinRequests ||
                      s == AdminSection.speaker ||
                      s == AdminSection.spotifyRoom ||
                      s == AdminSection.spotifyAccount))
            const SizedBox.shrink()
          else
            switch (s) {
              AdminSection.general => GeneralSection(
                key: ValueKey(roomId),
                roomId: roomId,
              ),
              AdminSection.speaker => SpeakerSection(
                key: ValueKey('speaker-$roomId'),
                roomId: roomId,
              ),
              AdminSection.theme => ThemeTab(roomId: roomId, dirty: _dirty),
              AdminSection.events => EventsTab(
                roomId: roomId,
                formDirty: _formDirty,
              ),
              AdminSection.filler => FillerTab(
                key: ValueKey(roomId),
                roomId: roomId,
                dirty: _fillerDirty,
              ),
              AdminSection.spotifyRoom => SpotifySection(
                key: ValueKey('spotify-room-$roomId'),
                roomId: roomId,
                part: SpotifyPart.room,
              ),
              AdminSection.spotifyAccount => SpotifySection(
                key: ValueKey('spotify-account-$roomId'),
                roomId: roomId,
                part: SpotifyPart.account,
              ),
              AdminSection.members => MembersSection(
                key: ValueKey(roomId),
                roomId: roomId,
                user: widget.user,
              ),
              AdminSection.joinRequests => JoinRequestsSection(
                key: ValueKey(roomId),
                roomId: roomId,
              ),
              AdminSection.quotas => PolicySection(
                key: ValueKey(roomId),
                roomId: roomId,
                dirty: _policyDirty,
                active: s == section,
              ),
              AdminSection.rooms => RoomsSection(roomId: roomId),
              AdminSection.sources => const SourcesSection(),
              AdminSection.tags => TagsTab(roomId: roomId),
            },
      ],
    );

    return RoomThemeSync(
      roomId: roomId,
      fx: false,
      child: PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) context.go(roomPath);
        },
        child: LayoutBuilder(
          builder: (context, box) {
            final wide = box.maxWidth >= _wideMenu;
            return Scaffold(
              drawer: wide ? null : Drawer(child: menu(inDrawer: true)),
              body: SafeArea(
                bottom: false,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (wide)
                      SizedBox(width: 240, child: menu(inDrawer: false)),
                    if (wide) const VerticalDivider(width: 1),
                    Expanded(
                      key: const ValueKey('admin-content'),
                      child: Column(
                        children: [
                          header(section.label, narrow: !wide),
                          Expanded(
                            child: Padding(
                              padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                              child: content,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _AdminMenu extends ConsumerWidget {
  const _AdminMenu({
    required this.roomId,
    required this.sections,
    required this.selected,
    required this.onPick,
  });

  final String roomId;
  final List<AdminSection> sections;
  final AdminSection selected;
  final void Function(BuildContext context, AdminSection section) onPick;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionProvider);
    final t = context.tokens;
    final rooms = {
      roomId: _roomName(session, roomId),
      for (final r in session.rooms)
        if (adminSections(session, r.slug).isNotEmpty)
          r.slug: _roomName(session, r.slug),
    };
    final roomLabel = Text(
      rooms[roomId]!,
      overflow: TextOverflow.ellipsis,
      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
    );
    final dim = TextStyle(
      color: t.color(Tk.onSurface).withValues(alpha: .6),
      fontSize: 12,
      fontWeight: FontWeight.w700,
    );

    return SafeArea(
      key: const Key('admin-menu'),
      right: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 8, 8),
            child: rooms.length < 2
                ? roomLabel
                : PopupMenuButton<String>(
                    key: const Key('admin-room-switcher'),
                    tooltip: 'Switch room',
                    onSelected: (slug) =>
                        context.go(adminPath(slug, section: selected)),
                    itemBuilder: (_) => [
                      for (final MapEntry(:key, :value) in rooms.entries)
                        PopupMenuItem(
                          key: Key('admin-room-$key'),
                          value: key,
                          child: Text(value),
                        ),
                    ],
                    child: Row(
                      children: [
                        Flexible(child: roomLabel),
                        const Icon(Icons.arrow_drop_down),
                      ],
                    ),
                  ),
          ),
          Expanded(
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final group in AdminGroup.values)
                    if (sections.any((s) => s.group == group)) ...[
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                        child: Text(group.label.toUpperCase(), style: dim),
                      ),
                      for (final s in sections)
                        if (s.group == group)
                          ListTile(
                            key: Key('admin-section-${s.name}'),
                            leading: Icon(s.icon),
                            title: Text(s.label),
                            selected: s == selected,
                            onTap: () => onPick(context, s),
                          ),
                    ],
                ],
              ),
            ),
          ),
          const Divider(height: 1),
          ListTile(
            key: const Key('admin-open-room'),
            leading: const Icon(Icons.open_in_new),
            title: const Text('Open room ↗'),
            onTap: () => ref
                .read(browserProvider)
                .openExternal('/room/${Uri.encodeComponent(roomId)}'),
          ),
          ListTile(
            leading: AvatarBadge(
              userId: session.userId,
              avatar: session.avatar,
              name: session.name ?? '',
              size: 32,
            ),
            title: Text(session.name ?? '', overflow: TextOverflow.ellipsis),
          ),
        ],
      ),
    );
  }
}
