import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../protocol/protocol.dart';
import '../state/providers.dart';

String describeTrack(Track t) =>
    [t.artist, t.album].where((s) => s.isNotEmpty).join(' · ');

String requester(QueueEntry e) {
  final id = e.requestedByUserId;
  if (id.isEmpty) return 'shuffle';
  if (e.hasRequestedByName()) return 'requested by ${e.requestedByName}';
  final i = id.indexOf(':');
  return 'requested by ${i < 0 ? 'someone' : id.substring(i + 1)}';
}

/// Attribution that Spotify's terms require beside its tracks.
class SourceLink extends ConsumerWidget {
  const SourceLink._(this.link);

  static SourceLink? of(Track t) =>
      t.link.isEmpty ? null : SourceLink._(t.link);

  final String link;

  @override
  Widget build(BuildContext context, WidgetRef ref) => TextButton.icon(
    key: const Key('source-link'),
    icon: const Icon(Icons.open_in_new, size: 16),
    label: const Text('Spotify'),
    onPressed: () => ref.read(browserProvider).openExternal(link),
  );
}

String formatClock(int ms) {
  final s = ms ~/ 1000;
  return '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
}
