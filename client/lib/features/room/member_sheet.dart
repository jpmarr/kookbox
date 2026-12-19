import 'package:clock/clock.dart';
import 'package:fixnum/fixnum.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../domain/roster.dart';
import '../../net/room_connection.dart';
import '../../protocol/protocol.dart';
import '../../skin/skin.dart';
import '../../skin/skin_scope.dart';
import '../../state/api.dart';
import '../../state/providers.dart';
import '../../theme/core_tokens.dart';
import '../../ui/avatar.dart';
import 'avatar_editor.dart';
import 'devices_sheet.dart';
import 'toast_prefs_section.dart';

enum MemberAction {
  chart,
  editProfile,
  devices,
  roles,
  removePicture,
  ban,
  unban,
}

List<MemberAction> memberActions(
  Person p, {
  required bool canHandoff,
  bool chart = false,
}) => [
  if (chart) MemberAction.chart,
  if (p.self) MemberAction.editProfile,
  if (p.self && canHandoff) MemberAction.devices,
  if (p.manage?.edit ?? false) MemberAction.roles,
  if (!p.self &&
      (p.manage?.edit ?? false) &&
      Avatar.pictureHash(p.avatar) != null)
    MemberAction.removePicture,
  if ((p.manage?.ban ?? false) && p.ban == null) MemberAction.ban,
  if ((p.manage?.ban ?? false) && p.ban != null) MemberAction.unban,
];

Future<void> showMemberSheet(
  BuildContext context, {
  required String roomId,
  required Person person,
  required Future<Result> Function(Command) send,
  required int Function() serverOffsetMs,
  ValueChanged<String>? onChart,
}) async {
  final picked = await showModalBottomSheet<MemberAction>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (_) => MemberSheet(
      person: person,
      serverOffsetMs: serverOffsetMs(),
      chart: onChart != null,
    ),
  );
  if (picked == null || !context.mounted) return;
  final target = BanTarget(userId: person.userId);
  switch (picked) {
    case MemberAction.chart:
      onChart?.call(person.userId);
    case MemberAction.editProfile:
      await showProfileSheet(context);
    case MemberAction.devices:
      await showDevices(context);
    case MemberAction.roles:
      await showModalBottomSheet<void>(
        context: context,
        showDragHandle: true,
        isScrollControlled: true,
        builder: (_) => RoleSheet(roomId: roomId, person: person),
      );
    case MemberAction.removePicture:
      await _removePicture(context, roomId, person);
    case MemberAction.ban:
      final ban = await showDialog<Ban>(
        context: context,
        builder: (_) => BanDialog(
          name: displayName(person),
          avatar: person.avatar,
          target: target,
          serverOffsetMs: serverOffsetMs,
        ),
      );
      if (ban != null && context.mounted) {
        await _command(
          context,
          send,
          Command(ban: ban),
          'Could not ban ${displayName(person)}',
        );
      }
    case MemberAction.unban:
      await _command(
        context,
        send,
        Command(unban: Unban(target: target)),
        "Could not lift ${displayName(person)}'s ban",
      );
  }
}

Future<void> _removePicture(
  BuildContext context,
  String roomId,
  Person person,
) async {
  final name = displayName(person);
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text("Remove $name's picture?"),
      content: Text("$name's icon shows instead. $name can upload a new one."),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const Key('remove-picture-confirm'),
          onPressed: () => Navigator.pop(context, true),
          child: const Text('Remove'),
        ),
      ],
    ),
  );
  if (ok != true || !context.mounted) return;
  final messenger = ScaffoldMessenger.maybeOf(context);
  try {
    await ProviderScope.containerOf(
      context,
      listen: false,
    ).read(apiProvider).removeMemberPicture(roomId, person.userId);
  } catch (e) {
    if (messenger != null) {
      toastVia(
        messenger,
        ToastData(
          "Could not remove $name's picture: ${e is ApiError ? e.message : e}",
          kind: ToastKind.error,
        ),
      );
    }
  }
}

Future<void> _command(
  BuildContext context,
  Future<Result> Function(Command) send,
  Command cmd,
  String failure,
) async {
  final messenger = ScaffoldMessenger.maybeOf(context);
  try {
    await send(cmd);
  } catch (e) {
    final why = e is CommandError && e.error.detail.isNotEmpty
        ? e.error.detail
        : '$e';
    if (messenger != null) {
      toastVia(messenger, ToastData('$failure: $why', kind: ToastKind.error));
    }
  }
}

class MemberSheet extends ConsumerWidget {
  const MemberSheet({
    super.key,
    required this.person,
    this.serverOffsetMs = 0,
    this.chart = false,
  });

  final Person person;
  final int serverOffsetMs;
  final bool chart;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = person;
    final name = displayName(p);
    final text = Theme.of(context).textTheme;
    final actions = memberActions(
      p,
      canHandoff: ref.watch(sessionProvider).canHandoff,
      chart: chart,
    );
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                AvatarBadge(
                  userId: p.userId,
                  avatar: p.avatar,
                  name: name,
                  size: 60,
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(name, style: text.titleLarge),
                      Text(
                        [
                          if (p.role.isNotEmpty) p.role,
                          p.online ? 'Connected' : 'Offline',
                        ].join(' · '),
                        style: text.bodySmall,
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (p.description.isNotEmpty) ...[
              const SizedBox(height: 14),
              context.skin.balloon(
                context,
                BalloonData(text: p.description, author: name),
              ),
            ],
            if (p.ban != null) ...[
              const SizedBox(height: 10),
              Text(
                banLine(p.ban!, clock.now(), serverOffsetMs: serverOffsetMs),
                key: const Key('member-ban-line'),
                style: text.bodyMedium?.copyWith(
                  color: context.tokens.color(Tk.danger),
                ),
              ),
            ],
            const SizedBox(height: 12),
            for (final a in actions)
              ListTile(
                key: Key('member-${a.name}'),
                contentPadding: EdgeInsets.zero,
                leading: Icon(_icon(a)),
                title: Text(_label(a)),
                textColor: _danger(a) ? context.tokens.color(Tk.danger) : null,
                iconColor: _danger(a) ? context.tokens.color(Tk.danger) : null,
                onTap: () => Navigator.pop(context, a),
              ),
          ],
        ),
      ),
    );
  }
}

bool _danger(MemberAction a) =>
    a == MemberAction.ban || a == MemberAction.removePicture;

String _label(MemberAction a) => switch (a) {
  MemberAction.chart => 'Requests chart',
  MemberAction.editProfile => 'Edit profile…',
  MemberAction.devices => 'My devices & passkeys',
  MemberAction.roles => 'Role & permissions…',
  MemberAction.removePicture => 'Remove picture',
  MemberAction.ban => 'Ban…',
  MemberAction.unban => 'Lift ban',
};

IconData _icon(MemberAction a) => switch (a) {
  MemberAction.chart => Icons.leaderboard_outlined,
  MemberAction.editProfile => Icons.edit_outlined,
  MemberAction.devices => Icons.devices,
  MemberAction.roles => Icons.shield_outlined,
  MemberAction.removePicture => Icons.hide_image_outlined,
  MemberAction.ban => Icons.block,
  MemberAction.unban => Icons.lock_open,
};

enum BanLength { minutes, restOfDay, indefinitely }

class BanDialog extends StatefulWidget {
  const BanDialog({
    super.key,
    required this.name,
    this.avatar,
    required this.target,
    required this.serverOffsetMs,
  });

  final String name;
  final String? avatar;
  final BanTarget target;
  final int Function() serverOffsetMs;

  @override
  State<BanDialog> createState() => _BanDialogState();
}

class _BanDialogState extends State<BanDialog> {
  var _length = BanLength.minutes;
  final _minutes = TextEditingController(text: '15');

  @override
  void dispose() {
    _minutes.dispose();
    super.dispose();
  }

  int? get _mins {
    final n = int.tryParse(_minutes.text.trim());
    return n != null && n > 0 && n <= 60 * 24 * 7 ? n : null;
  }

  Ban? get _ban => switch (_length) {
    BanLength.minutes when _mins != null => Ban(
      target: widget.target,
      untilUnixMs: Int64(
        clock.now().millisecondsSinceEpoch +
            widget.serverOffsetMs() +
            Duration(minutes: _mins!).inMilliseconds,
      ),
    ),
    BanLength.minutes => null,
    BanLength.restOfDay => Ban(target: widget.target, untilRoomMidnight: true),
    BanLength.indefinitely => Ban(target: widget.target),
  };

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Row(
      children: [
        AvatarBadge(
          userId: widget.target.userId,
          avatar: widget.avatar,
          name: widget.name,
          size: 32,
        ),
        const SizedBox(width: 12),
        Flexible(child: Text('Ban ${widget.name}')),
      ],
    ),
    content: RadioGroup<BanLength>(
      groupValue: _length,
      onChanged: (v) => setState(() => _length = v ?? _length),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          RadioListTile(
            key: const Key('ban-minutes'),
            value: BanLength.minutes,
            contentPadding: EdgeInsets.zero,
            title: Row(
              children: [
                const Text('for '),
                SizedBox(
                  width: 56,
                  child: TextField(
                    key: const Key('ban-minutes-field'),
                    controller: _minutes,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    textAlign: TextAlign.center,
                    onChanged: (_) =>
                        setState(() => _length = BanLength.minutes),
                  ),
                ),
                const Text(' minute(s)'),
              ],
            ),
          ),
          const RadioListTile(
            key: Key('ban-rest-of-day'),
            value: BanLength.restOfDay,
            contentPadding: EdgeInsets.zero,
            title: Text('for the rest of the day'),
          ),
          const RadioListTile(
            key: Key('ban-indefinitely'),
            value: BanLength.indefinitely,
            contentPadding: EdgeInsets.zero,
            title: Text('indefinitely'),
          ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        key: const Key('ban-confirm'),
        onPressed: _ban == null ? null : () => Navigator.pop(context, _ban),
        child: const Text('Ban'),
      ),
    ],
  );
}

const _roleOrder = ['listener', 'dj', 'moderator', 'owner'];

enum _Override { inherit, allow, deny }

class RoleSheet extends ConsumerStatefulWidget {
  const RoleSheet({super.key, required this.roomId, required this.person});

  final String roomId;
  final Person person;

  @override
  ConsumerState<RoleSheet> createState() => _RoleSheetState();
}

class _RoleSheetState extends ConsumerState<RoleSheet> {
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
    if (role == null && changes.isEmpty) return Navigator.pop(context);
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
      if (mounted) Navigator.pop(context);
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
    final roles =
        {
          ..._manage.roles,
          widget.person.role,
        }.where((r) => r.isNotEmpty).toList()..sort(
          (a, b) => _roleOrder.indexOf(a).compareTo(_roleOrder.indexOf(b)),
        );
    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          20,
          0,
          20,
          16 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                AvatarBadge(
                  userId: widget.person.userId,
                  avatar: widget.person.avatar,
                  name: displayName(widget.person),
                  size: 32,
                ),
                const SizedBox(width: 12),
                Flexible(
                  child: Text(
                    '${displayName(widget.person)}: role & permissions',
                    style: text.titleMedium,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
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
                  style: text.bodySmall?.copyWith(
                    color: context.tokens.color(Tk.danger),
                  ),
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
                      onSelectionChanged: (s) =>
                          setState(() => _now[p] = s.first),
                    ),
                  ],
                ),
              ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  _error!,
                  style: TextStyle(color: context.tokens.color(Tk.danger)),
                ),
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
        ),
      ),
    );
  }
}

Future<void> showProfileSheet(BuildContext context) =>
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => const ProfileSheet(),
    );

class ProfileSheet extends ConsumerStatefulWidget {
  const ProfileSheet({super.key});

  @override
  ConsumerState<ProfileSheet> createState() => _ProfileSheetState();
}

class _ProfileSheetState extends ConsumerState<ProfileSheet> {
  late final SessionState _session = ref.read(sessionProvider);
  late final _name = TextEditingController(text: _session.name ?? '');
  late final _description = TextEditingController(text: _session.description);
  var _edit = const AvatarEdit();
  late var _publicRatings = _session.publicRatings;
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    _description.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final name = _name.text.trim();
      final description = _description.text.trim();
      final newName = name == (_session.name ?? '') ? null : name;
      final newDescription = description == _session.description
          ? null
          : description;
      final newPublic = _publicRatings == _session.publicRatings
          ? null
          : _publicRatings;
      final profileChanged =
          newName != null ||
          _edit.icon != null ||
          newDescription != null ||
          newPublic != null;
      final pictureChanged = _edit.crop != null || _edit.removePicture;
      if (!profileChanged && !pictureChanged) {
        if (mounted) Navigator.pop(context);
        return;
      }
      final api = ref.read(apiProvider);
      await savePicture(
        _edit,
        upload: api.setPicture,
        remove: api.removePicture,
      );
      _edit = AvatarEdit(icon: _edit.icon);
      if (profileChanged) {
        await api.updateProfile(
          name: newName,
          avatar: _edit.icon?.key,
          description: newDescription,
          publicRatings: newPublic,
        );
      }
      await ref.read(sessionProvider.notifier).refresh();
      if (mounted) Navigator.pop(context);
    } on ApiError catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => SafeArea(
    child: SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        20,
        0,
        20,
        16 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Your profile', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 12),
          TextField(
            key: const Key('profile-name'),
            controller: _name,
            maxLength: 40,
            decoration: const InputDecoration(labelText: 'Name'),
          ),
          AvatarEditor(
            userId: _session.userId,
            name: _session.name ?? '',
            current: _session.avatar,
            onChanged: (e) => setState(() => _edit = e),
          ),
          const SizedBox(height: 16),
          TextField(
            key: const Key('profile-description'),
            controller: _description,
            maxLength: 280,
            minLines: 2,
            maxLines: 4,
            decoration: const InputDecoration(
              labelText: 'About you',
              hintText: 'What should the room know about your music?',
            ),
          ),
          SwitchListTile(
            key: const Key('profile-public-ratings'),
            contentPadding: EdgeInsets.zero,
            title: const Text('Show my ratings to others'),
            subtitle: const Text(
              'Other listeners can filter the library by your stars',
            ),
            value: _publicRatings,
            onChanged: (v) => setState(() => _publicRatings = v),
          ),
          const ToastPrefsSection(),
          if (_error != null)
            Text(
              _error!,
              style: TextStyle(color: context.tokens.color(Tk.danger)),
            ),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerRight,
            child: FilledButton(
              key: const Key('profile-save'),
              onPressed: _busy || _edit.pending ? null : _save,
              child: const Text('Save'),
            ),
          ),
        ],
      ),
    ),
  );
}
