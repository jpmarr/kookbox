import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../domain/roster.dart';
import '../../skin/skin.dart';
import '../../skin/skin_scope.dart';
import '../../state/api.dart';
import '../../state/providers.dart';
import '../../theme/core_tokens.dart';

const _roleOrder = ['listener', 'dj', 'moderator', 'owner'];

enum _Override { inherit, allow, deny }

String roleEditorKey(Person p) {
  final o = p.member?.overrides ?? const {};
  final keys = o.keys.toList()..sort();
  return '${p.userId}|${p.role}|${[for (final k in keys) '$k=${o[k]}'].join(',')}';
}

class RoleEditor extends ConsumerStatefulWidget {
  const RoleEditor({super.key, required this.roomId, required this.person});

  final String roomId;
  final Person person;

  @override
  ConsumerState<RoleEditor> createState() => _RoleEditorState();
}

class _RoleEditorState extends ConsumerState<RoleEditor> {
  late String _role = widget.person.role;
  late final Map<String, bool> _was =
      widget.person.member?.overrides ?? const {};
  late final Map<String, _Override> _now = {
    for (final e in _was.entries)
      e.key: e.value ? _Override.allow : _Override.deny,
  };
  String? _error;
  bool _busy = false;

  MemberManage get _manage => widget.person.manage ?? const MemberManage();

  bool get _demoting =>
      _roleOrder.indexOf(_role) < _roleOrder.indexOf(widget.person.role);

  Map<String, bool> get _base => _demoting ? const {} : _was;

  void _pickRole(String role) => setState(() {
    final wasDemoting = _demoting;
    _role = role;
    if (_demoting == wasDemoting) return;
    _now
      ..clear()
      ..addAll({
        for (final e in _base.entries)
          e.key: e.value ? _Override.allow : _Override.deny,
      });
  });

  List<String> get _perms => [
    for (final p in permissionLabels.keys)
      if (p != 'join' && (_manage.grantable.contains(p) || _was.containsKey(p)))
        p,
  ];

  _Override _state(String p) => _now[p] ?? _Override.inherit;

  bool _can(String p, _Override o) {
    final grantable = _manage.grantable.contains(p);
    return switch (o) {
      _Override.allow => grantable || _base[p] == true,
      _Override.inherit => grantable || _base[p] != false,
      _Override.deny => true,
    };
  }

  Future<void> _save() async {
    final changes = <String, bool?>{};
    for (final p in {..._base.keys, ..._now.keys}) {
      final before = _base[p];
      final after = switch (_state(p)) {
        _Override.allow => true,
        _Override.deny => false,
        _Override.inherit => null,
      };
      if (before != after) changes[p] = after;
    }
    final role = _role != widget.person.role ? _role : null;
    if (role == null && changes.isEmpty) return;
    final messenger = ScaffoldMessenger.maybeOf(context);
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref
          .read(apiProvider)
          .setMember(
            widget.roomId,
            widget.person.userId,
            role: role,
            overrides: changes.isEmpty ? null : changes,
          );
      if (messenger != null) {
        toastVia(
          messenger,
          ToastData("Saved ${displayName(widget.person)}'s permissions"),
        );
      }
    } on ApiError catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final danger = context.tokens.color(Tk.danger);
    final roles =
        {
          ..._manage.roles,
          widget.person.role,
        }.where((r) => r.isNotEmpty).toList()..sort(
          (a, b) => _roleOrder.indexOf(a).compareTo(_roleOrder.indexOf(b)),
        );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SegmentedButton<String>(
          key: const Key('role-picker'),
          segments: [
            for (final r in roles)
              ButtonSegment(
                value: r,
                label: Text(r),
                enabled: _manage.roles.contains(r),
              ),
          ],
          selected: {_role},
          onSelectionChanged: (s) => _pickRole(s.first),
        ),
        if (_demoting && _was.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              'Lowering the role clears their permission overrides.',
              style: text.bodySmall?.copyWith(color: danger),
            ),
          ),
        const SizedBox(height: 16),
        Text('Overrides', style: text.labelLarge),
        for (final p in _perms)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              children: [
                Expanded(child: Text(permissionLabels[p] ?? p)),
                SegmentedButton<_Override>(
                  key: Key('override-$p'),
                  showSelectedIcon: false,
                  segments: [
                    for (final o in _Override.values)
                      ButtonSegment(
                        value: o,
                        label: Text(switch (o) {
                          _Override.inherit => 'Role',
                          _Override.allow => 'Allow',
                          _Override.deny => 'Deny',
                        }),
                        enabled: _can(p, o),
                      ),
                  ],
                  selected: {_state(p)},
                  onSelectionChanged: (s) => setState(() => _now[p] = s.first),
                ),
              ],
            ),
          ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(_error!, style: TextStyle(color: danger)),
          ),
        const SizedBox(height: 12),
        Align(
          alignment: Alignment.centerRight,
          child: FilledButton(
            key: const Key('role-save'),
            onPressed: _busy ? null : _save,
            child: const Text('Save'),
          ),
        ),
      ],
    );
  }
}
