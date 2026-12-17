import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../net/room_connection.dart';
import '../../protocol/protocol.dart' as pb;
import '../../skin/registry.dart';
import '../../skin/skin.dart';
import '../../state/providers.dart';
import '../../theme/presets.dart';
import '../../theme/server_theme.dart';
import '../../theme/tokens.dart';

Future<void> showThemeSettings(BuildContext context, String roomId) =>
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => ThemeSettingsSheet(roomId: roomId),
    );

class ThemeSettingsSheet extends ConsumerStatefulWidget {
  const ThemeSettingsSheet({super.key, required this.roomId});

  final String roomId;

  @override
  ConsumerState<ThemeSettingsSheet> createState() => _ThemeSettingsSheetState();
}

class _ThemeSettingsSheetState extends ConsumerState<ThemeSettingsSheet> {
  String _skinId = defaultSkinId;
  bool _loaded = false;
  final _json = TextEditingController();
  List<TokenError> _errors = const [];
  String? _serverError;
  bool _saving = false;

  void _load(pb.ResolvedTheme? current) {
    final skins = ref.read(skinRegistryProvider);
    final theme = current == null ? null : themeFromProto(current, skins);
    _skinId = theme?.skinId ?? defaultSkinId;
    final overrides = theme == null
        ? const <String, Object?>{}
        : themeOverrides(skins[_skinId]!, theme.tokens);
    _json.text = overrides.isEmpty
        ? ''
        : const JsonEncoder.withIndent('  ').convert(overrides);
    _validate();
    _loaded = true;
  }

  @override
  void dispose() {
    _json.dispose();
    super.dispose();
  }

  Skin get _skin => ref.read(skinRegistryProvider)[_skinId]!;

  void _validate() {
    final text = _json.text.trim();
    _errors = text.isEmpty ? const [] : _skin.schema.decode(text).errors;
    _serverError = null;
  }

  Future<void> _apply() async {
    setState(() => _saving = true);
    String? error;
    try {
      await ref
          .read(roomProvider(widget.roomId).notifier)
          .send(
            pb.Command(
              updateRoomTheme: pb.UpdateRoomTheme(
                skinId: _skinId,
                tokensJson: _json.text.trim(),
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
    });
    if (error == null && (ModalRoute.of(context)?.isCurrent ?? false)) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final skins = ref.watch(skinRegistryProvider);
    final view = ref.watch(roomProvider(widget.roomId));
    final live = view.status == LinkStatus.live;
    final text = Theme.of(context).textTheme;
    if (!_loaded && view.room.hasSnapshot) _load(view.room.theme);
    if (!_loaded) {
      return const Padding(
        padding: EdgeInsets.all(32),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    final editable = !_saving;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        0,
        20,
        20 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Room theme', style: text.titleLarge),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              key: const Key('theme-skin'),
              initialValue: _skinId,
              decoration: const InputDecoration(labelText: 'Skin'),
              items: [
                for (final s in skins.values)
                  DropdownMenuItem(value: s.id, child: Text(s.name)),
              ],
              onChanged: editable
                  ? (id) => setState(() {
                      _skinId = id ?? defaultSkinId;
                      _validate();
                    })
                  : null,
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              children: [
                for (final MapEntry(:key, :value) in themePresets.entries)
                  ActionChip(
                    key: Key('theme-preset-$key'),
                    label: Text(key),
                    onPressed: editable
                        ? () => setState(() {
                            _json.text = value ?? '';
                            _validate();
                          })
                        : null,
                  ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('theme-json'),
              controller: _json,
              enabled: editable,
              minLines: 4,
              maxLines: 12,
              decoration: const InputDecoration(
                labelText: 'Token overrides (JSON)',
                hintText: '{"color.accent": "#FF7A45"}',
              ),
              onChanged: (_) => setState(_validate),
            ),
            for (final e in [..._errors.map((e) => '$e'), ?_serverError])
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  e,
                  style: text.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.error,
                  ),
                ),
              ),
            const SizedBox(height: 16),
            FilledButton(
              key: const Key('theme-apply'),
              onPressed: live && _errors.isEmpty && !_saving ? _apply : null,
              child: Text(_saving ? 'Applying…' : 'Apply to the room'),
            ),
          ],
        ),
      ),
    );
  }
}
