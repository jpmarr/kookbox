import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../protocol/protocol.dart' as pb;
import '../skin/registry.dart';
import '../state/providers.dart';
import '../theme/resolver.dart';
import '../theme/server_theme.dart';

class RoomThemeSync extends ConsumerStatefulWidget {
  const RoomThemeSync({
    super.key,
    required this.roomId,
    required this.child,
    this.fx = true,
  });

  final String roomId;
  final Widget child;

  /// Whether the room's effects play over this page.
  final bool fx;

  @override
  ConsumerState<RoomThemeSync> createState() => _RoomThemeSyncState();
}

class _RoomThemeSyncState extends ConsumerState<RoomThemeSync> {
  late final ServerTheme _server;
  ProviderSubscription<pb.ResolvedTheme?>? _sub;

  void _publish(pb.ResolvedTheme? theme) =>
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final resolved = theme == null
            ? null
            : themeFromProto(theme, ref.read(skinRegistryProvider));
        _server.set(
          resolved == null || widget.fx
              ? resolved
              : ResolvedTheme(
                  skinId: resolved.skinId,
                  tokens: resolved.tokens,
                  activeEventId: resolved.activeEventId,
                ),
          owner: this,
        );
      });

  void _listen() {
    _sub?.close();
    _sub = ref.listenManual(
      roomProvider(widget.roomId).select((v) => v.room.theme),
      (_, theme) => _publish(theme),
      fireImmediately: true,
    );
  }

  @override
  void initState() {
    super.initState();
    _server = ref.read(serverThemeProvider.notifier);
    _listen();
  }

  @override
  void didUpdateWidget(RoomThemeSync old) {
    super.didUpdateWidget(old);
    if (old.roomId != widget.roomId) _listen();
  }

  @override
  void dispose() {
    _sub?.close();
    final server = _server;
    WidgetsBinding.instance.addPostFrameCallback((_) => server.release(this));
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
