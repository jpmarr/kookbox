import 'package:material_ui/material_ui.dart';

import '../../protocol/protocol.dart' as pb;
import '../../skin/skin_scope.dart';
import '../../theme/core_tokens.dart';
import 'admin_ui.dart';

/// Edits a tag filter: the tags a track needs one of, and those it must not have. A tag goes in one list.
class TagFilterLists extends StatelessWidget {
  const TagFilterLists({
    super.key,
    required this.keyPrefix,
    required this.only,
    required this.never,
    required this.known,
    required this.onChanged,
    this.emptyHint = 'Empty: any track can play',
    this.enabled = true,
  });

  final String keyPrefix;
  final List<String> only, never;
  final List<pb.LibraryTag> known;
  final void Function(List<String> only, List<String> never) onChanged;

  /// Says what an empty Only list means.
  final String emptyHint;
  final bool enabled;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _list(
        context,
        'only',
        'Only play tracks tagged',
        only.isEmpty ? emptyHint : 'A track needs at least one of these tags',
        only,
        (tags) => onChanged(tags, never),
      ),
      const SizedBox(height: 12),
      _list(
        context,
        'never',
        'Never play tracks tagged',
        'A track with any of these tags is skipped',
        never,
        (tags) => onChanged(only, tags),
      ),
    ],
  );

  Widget _list(
    BuildContext context,
    String name,
    String title,
    String hint,
    List<String> tags,
    ValueChanged<List<String>> changed,
  ) {
    final free = [
      for (final t in known)
        if (!only.contains(t.name) && !never.contains(t.name)) t.name,
    ];
    final seasonal = {
      for (final t in known)
        if (t.seasonal) t.name,
    };
    return AdminPanel(
      key: Key('$keyPrefix-$name'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionTitle(
            title,
            trailing: PopupMenuButton<String>(
              key: Key('$keyPrefix-$name-add'),
              enabled: free.isNotEmpty && enabled,
              tooltip: 'Add a tag',
              icon: const Icon(Icons.add),
              onSelected: (t) => changed([...tags, t]..sort()),
              itemBuilder: (_) => [
                for (final t in free)
                  PopupMenuItem(
                    key: Key('$keyPrefix-$name-add-$t'),
                    value: t,
                    child: Text(t),
                  ),
              ],
            ),
          ),
          if (tags.isNotEmpty)
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                for (final t in tags)
                  InputChip(
                    key: Key('$keyPrefix-$name-$t'),
                    avatar: seasonal.contains(t)
                        ? const Icon(Icons.celebration_outlined, size: 16)
                        : null,
                    label: Text(t),
                    onDeleted: enabled
                        ? () => changed([...tags]..remove(t))
                        : null,
                  ),
              ],
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 6, 4, 0),
            child: Text(
              hint,
              style: TextStyle(
                fontSize: 12,
                color: context.tokens.color(Tk.onSurface).withValues(alpha: .6),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
