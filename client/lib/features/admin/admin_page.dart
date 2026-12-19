import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../skin/skin_scope.dart';
import '../../state/providers.dart';
import '../../theme/core_tokens.dart';
import '../../ui/room_theme_sync.dart';
import '../signin/signed_out.dart';
import 'events_tab.dart';
import 'filler_tab.dart';
import 'tags_tab.dart';
import 'theme_tab.dart';

enum AdminTab {
  theme,
  events,
  filler,
  tags;

  static AdminTab parse(String? s) =>
      values.where((t) => t.name == s).firstOrNull ?? theme;
}

String adminPath(String roomId, {AdminTab tab = AdminTab.theme}) => Uri(
  path: '/admin/${Uri.encodeComponent(roomId)}',
  queryParameters: tab == AdminTab.theme ? null : {'tab': tab.name},
).toString();

Future<bool> confirmLeavingAdmin(BuildContext context) async =>
    await _AdminPageState._open?._confirmLeave() ?? true;

class AdminPage extends ConsumerStatefulWidget {
  const AdminPage({super.key, required this.roomId, this.tab = AdminTab.theme});

  final String roomId;
  final AdminTab tab;

  @override
  ConsumerState<AdminPage> createState() => _AdminPageState();
}

class _AdminPageState extends ConsumerState<AdminPage> {
  static _AdminPageState? _open;
  final _dirty = ValueNotifier(false);
  final _formDirty = ValueNotifier(false);
  final _fillerDirty = ValueNotifier(false);
  late final _opened = {widget.tab};

  @override
  void initState() {
    super.initState();
    _open = this;
  }

  @override
  void dispose() {
    if (_open == this) _open = null;
    _dirty.dispose();
    _formDirty.dispose();
    _fillerDirty.dispose();
    super.dispose();
  }

  Future<bool> _confirmLeave() async {
    if (!_dirty.value && !_formDirty.value && !_fillerDirty.value) {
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
              : "The filler tags haven't been saved.",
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

  @override
  Widget build(BuildContext context) {
    final roomId = widget.roomId;
    redirectWhenSignedOut(ref, context, roomId, adminPath(roomId));
    final session = ref.watch(sessionProvider);
    final manage = session.may(roomId, 'manage_room') || session.serverOwner;
    final tabs = [
      AdminTab.theme,
      AdminTab.events,
      AdminTab.filler,
      if (session.serverOwner) AdminTab.tags,
    ];
    final roomPath = '/room/${Uri.encodeComponent(roomId)}';
    final t = context.tokens;

    final header = Padding(
      padding: const EdgeInsets.fromLTRB(8, 8, 16, 4),
      child: Row(
        children: [
          IconButton(
            key: const Key('admin-back'),
            tooltip: 'Back to the room',
            icon: const Icon(Icons.arrow_back),
            onPressed: () => context.go(roomPath),
          ),
          const SizedBox(width: 4),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Theme & events',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
                ),
                Text(
                  roomId,
                  style: TextStyle(
                    color: t.color(Tk.onSurface).withValues(alpha: .6),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );

    if (!manage) {
      return Scaffold(
        body: SafeArea(
          child: Column(
            children: [
              header,
              const Expanded(
                child: Center(
                  key: Key('admin-forbidden'),
                  child: Text("You can't manage this room"),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return RoomThemeSync(
      roomId: roomId,
      fx: false,
      child: DefaultTabController(
        length: tabs.length,
        initialIndex: math.max(0, tabs.indexOf(widget.tab)),
        child: PopScope(
          canPop: false,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) context.go(roomPath);
          },
          child: Scaffold(
            body: SafeArea(
              bottom: false,
              child: Column(
                children: [
                  header,
                  Builder(
                    builder: (context) => TabBar(
                      key: const Key('admin-tabs'),
                      isScrollable: true,
                      tabAlignment: TabAlignment.start,
                      onTap: (i) => SystemNavigator.routeInformationUpdated(
                        uri: Uri.parse(adminPath(roomId, tab: tabs[i])),
                        replace: true,
                      ),
                      tabs: [
                        for (final tab in tabs)
                          Tab(
                            text: switch (tab) {
                              AdminTab.theme => 'Theme',
                              AdminTab.events => 'Events',
                              AdminTab.filler => 'Filler',
                              AdminTab.tags => 'Library tags',
                            },
                          ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                      child: Builder(
                        builder: (context) {
                          final controller = DefaultTabController.of(context);
                          return ListenableBuilder(
                            listenable: controller,
                            builder: (_, _) {
                              _opened.add(tabs[controller.index]);
                              return IndexedStack(
                                index: controller.index,
                                children: [
                                  for (final tab in tabs)
                                    if (!_opened.contains(tab))
                                      const SizedBox.shrink()
                                    else
                                      switch (tab) {
                                        AdminTab.theme => ThemeTab(
                                          roomId: roomId,
                                          dirty: _dirty,
                                        ),
                                        AdminTab.events => EventsTab(
                                          roomId: roomId,
                                          formDirty: _formDirty,
                                        ),
                                        AdminTab.filler => FillerTab(
                                          key: ValueKey(roomId),
                                          roomId: roomId,
                                          dirty: _fillerDirty,
                                        ),
                                        AdminTab.tags => TagsTab(
                                          roomId: roomId,
                                        ),
                                      },
                                ],
                              );
                            },
                          );
                        },
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
