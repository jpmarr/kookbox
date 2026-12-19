import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../domain/tag_edit.dart';
import '../../net/room_connection.dart';
import '../../protocol/protocol.dart' as pb;
import '../../skin/skin.dart';
import '../../skin/skin_scope.dart';
import '../../state/providers.dart';
import '../../theme/core_tokens.dart';
import 'admin_ui.dart';

final libraryTagsProvider = FutureProvider.autoDispose
    .family<List<pb.LibraryTag>, String>((ref, roomId) {
      ref.watch(roomJoinsProvider(roomId));
      final live = ref.watch(
        roomProvider(roomId).select((v) => v.status == LinkStatus.live),
      );
      if (!live) return Completer<List<pb.LibraryTag>>().future;
      ref.listen(roomProvider(roomId), (_, next) {
        if (next.event?.whichBody() == pb.Event_Body.tagsChanged) {
          ref.invalidateSelf();
        }
      });
      return ref
          .read(roomProvider(roomId).notifier)
          .send(pb.Command(listTags: pb.ListTags()))
          .then((r) => r.listTags.tags);
    });

class TagsTab extends ConsumerStatefulWidget {
  const TagsTab({super.key, required this.roomId});

  final String roomId;

  @override
  ConsumerState<TagsTab> createState() => _TagsTabState();
}

class _TagsTabState extends ConsumerState<TagsTab> {
  final _busy = <String>{};

  Future<pb.Result> _send(pb.Command c) =>
      ref.read(roomProvider(widget.roomId).notifier).send(c);

  /// Runs [c]; false after telling the owner why it failed.
  Future<bool> _run(String key, String what, pb.Command c) async {
    setState(() => _busy.add(key));
    String? error;
    try {
      await _send(c);
    } on CommandError catch (e) {
      error = e.error.detail.isEmpty ? '$e' : e.error.detail;
    } catch (_) {
      error = 'Lost the connection';
    }
    if (!mounted) return false;
    setState(() => _busy.remove(key));
    if (error != null) {
      showToast(
        context,
        ToastData('Could not $what: $error', kind: ToastKind.error),
      );
      return false;
    }
    ref.invalidate(libraryTagsProvider(widget.roomId));
    return true;
  }

  Future<void> _create(List<pb.LibraryTag> tags) async {
    final made = await showDialog<(String, bool)>(
      context: context,
      builder: (_) => _NameDialog(
        title: 'New tag',
        action: 'Create',
        taken: {for (final t in tags) t.name},
        seasonalChoice: true,
      ),
    );
    if (made == null) return;
    final (name, seasonal) = made;
    await _run(
      name,
      'create $name',
      pb.Command(
        createTag: pb.CreateTag(name: name, seasonal: seasonal),
      ),
    );
  }

  Future<void> _rename(pb.LibraryTag tag, List<pb.LibraryTag> tags) async {
    final to = await showDialog<(String, bool)>(
      context: context,
      builder: (_) => _NameDialog(
        title: 'Rename ${tag.name}',
        action: 'Rename',
        initial: tag.name,
        merges: {
          for (final t in tags)
            if (t.name != tag.name) t.name,
        },
      ),
    );
    if (to == null || to.$1 == tag.name) return;
    await _run(
      tag.name,
      'rename ${tag.name}',
      pb.Command(
        renameTag: pb.RenameTag(from: tag.name, to: to.$1),
      ),
    );
  }

  Future<void> _delete(pb.LibraryTag tag) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('Delete ${tag.name}?'),
        content: Text(
          '${tag.tracks == 1 ? 'One track loses' : '${tag.tracks} tracks lose'} '
          'the tag, events that name it stop naming it, and rooms stop '
          'filtering on it.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Keep'),
          ),
          FilledButton(
            key: const Key('tag-delete-confirm'),
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await _run(
      tag.name,
      'delete ${tag.name}',
      pb.Command(deleteTag: pb.DeleteTag(name: tag.name)),
    );
  }

  Future<void> _seasonal(pb.LibraryTag tag, bool seasonal) => _run(
    tag.name,
    'change ${tag.name}',
    pb.Command(
      setTagSeasonal: pb.SetTagSeasonal(name: tag.name, seasonal: seasonal),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final roomId = widget.roomId;
    if (!ref.watch(sessionProvider.select((s) => s.serverOwner))) {
      return const Center(
        key: Key('tags-forbidden'),
        child: Text('Only the server owner manages library tags'),
      );
    }
    return switch (ref.watch(libraryTagsProvider(roomId))) {
      AsyncData(:final value) => _body(value),
      AsyncError(:final error) => Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text("Couldn't load the tags: $error"),
            TextButton(
              onPressed: () => ref.invalidate(libraryTagsProvider(roomId)),
              child: const Text('Retry'),
            ),
          ],
        ),
      ),
      _ => const Center(child: CircularProgressIndicator()),
    };
  }

  Widget _body(List<pb.LibraryTag> tags) {
    final muted = context.tokens.color(Tk.onSurface).withValues(alpha: .65);
    return ListView(
      key: const Key('tags-list'),
      padding: const EdgeInsets.only(bottom: 32),
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Tags are shared by every room. A seasonal tag keeps its '
                'tracks out of background play unless an active event names it.',
                style: TextStyle(color: muted),
              ),
            ),
            const SizedBox(width: 12),
            FilledButton.icon(
              key: const Key('tag-create'),
              onPressed: () => _create(tags),
              icon: const Icon(Icons.add),
              label: const Text('New tag'),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (tags.isEmpty)
          const AdminPanel(
            child: Text(
              'No tags yet. Create one here, or tag tracks from the Music tab.',
            ),
          )
        else ...[
          SectionTitle(tags.length == 1 ? '1 tag' : '${tags.length} tags'),
          AdminPanel(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Column(
              children: [for (final t in tags) _row(t, tags, muted)],
            ),
          ),
        ],
      ],
    );
  }

  Widget _row(pb.LibraryTag tag, List<pb.LibraryTag> tags, Color muted) {
    final busy = _busy.contains(tag.name);
    return ListTile(
      key: Key('tag-row-${tag.name}'),
      title: Row(
        children: [
          Flexible(child: Text(tag.name, overflow: TextOverflow.ellipsis)),
          if (tag.seasonal) ...[
            const SizedBox(width: 8),
            const StatusChip('seasonal', tone: ChipTone.good),
          ],
        ],
      ),
      subtitle: Text(
        tag.tracks == 1 ? '1 track' : '${tag.tracks} tracks',
        style: TextStyle(color: muted),
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Tooltip(
            message: 'Seasonal',
            child: Switch(
              key: Key('tag-seasonal-${tag.name}'),
              value: tag.seasonal,
              onChanged: busy ? null : (v) => _seasonal(tag, v),
            ),
          ),
          IconButton(
            key: Key('tag-rename-${tag.name}'),
            tooltip: 'Rename or merge',
            icon: const Icon(Icons.edit_outlined),
            onPressed: busy ? null : () => _rename(tag, tags),
          ),
          IconButton(
            key: Key('tag-delete-${tag.name}'),
            tooltip: 'Delete',
            icon: const Icon(Icons.delete_outline),
            onPressed: busy ? null : () => _delete(tag),
          ),
        ],
      ),
    );
  }
}

/// Asks for a tag name; resolves to the slugged name and whether it should be seasonal.
class _NameDialog extends StatefulWidget {
  const _NameDialog({
    required this.title,
    required this.action,
    this.initial = '',
    this.taken = const {},
    this.merges = const {},
    this.seasonalChoice = false,
  });

  final String title, action, initial;

  /// Names the dialog refuses.
  final Set<String> taken;

  /// Names the dialog accepts with a warning that the tags merge.
  final Set<String> merges;
  final bool seasonalChoice;

  @override
  State<_NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<_NameDialog> {
  late final _name = TextEditingController(text: widget.initial);
  var _seasonal = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final name = slugify(_name.text);
    final taken = widget.taken.contains(name);
    final merges = widget.merges.contains(name);
    final ok = name.isNotEmpty && !taken;
    void submit() {
      if (ok) Navigator.pop(context, (name, _seasonal));
    }

    return AlertDialog(
      title: Text(widget.title),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            key: const Key('tag-name'),
            controller: _name,
            autofocus: true,
            decoration: InputDecoration(
              labelText: 'Name',
              helperText: taken
                  ? '$name already exists'
                  : merges
                  ? 'Merges into the existing $name. Room filters that name '
                        'either tag then apply to the tracks of both'
                  : name.isEmpty || name == _name.text
                  ? 'Lowercase letters, digits and dashes'
                  : 'Saved as $name',
              helperMaxLines: 3,
            ),
            onChanged: (_) => setState(() {}),
            onSubmitted: (_) => submit(),
          ),
          if (widget.seasonalChoice)
            SwitchListTile(
              key: const Key('tag-name-seasonal'),
              contentPadding: EdgeInsets.zero,
              title: const Text('Seasonal'),
              subtitle: const Text('Plays only while an event names it'),
              value: _seasonal,
              onChanged: (v) => setState(() => _seasonal = v),
            ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const Key('tag-name-ok'),
          onPressed: ok ? submit : null,
          child: Text(merges ? 'Merge' : widget.action),
        ),
      ],
    );
  }
}
