import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../state/api.dart';
import '../../state/providers.dart';
import 'admin_page.dart';
import 'admin_ui.dart';

final musicSourcesProvider =
    FutureProvider.autoDispose<List<MusicSourceStatus>>(
      retry: (_, _) => null,
      (ref) => ref.read(apiProvider).musicSources(),
    );

Widget _column(List<Widget> children) => SingleChildScrollView(
  padding: const EdgeInsets.only(bottom: 16),
  child: Align(
    alignment: Alignment.topLeft,
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 560),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    ),
  ),
);

class RoomsSection extends ConsumerWidget {
  const RoomsSection({super.key, required this.roomId});

  final String roomId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rooms = ref.watch(sessionProvider.select((s) => s.rooms));
    final text = Theme.of(context).textTheme;
    return _column([
      AdminPanel(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Column(
          children: [
            for (final r in rooms)
              ListTile(
                key: Key('admin-rooms-${r.slug}'),
                leading: const Icon(Icons.meeting_room),
                title: Text(r.name.isEmpty ? r.slug : r.name),
                subtitle: Text(
                  r.slug == roomId ? '${r.slug} · this console' : r.slug,
                ),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (r.slug != roomId)
                      IconButton(
                        key: Key('admin-rooms-manage-${r.slug}'),
                        tooltip: 'Manage',
                        icon: const Icon(Icons.tune),
                        onPressed: () => context.go(
                          adminPath(r.slug, section: AdminSection.rooms),
                        ),
                      ),
                    IconButton(
                      key: Key('admin-rooms-open-${r.slug}'),
                      tooltip: 'Open room',
                      icon: const Icon(Icons.open_in_new),
                      onPressed: () => ref
                          .read(browserProvider)
                          .openExternal('/room/${Uri.encodeComponent(r.slug)}'),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
      const SizedBox(height: 12),
      Text("Rooms can't be added or renamed yet.", style: text.bodySmall),
    ]);
  }
}

class SourcesSection extends ConsumerWidget {
  const SourcesSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sources = ref.watch(musicSourcesProvider);
    final text = Theme.of(context).textTheme;
    return _column([
      Align(
        alignment: Alignment.centerRight,
        child: TextButton.icon(
          key: const Key('admin-sources-refresh'),
          onPressed: () => ref.invalidate(musicSourcesProvider),
          icon: const Icon(Icons.refresh),
          label: const Text('Refresh'),
        ),
      ),
      switch (sources) {
        AsyncData(:final value) => AdminPanel(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Column(children: [for (final s in value) _SourceRow(s)]),
        ),
        AsyncError(:final error) => Text(
          'Loading the music sources failed: ${error is ApiError ? error.message : error}',
          key: const Key('admin-sources-error'),
          style: TextStyle(color: Theme.of(context).colorScheme.error),
        ),
        _ => const Center(child: CircularProgressIndicator()),
      },
      const SizedBox(height: 12),
      Text(
        'Local folders and Subsonic servers are set with environment '
        'variables on the server (KOOKBOX_MUSIC, KOOKBOX_SUBSONIC); restart '
        'it after changing them. Spotify is set up under Spotify account.',
        style: text.bodySmall,
      ),
    ]);
  }
}

class _SourceRow extends StatelessWidget {
  const _SourceRow(this.s);

  final MusicSourceStatus s;

  @override
  Widget build(BuildContext context) {
    final (label, tone) = switch (s.status) {
      SourceHealth.ready => ('Ready', ChipTone.good),
      SourceHealth.configured => ('Configured', ChipTone.good),
      SourceHealth.unavailable => ('Unavailable', ChipTone.bad),
      SourceHealth.checking => ('Checking', ChipTone.neutral),
      SourceHealth.off => ('Not set up', ChipTone.neutral),
    };
    return ListTile(
      key: Key('admin-source-${s.id}'),
      leading: Icon(switch (s.id) {
        'local' => Icons.folder,
        'spotify' => Icons.graphic_eq,
        _ => Icons.dns,
      }),
      title: Text(s.label),
      subtitle: s.detail.isEmpty ? null : Text(s.detail),
      trailing: StatusChip(label, tone: tone),
    );
  }
}
