import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/art_palette.dart';

/// Publishes [url] as the art the skin tints the screen from.
class AmbientArtSync extends ConsumerStatefulWidget {
  const AmbientArtSync({super.key, required this.url, required this.child});

  final String? url;
  final Widget child;

  @override
  ConsumerState<AmbientArtSync> createState() => _AmbientArtSyncState();
}

class _AmbientArtSyncState extends ConsumerState<AmbientArtSync> {
  late final AmbientArt _art;

  void _publish(String? url) =>
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _art.set(url, owner: this);
      });

  @override
  void initState() {
    super.initState();
    _art = ref.read(ambientArtProvider.notifier);
    _publish(widget.url);
  }

  @override
  void didUpdateWidget(AmbientArtSync old) {
    super.didUpdateWidget(old);
    if (old.url != widget.url) _publish(widget.url);
  }

  @override
  void dispose() {
    final art = _art;
    WidgetsBinding.instance.addPostFrameCallback((_) => art.release(this));
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
