import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../domain/tag_edit.dart';
import '../../../net/room_connection.dart';
import '../../../protocol/protocol.dart';

/// Edits the library tags of [targets]; resolves to how many tracks changed, or null when nothing was applied.
Future<int?> showTagSheet(
  BuildContext context, {
  required Future<Result> Function(Command) send,
  required List<TagTarget> targets,
  required String title,
}) => showModalBottomSheet<int>(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  builder: (_) => TagSheet(send: send, targets: targets, title: title),
);

class TagSheet extends StatefulWidget {
  const TagSheet({
    super.key,
    required this.send,
    required this.targets,
    required this.title,
  });

  final Future<Result> Function(Command) send;
  final List<TagTarget> targets;
  final String title;

  @override
  State<TagSheet> createState() => _TagSheetState();
}

class _TagSheetState extends State<TagSheet> {
  final _name = TextEditingController();
  TagEdit? _edit;
  Set<String> _seasonal = const {};
  String? _error;
  var _saving = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final (summary, all) = await (
        widget.send(Command(tagSummary: TagSummary(targets: widget.targets))),
        widget.send(Command(listTags: ListTags())),
      ).wait;
      if (!mounted) return;
      setState(() {
        _seasonal = {
          for (final t in all.listTags.tags)
            if (t.seasonal) t.name,
        };
        _edit = TagEdit(summary.tagSummary.tracks, {
          for (final c in summary.tagSummary.tags) c.name: c.tracks,
        }, all.listTags.tags.map((t) => t.name));
      });
    } on ParallelWaitError<
      (Result?, Result?),
      (AsyncError?, AsyncError?)
    > catch (e) {
      _fail((e.errors.$1 ?? e.errors.$2)?.error);
    }
  }

  void _fail(Object? e) {
    if (!mounted) return;
    setState(() {
      _saving = false;
      _error = switch (e) {
        CommandError(:final error) when error.detail.isNotEmpty => error.detail,
        _ => 'Could not reach the server',
      };
    });
  }

  void _create() {
    final name = slugify(_name.text);
    if (!_edit!.create(name)) return;
    _name.clear();
    setState(() {});
  }

  Future<void> _apply() async {
    _create();
    final edit = _edit!;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final res = await widget.send(
        Command(
          applyTags: ApplyTags(
            targets: widget.targets,
            add: edit.add,
            remove: edit.remove,
          ),
        ),
      );
      if (mounted && ModalRoute.of(context)?.isCurrent == true) {
        Navigator.of(context).pop(res.applyTags.tracks);
      }
    } catch (e) {
      _fail(e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final edit = _edit;
    final theme = Theme.of(context);
    final tracks = edit?.tracks ?? 0;
    return SingleChildScrollView(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          0,
          20,
          16 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              widget.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleMedium,
            ),
            if (edit != null)
              Text(
                tracks == 1 ? '1 track' : '$tracks tracks',
                style: theme.textTheme.bodySmall,
              ),
            const SizedBox(height: 12),
            if (edit == null && _error == null)
              const Center(child: CircularProgressIndicator())
            else if (edit != null) ...[
              ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight:
                      (MediaQuery.sizeOf(context).height -
                          MediaQuery.viewInsetsOf(context).bottom) *
                      .35,
                ),
                child: SingleChildScrollView(
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      for (final name in edit.names)
                        _TagToggle(
                          name: name,
                          state: edit[name],
                          seasonal: _seasonal.contains(name),
                          onTap: tracks == 0 || _saving
                              ? null
                              : () => setState(() => edit.toggle(name)),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                key: const Key('tag-new'),
                controller: _name,
                enabled: tracks > 0 && !_saving,
                decoration: InputDecoration(
                  labelText: 'New tag',
                  helperText: 'Lowercase letters, digits and dashes',
                  suffixIcon: IconButton(
                    key: const Key('tag-new-add'),
                    tooltip: 'Add tag',
                    icon: const Icon(Icons.add),
                    onPressed: _create,
                  ),
                ),
                onSubmitted: (_) => _create(),
              ),
            ],
            if (_error case final error?)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  error,
                  style: TextStyle(color: theme.colorScheme.error),
                ),
              ),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Cancel'),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  key: const Key('tag-apply'),
                  onPressed: edit != null && edit.changed && !_saving
                      ? _apply
                      : null,
                  child: const Text('Apply'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _TagToggle extends StatelessWidget {
  const _TagToggle({
    required this.name,
    required this.state,
    required this.seasonal,
    required this.onTap,
  });

  final String name;
  final TagState state;
  final bool seasonal;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => FilterChip(
    key: Key('tag-toggle-$name'),
    avatar: Icon(switch (state) {
      TagState.all => Icons.check_box,
      TagState.some => Icons.indeterminate_check_box,
      TagState.none => Icons.check_box_outline_blank,
    }, size: 18),
    showCheckmark: false,
    selected: state != TagState.none,
    tooltip: switch (state) {
      TagState.all => 'Every track has $name',
      TagState.some => 'Some tracks have $name',
      TagState.none => 'No track has $name',
    },
    label: Text(seasonal ? '$name · seasonal' : name),
    onSelected: onTap == null ? null : (_) => onTap!(),
  );
}
