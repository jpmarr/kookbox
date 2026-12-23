import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../net/room_connection.dart';
import '../../protocol/protocol.dart' as pb;
import '../../skin/skin.dart';
import '../../skin/skin_scope.dart';
import '../../state/providers.dart';
import '../../theme/core_tokens.dart';

final savedThemesProvider = FutureProvider.autoDispose
    .family<List<pb.SavedTheme>, String>((ref, roomId) {
      ref.watch(roomJoinsProvider(roomId));
      final live = ref.watch(
        roomProvider(roomId).select((v) => v.status == LinkStatus.live),
      );
      if (!live) return Completer<List<pb.SavedTheme>>().future;
      return ref
          .read(roomProvider(roomId).notifier)
          .send(pb.Command(listSavedThemes: pb.ListSavedThemes()))
          .then((r) => r.listSavedThemes.themes);
    });

class SavedThemeChips extends StatelessWidget {
  const SavedThemeChips({
    super.key,
    required this.saved,
    required this.skins,
    required this.skinId,
    required this.enabled,
    required this.onPick,
    required this.onManage,
    required this.onRetry,
  });

  final AsyncValue<List<pb.SavedTheme>> saved;
  final Map<String, Skin> skins;
  final String skinId;
  final bool enabled;
  final ValueChanged<pb.SavedTheme> onPick, onManage;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final themes = [
      for (final t in saved.value ?? const <pb.SavedTheme>[])
        if (skins.containsKey(t.skinId)) t,
    ];
    if (themes.isEmpty && !saved.hasError) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final t in themes)
            InputChip(
              key: Key('saved-theme-${t.name}'),
              label: Text(
                t.skinId == skinId
                    ? t.name
                    : '${t.name} · ${skins[t.skinId]!.name}',
                style: TextStyle(color: context.tokens.color(Tk.onSurface)),
              ),
              isEnabled: enabled,
              onPressed: () => onPick(t),
              deleteIcon: const Icon(Icons.more_vert, size: 18),
              deleteButtonTooltipMessage: 'Rename or delete',
              onDeleted: () => onManage(t),
            ),
          if (saved.hasError)
            ActionChip(
              key: const Key('saved-themes-retry'),
              avatar: const Icon(Icons.refresh, size: 16),
              label: const Text("Couldn't load saved themes. Retry"),
              onPressed: onRetry,
            ),
        ],
      ),
    );
  }
}

enum ThemeNameAction { save, delete }

class ThemeNameDialog extends StatefulWidget {
  const ThemeNameDialog.saveAs({super.key, required this.otherNames})
    : initial = null;

  const ThemeNameDialog.manage({
    super.key,
    required String this.initial,
    required this.otherNames,
  });

  final String? initial;
  final List<String> otherNames;

  @override
  State<ThemeNameDialog> createState() => _ThemeNameDialogState();
}

class _ThemeNameDialogState extends State<ThemeNameDialog> {
  late final _name = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final manage = widget.initial != null;
    final name = _name.text.trim();
    final taken = widget.otherNames.any(
      (o) => o.toLowerCase() == name.toLowerCase(),
    );
    final ok = name.isNotEmpty && name != widget.initial && !(manage && taken);
    void submit() {
      if (ok) Navigator.pop(context, (ThemeNameAction.save, name));
    }

    return AlertDialog(
      title: Text(manage ? 'Saved theme' : 'Save theme as'),
      content: TextField(
        key: const Key('theme-name'),
        controller: _name,
        autofocus: true,
        maxLength: 40,
        decoration: InputDecoration(
          labelText: 'Name',
          helperText: !taken
              ? 'Every room can use it'
              : manage
              ? 'Another theme has this name'
              : 'Replaces the saved $name',
          helperMaxLines: 2,
        ),
        onChanged: (_) => setState(() {}),
        onSubmitted: (_) => submit(),
      ),
      actions: [
        if (manage)
          TextButton(
            key: const Key('theme-name-delete'),
            onPressed: () => Navigator.pop(context, (
              ThemeNameAction.delete,
              widget.initial!,
            )),
            child: const Text('Delete'),
          ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const Key('theme-name-ok'),
          onPressed: ok ? submit : null,
          child: Text(
            manage
                ? 'Rename'
                : taken
                ? 'Replace'
                : 'Save',
          ),
        ),
      ],
    );
  }
}
