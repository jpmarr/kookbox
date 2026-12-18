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
import 'theme_tab.dart';

String adminPath(String roomId, {bool events = false}) => Uri(
  path: '/admin/${Uri.encodeComponent(roomId)}',
  queryParameters: events ? const {'tab': 'events'} : null,
).toString();

Future<bool> confirmLeavingAdmin(BuildContext context) async =>
    await _AdminPageState._open?._confirmLeave() ?? true;

class AdminPage extends ConsumerStatefulWidget {
  const AdminPage({super.key, required this.roomId, this.events = false});

  final String roomId;
  final bool events;

  @override
  ConsumerState<AdminPage> createState() => _AdminPageState();
}

class _AdminPageState extends ConsumerState<AdminPage> {
  static _AdminPageState? _open;
  final _dirty = ValueNotifier(false);
  final _formDirty = ValueNotifier(false);
  late bool _eventsOpened = widget.events;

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
    super.dispose();
  }

  Future<bool> _confirmLeave() async {
    if (!_dirty.value && !_formDirty.value) return true;
    if (!ref.read(sessionProvider).signedIn) return true;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Discard unsaved changes?'),
        content: Text(
          _dirty.value
              ? "The room theme draft hasn't been saved."
              : "The event you're editing hasn't been saved.",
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
        length: 2,
        initialIndex: widget.events ? 1 : 0,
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
                        uri: Uri.parse(adminPath(roomId, events: i == 1)),
                        replace: true,
                      ),
                      tabs: const [
                        Tab(text: 'Theme'),
                        Tab(text: 'Events'),
                      ],
                    ),
                  ),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                      child: Builder(
                        builder: (context) {
                          final tabs = DefaultTabController.of(context);
                          return ListenableBuilder(
                            listenable: tabs,
                            builder: (_, _) {
                              if (tabs.index == 1) _eventsOpened = true;
                              return IndexedStack(
                                index: tabs.index,
                                children: [
                                  ThemeTab(roomId: roomId, dirty: _dirty),
                                  if (_eventsOpened)
                                    EventsTab(
                                      roomId: roomId,
                                      formDirty: _formDirty,
                                    )
                                  else
                                    const SizedBox.shrink(),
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
