import 'dart:collection';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../net/room_connection.dart';
import '../../protocol/protocol.dart' as pb;
import '../../skin/registry.dart';
import '../../skin/skin.dart';
import '../../skin/skin_scope.dart';
import '../../state/providers.dart';
import '../../theme/contrast.dart';
import '../../theme/core_tokens.dart';
import '../../theme/presets.dart';
import '../../theme/resolver.dart';
import '../../theme/server_theme.dart';
import 'admin_ui.dart';
import 'contrast_panel.dart';
import 'saved_themes.dart';
import 'theme_preview.dart';
import 'token_controls.dart';

String encodeOverrides(Map<String, Object?> values) =>
    values.isEmpty ? '' : jsonEncode(SplayTreeMap.of(values));

class ThemeTab extends ConsumerStatefulWidget {
  const ThemeTab({super.key, required this.roomId, required this.dirty});

  final String roomId;

  final ValueNotifier<bool> dirty;

  @override
  ConsumerState<ThemeTab> createState() => _ThemeTabState();
}

class _ThemeTabState extends ConsumerState<ThemeTab> {
  bool _loaded = false, _saving = false;
  String _skinId = defaultSkinId;
  Map<String, Object?> _values = {};
  late (String, String) _saved;
  String? _serverError;
  PreviewMode _mode = PreviewMode.phone;
  final _unparsed = <String>{};

  void _setUnparsed(String key, bool bad) {
    if (!mounted) return;
    setState(() => bad ? _unparsed.add(key) : _unparsed.remove(key));
  }

  (String, String) _savedOf(pb.ResolvedTheme? current) {
    if (current == null) return (defaultSkinId, '');
    final skins = ref.read(skinRegistryProvider);
    return (
      themeFromProto(current, skins).skinId,
      encodeOverrides(roomOverrides(current, skins)),
    );
  }

  void _load(pb.ResolvedTheme? current) {
    final skins = ref.read(skinRegistryProvider);
    _skinId = current == null
        ? defaultSkinId
        : themeFromProto(current, skins).skinId;
    _values = current == null ? {} : {...roomOverrides(current, skins)};
    _saved = (_skinId, encodeOverrides(_values));
    _loaded = true;
  }

  void _edit(void Function() change) {
    setState(() {
      change();
      _serverError = null;
    });
    widget.dirty.value = (_skinId, encodeOverrides(_values)) != _saved;
  }

  void _setSkin(String id) => _edit(() {
    final specs = ref.read(skinRegistryProvider)[id]!.schema.specs;
    _skinId = id;
    _values.removeWhere((k, _) => !specs.containsKey(k));
  });

  Future<void> _save() async {
    setState(() => _saving = true);
    String? error;
    final sent = (_skinId, encodeOverrides(_values));
    try {
      await ref
          .read(roomProvider(widget.roomId).notifier)
          .send(
            pb.Command(
              updateRoomTheme: pb.UpdateRoomTheme(
                skinId: sent.$1,
                tokensJson: sent.$2,
              ),
            ),
          );
    } on CommandError catch (e) {
      error = e.error.detail.isEmpty ? '$e' : e.error.detail;
    } catch (e) {
      error = '$e';
    }
    if (!mounted) return;
    setState(() {
      _saving = false;
      _serverError = error;
      if (error == null) _saved = sent;
    });
    widget.dirty.value = (_skinId, encodeOverrides(_values)) != _saved;
    if (error == null) {
      showToast(context, ToastData('Saved to the room'));
    }
  }

  void _pick(pb.SavedTheme t) => _edit(() {
    _skinId = t.skinId;
    _values = (jsonDecode(t.tokensJson) as Map).cast<String, Object?>();
  });

  Future<void> _changeSaved(
    String what,
    String done,
    pb.Command command,
  ) async {
    String? error;
    try {
      await ref.read(roomProvider(widget.roomId).notifier).send(command);
    } on CommandError catch (e) {
      error = e.error.detail.isEmpty ? '$e' : e.error.detail;
    } catch (_) {
      error = 'Lost the connection';
    }
    if (!mounted) return;
    ref.invalidate(savedThemesProvider(widget.roomId));
    showToast(
      context,
      error == null
          ? ToastData(done)
          : ToastData('Could not $what: $error', kind: ToastKind.error),
    );
  }

  List<String> _savedNames({String? except}) => [
    for (final t
        in ref.read(savedThemesProvider(widget.roomId)).value ??
            const <pb.SavedTheme>[])
      if (t.name != except) t.name,
  ];

  Future<void> _saveAs() async {
    final draft = (_skinId, encodeOverrides(_values));
    final answer = await showDialog<(ThemeNameAction, String)>(
      context: context,
      builder: (_) => ThemeNameDialog.saveAs(otherNames: _savedNames()),
    );
    if (answer == null || !mounted) return;
    final (_, name) = answer;
    await _changeSaved(
      'save $name',
      'Saved as $name',
      pb.Command(
        saveTheme: pb.SaveTheme(
          theme: pb.SavedTheme(
            name: name,
            skinId: draft.$1,
            tokensJson: draft.$2,
          ),
        ),
      ),
    );
  }

  Future<void> _manage(pb.SavedTheme t) async {
    final answer = await showDialog<(ThemeNameAction, String)>(
      context: context,
      builder: (_) => ThemeNameDialog.manage(
        initial: t.name,
        otherNames: _savedNames(except: t.name),
      ),
    );
    if (answer == null || !mounted) return;
    final (action, name) = answer;
    await switch (action) {
      ThemeNameAction.save => _changeSaved(
        'rename ${t.name}',
        'Renamed to $name',
        pb.Command(
          renameSavedTheme: pb.RenameSavedTheme(from: t.name, to: name),
        ),
      ),
      ThemeNameAction.delete => _changeSaved(
        'delete ${t.name}',
        'Deleted ${t.name}',
        pb.Command(deleteSavedTheme: pb.DeleteSavedTheme(name: t.name)),
      ),
    };
  }

  void _discard() => _edit(() {
    _skinId = _saved.$1;
    _values = _saved.$2.isEmpty
        ? {}
        : (jsonDecode(_saved.$2) as Map).cast<String, Object?>();
  });

  @override
  Widget build(BuildContext context) {
    final view = ref.watch(roomProvider(widget.roomId));
    if (view.room.hasSnapshot &&
        (!_loaded || !widget.dirty.value && !_saving)) {
      final current = view.room.theme;
      if (!_loaded || _savedOf(current) != _saved) _load(current);
    }
    if (!_loaded) return const Center(child: CircularProgressIndicator());

    final skins = ref.watch(skinRegistryProvider);
    final skin = skins[_skinId]!;
    final validation = skin.schema.validate(_values);
    final theme = resolveTheme(skin, room: validation.patch);
    final results = checkContrast(skin.contrastPairs, theme.tokens);
    final failing = [
      for (final r in results)
        if (!r.passes) r,
    ];
    final errors = {for (final e in validation.errors) e.key ?? '': e.message};
    final live = view.status == LinkStatus.live;
    final savedThemes = ref.watch(savedThemesProvider(widget.roomId));
    final valid =
        live &&
        !_saving &&
        errors.isEmpty &&
        _unparsed.isEmpty &&
        failing.isEmpty;

    final editor = TokenEditor(
      skin: skin,
      tokens: theme.tokens,
      overridden: _values.keys.toSet(),
      enabled: !_saving,
      errors: errors,
      failures: failing,
      onInvalid: _setUnparsed,
      onChanged: (key, json) => _edit(() {
        if (json == null) {
          _values.remove(key);
        } else {
          _values[key] = json;
        }
      }),
    );
    final toolbar = _Toolbar(
      savedThemes: savedThemes,
      skins: skins,
      skinId: _skinId,
      values: _values,
      enabled: !_saving,
      onSkin: _setSkin,
      onValues: (v) => _edit(() => _values = v),
      onPickSaved: _pick,
      onManageSaved: _manage,
      onRetrySaved: () => ref.invalidate(savedThemesProvider(widget.roomId)),
      onJsonInvalid: (bad) => _setUnparsed('json', bad),
    );
    final contrast = ContrastPanel(results: results);
    final modes = _ModeTabs(
      mode: _mode,
      onChanged: (m) => setState(() => _mode = m),
    );
    final saveBar = _SaveBar(
      problem:
          _serverError ??
          (_unparsed.contains('json')
              ? 'Fix the JSON to save'
              : _unparsed.isNotEmpty
              ? 'Finish typing the colour to save'
              : errors.isNotEmpty
              ? 'Fix the invalid tokens to save'
              : failing.isEmpty
              ? null
              : 'Fix ${failing.length} contrast '
                    '${failing.length == 1 ? 'issue' : 'issues'} to save'),
      serverError: _serverError != null,
      saving: _saving,
      canSaveAs: valid && savedThemes.hasValue,
      canSave: valid && widget.dirty.value,
      canDiscard: widget.dirty.value && !_saving,
      onSaveAs: _saveAs,
      onSave: _save,
      onDiscard: _discard,
    );

    return LayoutBuilder(
      builder: (context, box) {
        final Widget body;
        if (box.maxWidth >= 1180) {
          body = Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 520,
                child: ListView(
                  padding: const EdgeInsets.only(bottom: 24),
                  children: [toolbar, const SizedBox(height: 12), editor],
                ),
              ),
              const SizedBox(width: 24),
              Expanded(
                child: Column(
                  children: [
                    modes,
                    const SizedBox(height: 14),
                    Expanded(
                      child: Center(
                        child: ThemePreview(
                          key: const Key('theme-preview'),
                          skin: skin,
                          theme: theme,
                          mode: _mode,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 24),
              SizedBox(
                width: 340,
                child: ListView(
                  children: [
                    contrast,
                    const SizedBox(height: 14),
                    AdminPanel(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          SectionTitle(
                            _mode == PreviewMode.display ? 'Phone' : 'Display',
                          ),
                          ThemePreview(
                            skin: skin,
                            theme: theme,
                            mode: _mode == PreviewMode.display
                                ? PreviewMode.phone
                                : PreviewMode.display,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          );
        } else if (box.maxWidth >= 760) {
          body = Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.only(bottom: 24),
                  children: [toolbar, const SizedBox(height: 12), editor],
                ),
              ),
              const SizedBox(width: 20),
              SizedBox(
                width: 340,
                child: ListView(
                  children: [
                    modes,
                    const SizedBox(height: 12),
                    ThemePreview(
                      key: const Key('theme-preview'),
                      skin: skin,
                      theme: theme,
                      mode: _mode,
                    ),
                    const SizedBox(height: 14),
                    contrast,
                  ],
                ),
              ),
            ],
          );
        } else {
          body = ListView(
            padding: const EdgeInsets.only(bottom: 24),
            children: [
              _PreviewStrip(skin: skin, theme: theme, failing: failing.length),
              const SizedBox(height: 12),
              toolbar,
              const SizedBox(height: 12),
              editor,
              contrast,
            ],
          );
        }
        return Column(
          children: [
            Expanded(child: body),
            const SizedBox(height: 10),
            saveBar,
          ],
        );
      },
    );
  }
}

class _Toolbar extends StatelessWidget {
  const _Toolbar({
    required this.savedThemes,
    required this.skins,
    required this.skinId,
    required this.values,
    required this.enabled,
    required this.onSkin,
    required this.onValues,
    required this.onPickSaved,
    required this.onManageSaved,
    required this.onRetrySaved,
    required this.onJsonInvalid,
  });

  final AsyncValue<List<pb.SavedTheme>> savedThemes;
  final Map<String, Skin> skins;
  final String skinId;
  final Map<String, Object?> values;
  final bool enabled;
  final ValueChanged<String> onSkin;
  final ValueChanged<Map<String, Object?>> onValues;
  final ValueChanged<pb.SavedTheme> onPickSaved, onManageSaved;
  final VoidCallback onRetrySaved;
  final ValueChanged<bool> onJsonInvalid;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Wrap(
        spacing: 8,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          SegmentedButton<String>(
            key: const Key('theme-skin'),
            showSelectedIcon: false,
            segments: [
              for (final s in skins.values)
                ButtonSegment(value: s.id, label: Text(s.name)),
            ],
            selected: {skinId},
            onSelectionChanged: enabled ? (v) => onSkin(v.single) : null,
          ),
          for (final MapEntry(:key, :value) in themePresetsFor(skinId).entries)
            ActionChip(
              key: Key('theme-preset-$key'),
              label: Text(key),
              onPressed: enabled
                  ? () => onValues(
                      value == null
                          ? {}
                          : (jsonDecode(value) as Map).cast<String, Object?>(),
                    )
                  : null,
            ),
          ActionChip(
            key: const Key('theme-reset-all'),
            avatar: const Icon(Icons.restart_alt, size: 16),
            label: const Text('Reset all'),
            onPressed: enabled && values.isNotEmpty ? () => onValues({}) : null,
          ),
        ],
      ),
      SavedThemeChips(
        saved: savedThemes,
        skins: skins,
        skinId: skinId,
        enabled: enabled,
        onPick: onPickSaved,
        onManage: onManageSaved,
        onRetry: onRetrySaved,
      ),
      _AdvancedJson(
        values: values,
        enabled: enabled,
        onValues: onValues,
        onInvalid: onJsonInvalid,
      ),
    ],
  );
}

class _AdvancedJson extends StatefulWidget {
  const _AdvancedJson({
    required this.values,
    required this.enabled,
    required this.onValues,
    required this.onInvalid,
  });

  final Map<String, Object?> values;
  final bool enabled;
  final ValueChanged<Map<String, Object?>> onValues;
  final ValueChanged<bool> onInvalid;

  @override
  State<_AdvancedJson> createState() => _AdvancedJsonState();
}

class _AdvancedJsonState extends State<_AdvancedJson> {
  final _c = TextEditingController();
  final _focus = FocusNode();
  String? _error;

  String _pretty(Map<String, Object?> v) => v.isEmpty
      ? ''
      : const JsonEncoder.withIndent('  ').convert(SplayTreeMap.of(v));

  @override
  void initState() {
    super.initState();
    _c.text = _pretty(widget.values);
  }

  @override
  void didUpdateWidget(_AdvancedJson old) {
    super.didUpdateWidget(old);
    if (_focus.hasFocus) return;
    _c.text = _pretty(widget.values);
    if (_error != null) {
      _error = null;
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => widget.onInvalid(false),
      );
    }
  }

  @override
  void dispose() {
    if (_error != null) {
      final report = widget.onInvalid;
      WidgetsBinding.instance.addPostFrameCallback((_) => report(false));
    }
    _c.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _changed(String s) {
    if (s.trim().isEmpty) {
      setState(() => _error = null);
      widget.onInvalid(false);
      widget.onValues({});
      return;
    }
    try {
      final v = jsonDecode(s);
      if (v is! Map) throw const FormatException('expected a JSON object');
      setState(() => _error = null);
      widget.onInvalid(false);
      widget.onValues(v.cast<String, Object?>());
    } on FormatException catch (e) {
      setState(() => _error = 'Not valid JSON: ${e.message}');
      widget.onInvalid(true);
    }
  }

  @override
  Widget build(BuildContext context) => ExpansionTile(
    key: const Key('theme-advanced'),
    tilePadding: const EdgeInsets.symmetric(horizontal: 4),
    title: const Text('Advanced (JSON)'),
    children: [
      TextField(
        key: const Key('theme-json'),
        controller: _c,
        focusNode: _focus,
        enabled: widget.enabled,
        minLines: 3,
        maxLines: 12,
        style: const TextStyle(fontFamily: 'monospace', fontSize: 12.5),
        decoration: InputDecoration(
          hintText: '{"color.accent": "#FF7A45"}',
          errorText: _error,
          border: const OutlineInputBorder(),
        ),
        onChanged: _changed,
      ),
      const SizedBox(height: 8),
    ],
  );
}

class _ModeTabs extends StatelessWidget {
  const _ModeTabs({required this.mode, required this.onChanged});

  final PreviewMode mode;
  final ValueChanged<PreviewMode> onChanged;

  @override
  Widget build(BuildContext context) => SegmentedButton<PreviewMode>(
    key: const Key('preview-mode'),
    showSelectedIcon: false,
    segments: [
      for (final MapEntry(:key, :value) in previewModeLabels.entries)
        ButtonSegment(value: key, label: Text(value)),
    ],
    selected: {mode},
    onSelectionChanged: (v) => onChanged(v.single),
  );
}

class _PreviewStrip extends StatelessWidget {
  const _PreviewStrip({
    required this.skin,
    required this.theme,
    required this.failing,
  });

  final Skin skin;
  final ResolvedTheme theme;
  final int failing;

  @override
  Widget build(BuildContext context) => InkWell(
    key: const Key('preview-strip'),
    borderRadius: BorderRadius.circular(context.tokens.number(Tk.radiusPanel)),
    onTap: () => showDialog<void>(
      context: context,
      builder: (_) => _PreviewDialog(skin: skin, theme: theme),
    ),
    child: AdminPanel(
      padding: const EdgeInsets.all(10),
      child: Row(
        children: [
          SizedBox(
            width: 92,
            child: ThemePreview(
              key: const Key('theme-preview'),
              skin: skin,
              theme: theme,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Live preview',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 4),
                const Text('Tap to expand · Phone / Poll / Display'),
                const SizedBox(height: 8),
                StatusChip(
                  failing == 0
                      ? 'All readable'
                      : '$failing contrast ${failing == 1 ? 'issue' : 'issues'}',
                  tone: failing == 0 ? ChipTone.good : ChipTone.bad,
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

class _PreviewDialog extends StatefulWidget {
  const _PreviewDialog({required this.skin, required this.theme});

  final Skin skin;
  final ResolvedTheme theme;

  @override
  State<_PreviewDialog> createState() => _PreviewDialogState();
}

class _PreviewDialogState extends State<_PreviewDialog> {
  PreviewMode _mode = PreviewMode.phone;

  @override
  Widget build(BuildContext context) => Dialog(
    insetPadding: const EdgeInsets.all(16),
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _ModeTabs(mode: _mode, onChanged: (m) => setState(() => _mode = m)),
          const SizedBox(height: 12),
          Flexible(
            child: ThemePreview(
              skin: widget.skin,
              theme: widget.theme,
              mode: _mode,
            ),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
        ],
      ),
    ),
  );
}

class _SaveBar extends StatelessWidget {
  const _SaveBar({
    required this.problem,
    required this.serverError,
    required this.saving,
    required this.canSaveAs,
    required this.canSave,
    required this.canDiscard,
    required this.onSaveAs,
    required this.onSave,
    required this.onDiscard,
  });

  final String? problem;
  final bool serverError, saving, canSaveAs, canSave, canDiscard;
  final VoidCallback onSaveAs, onSave, onDiscard;

  @override
  Widget build(BuildContext context) => Wrap(
    alignment: WrapAlignment.end,
    crossAxisAlignment: WrapCrossAlignment.center,
    spacing: 10,
    runSpacing: 8,
    children: [
      if (problem case final p?)
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: serverError
              ? Text(
                  p,
                  key: const Key('theme-server-error'),
                  style: TextStyle(color: context.tokens.color(Tk.danger)),
                )
              : StatusChip(p, tone: ChipTone.bad),
        ),
      OutlinedButton(
        key: const Key('theme-discard'),
        onPressed: canDiscard ? onDiscard : null,
        child: const Text('Discard'),
      ),
      OutlinedButton(
        key: const Key('theme-save-as'),
        onPressed: canSaveAs ? onSaveAs : null,
        child: const Text('Save as…'),
      ),
      FilledButton(
        key: const Key('theme-apply'),
        onPressed: canSave ? onSave : null,
        child: Text(saving ? 'Saving…' : 'Save to room'),
      ),
    ],
  );
}
