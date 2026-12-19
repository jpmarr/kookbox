import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../domain/event_schedule.dart';
import '../../domain/policy.dart';
import '../../domain/roster.dart';
import '../../net/room_connection.dart';
import '../../protocol/protocol.dart' as pb;
import '../../state/api.dart';
import '../../state/providers.dart';
import 'admin_ui.dart';
import 'policy_widgets.dart';

final policiesProvider = FutureProvider.autoDispose
    .family<pb.GetPoliciesResult, (String, String)>((ref, key) {
      final (roomId, preview) = key;
      ref.watch(roomJoinsProvider(roomId));
      final live = ref.watch(
        roomProvider(roomId).select((v) => v.status == LinkStatus.live),
      );
      if (!live) return Completer<pb.GetPoliciesResult>().future;
      return ref
          .read(roomProvider(roomId).notifier)
          .send(pb.Command(getPolicies: pb.GetPolicies(previewUserId: preview)))
          .then((r) {
            _fetchedAt[r.getPolicies] = DateTime.now();
            return r.getPolicies;
          });
    });

final _fetchedAt = Expando<DateTime>();

DateTime policyRoomNow(pb.GetPoliciesResult r) {
  final at = parseLocal(r.nowLocal) ?? civilNow();
  final fetched = _fetchedAt[r];
  return fetched == null ? at : at.add(DateTime.now().difference(fetched));
}

const quotaLabels = {
  'request_track': 'Request track',
  'request_album': 'Request album',
  'vote': 'Start a vote',
  'skip': 'Skip',
};

const roleLabels = {
  'listener': 'Listener',
  'dj': 'DJ',
  'moderator': 'Moderator',
  'owner': 'Owner',
};

/// `room`, `role:<role>` or `user:<id>`.
typedef Scope = String;
typedef PolicyKey = (Scope, String);

const roomScope = 'room';

Scope scopeOf(pb.ScopedPolicy p) => switch (p.whichScope()) {
  pb.ScopedPolicy_Scope.role => 'role:${p.role}',
  pb.ScopedPolicy_Scope.userId => 'user:${p.userId}',
  _ => roomScope,
};

pb.SetPolicy setPolicyFor(PolicyKey k, List<TimeRule> rules) {
  final (scope, perm) = k;
  final out = pb.SetPolicy(permission: perm);
  if (scope.startsWith('role:')) {
    out.role = scope.substring(5);
  } else if (scope.startsWith('user:')) {
    out.userId = scope.substring(5);
  } else {
    out.roomDefault = true;
  }
  if (rules.isEmpty) {
    out.clear_22 = true;
  } else {
    out.spec = rulesToProto(rules);
  }
  return out;
}

class PolicySection extends ConsumerStatefulWidget {
  const PolicySection({
    super.key,
    required this.roomId,
    required this.dirty,
    this.active = true,
  });

  final String roomId;
  final ValueNotifier<bool> dirty;
  final bool active;

  @override
  ConsumerState<PolicySection> createState() => _PolicySectionState();
}

class _PolicySectionState extends ConsumerState<PolicySection> {
  Scope _scope = roomScope;
  String _perm = quotaPermissions.first;
  final _drafts = <PolicyKey, List<TimeRule>>{};
  final _addedPeople = <String>{};
  String? _preview;
  bool _saving = false;
  String? _error;
  int _gen = 0;
  var _saved = <PolicyKey, List<TimeRule>>{};
  final _invalid = <String>{};

  @override
  void didUpdateWidget(PolicySection old) {
    super.didUpdateWidget(old);
    if (widget.active && !old.active) _reload();
  }

  void _reload() {
    ref.invalidate(policiesProvider((widget.roomId, '')));
    if (_preview ?? ref.read(sessionProvider).userId case final p?) {
      ref.invalidate(policiesProvider((widget.roomId, p)));
    }
  }

  Map<PolicyKey, List<TimeRule>> _savedOf(pb.GetPoliciesResult r) => {
    for (final p in r.policies)
      (scopeOf(p), p.permission): rulesFromProto(p.spec),
  };

  List<TimeRule> _rules(Map<PolicyKey, List<TimeRule>> saved, PolicyKey k) =>
      _drafts[k] ?? saved[k] ?? const [];

  List<PolicyKey> _dirtyKeys(Map<PolicyKey, List<TimeRule>> saved) => [
    for (final MapEntry(:key, :value) in _drafts.entries)
      if (!sameRules(value, saved[key] ?? const [])) key,
  ];

  void _edit(PolicyKey k, List<TimeRule> rules, {bool external = false}) {
    setState(() {
      if (external || rules.length != _rules(_saved, k).length) {
        _invalid.clear();
      }
      if (sameRules(rules, _saved[k] ?? const [])) {
        _drafts.remove(k);
      } else {
        _drafts[k] = rules;
      }
      _error = null;
      if (external) _gen++;
    });
  }

  void _select({Scope? scope, String? perm}) => setState(() {
    _scope = scope ?? _scope;
    _perm = perm ?? _perm;
    _invalid.clear();
  });

  void _validity(String field, bool ok) =>
      setState(() => ok ? _invalid.remove(field) : _invalid.add(field));

  void _syncDirty(Map<PolicyKey, List<TimeRule>> saved) {
    final dirty = _dirtyKeys(saved).isNotEmpty;
    if (widget.dirty.value != dirty) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => widget.dirty.value = dirty,
      );
    }
  }

  void _discard() => setState(() {
    _drafts.clear();
    _invalid.clear();
    _error = null;
    _gen++;
  });

  Future<void> _save(Map<PolicyKey, List<TimeRule>> saved) async {
    if (_invalid.isNotEmpty) {
      setState(() => _error = 'Fix the highlighted fields first');
      return;
    }
    final keys = _dirtyKeys(saved);
    for (final k in keys) {
      final problem = _problem(k, _drafts[k]!);
      if (problem != null) {
        setState(() {
          _scope = k.$1;
          _perm = k.$2;
          _error = problem;
        });
        return;
      }
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final room = ref.read(roomProvider(widget.roomId).notifier);
    try {
      for (final k in keys) {
        await room.send(pb.Command(setPolicy: setPolicyFor(k, _drafts[k]!)));
        _drafts.remove(k);
      }
    } catch (e) {
      if (mounted) setState(() => _error = 'Saving failed: ${whyFailed(e)}');
    } finally {
      if (mounted) {
        _reload();
        setState(() => _saving = false);
      }
    }
  }

  String? _problem(PolicyKey k, List<TimeRule> rules) {
    if (rules.isEmpty) {
      return k.$1 == roomScope
          ? 'The room default needs at least one rule'
          : null;
    }
    return validateRules(rules);
  }

  @override
  Widget build(BuildContext context) {
    final roomId = widget.roomId;
    final async = ref.watch(policiesProvider((roomId, '')));
    return switch (async) {
      AsyncData(:final value) => _body(context, value),
      AsyncError(:final error) => Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text("Couldn't load the policies: ${whyFailed(error)}"),
            TextButton(onPressed: _reload, child: const Text('Try again')),
          ],
        ),
      ),
      _ => const Center(child: CircularProgressIndicator()),
    };
  }

  (String, List<TimeRule>)? _inherited(
    Map<PolicyKey, List<TimeRule>> saved,
    String Function(String) roleOf,
  ) {
    if (_scope == roomScope) return null;
    final role = _scope.startsWith('user:') ? roleOf(_scope.substring(5)) : '';
    final byRole = role.isEmpty
        ? const <TimeRule>[]
        : _rules(saved, ('role:$role', _perm));
    return byRole.isNotEmpty
        ? ('the ${roleLabels[role] ?? role} role', byRole)
        : ('the room default', _rules(saved, (roomScope, _perm)));
  }

  Widget _body(BuildContext context, pb.GetPoliciesResult result) {
    final roomId = widget.roomId;
    final saved = _saved = _savedOf(result);
    _syncDirty(saved);
    final session = ref.watch(sessionProvider);
    final view = ref.watch(roomProvider(roomId));
    final membersAsync = ref.watch(roomMembersProvider(roomId));
    final members = membersAsync.value ?? const {};
    final roster = buildRoster(
      members: members,
      present: view.room.present,
      bans: view.room.bans,
      self: session.userId,
    );
    final people = [
      for (final p in [...roster.connected, ...roster.offline])
        if (p.member case final m? when !m.former && !m.display) p,
    ]..sort((a, b) => displayName(a).compareTo(displayName(b)));
    String nameOf(String id) => switch (people.where((p) => p.userId == id)) {
      final ps when ps.isNotEmpty => displayName(ps.first),
      _ => members[id]?.name ?? (id == session.userId ? 'You' : id),
    };
    String roleOf(String id) =>
        people.where((p) => p.userId == id).firstOrNull?.role ?? '';

    final withOwn = {
      for (final (scope, _) in {...saved.keys, ..._drafts.keys})
        if (scope.startsWith('user:')) scope.substring(5),
      ..._addedPeople,
      if (_scope.startsWith('user:')) _scope.substring(5),
    }.toList()..sort((a, b) => nameOf(a).compareTo(nameOf(b)));
    final dirtyKeys = _dirtyKeys(saved).toSet();

    final key = (_scope, _perm);
    final rules = _rules(saved, key);
    final inherited = rules.isEmpty ? _inherited(saved, roleOf) : null;
    final shown = inherited?.$2 ?? rules;
    final now = policyRoomNow(result);
    final dirty = dirtyKeys.isNotEmpty;

    String scopeLabel(Scope s) => s == roomScope
        ? 'Room default'
        : s.startsWith('role:')
        ? 'Role: ${roleLabels[s.substring(5)] ?? s.substring(5)}'
        : nameOf(s.substring(5));
    bool scopeDirty(Scope s) => dirtyKeys.any((k) => k.$1 == s);

    final header = Row(
      children: [
        Expanded(
          child: Text(
            'Times in ${result.timeZone}',
            key: const Key('policy-zone'),
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
        TextButton(
          key: const Key('policy-discard'),
          onPressed: dirty && !_saving ? _discard : null,
          child: const Text('Discard'),
        ),
        const SizedBox(width: 8),
        FilledButton(
          key: const Key('policy-save'),
          onPressed: dirty && !_saving ? () => _save(saved) : null,
          child: Text(_saving ? 'Saving…' : 'Save'),
        ),
      ],
    );

    final scopes = <Scope>[
      roomScope,
      for (final r in roleLabels.keys) 'role:$r',
      for (final u in withOwn) 'user:$u',
    ];
    final chips = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _ChipRow(
          label: 'Applies to',
          chips: [
            for (final s in scopes)
              (
                s.replaceAll(':', '-'),
                '${scopeLabel(s)}${scopeDirty(s) ? ' •' : ''}',
                s == _scope,
                () => _select(scope: s),
              ),
          ],
          trailing: _AddPerson(
            people: [
              for (final p in people)
                if (!withOwn.contains(p.userId)) p,
            ],
            onPick: (p) {
              _addedPeople.add(p.userId);
              _select(scope: 'user:${p.userId}');
            },
          ),
        ),
        const SizedBox(height: 8),
        _ChipRow(
          label: 'Permission',
          chips: [
            for (final p in quotaPermissions)
              (
                'perm-$p',
                '${quotaLabels[p]}${dirtyKeys.contains((_scope, p)) ? ' •' : ''}',
                p == _perm,
                () => _select(perm: p),
              ),
          ],
        ),
      ],
    );

    final rulesPanel = AdminPanel(
      child: AbsorbPointer(
        absorbing: _saving,
        child: RulesEditor(
          key: ValueKey(('rules', key, _gen)),
          rules: shown,
          inheritedFrom: inherited?.$1,
          missingRoomDefault: _scope == roomScope && rules.isEmpty,
          onChanged: (r) => _edit(key, r),
          onValidity: _validity,
          onCopyInherited:
              inherited == null ||
                  inherited.$2.isEmpty ||
                  !membersAsync.hasValue
              ? null
              : () => _edit(key, inherited.$2, external: true),
          onRevertToInherited: _scope == roomScope || rules.isEmpty
              ? null
              : () => _edit(key, const [], external: true),
        ),
      ),
    );
    final timeline = AdminPanel(
      child: WeekTimeline(rules: shown, now: now, dimmed: inherited != null),
    );
    final legacy = AdminPanel(
      child: AbsorbPointer(
        absorbing: _saving,
        child: LegacyBox(
          key: ValueKey(('legacy', key, _gen)),
          rules: rules,
          onApply: (r) => _edit(key, r, external: true),
        ),
      ),
    );
    final preview = AdminPanel(
      child: PolicyPreviewPanel(
        roomId: roomId,
        people: people,
        selected: _preview ?? session.userId ?? '',
        nameOf: nameOf,
        unsaved: dirty,
        onPick: (id) => setState(() => _preview = id),
      ),
    );

    return LayoutBuilder(
      builder: (context, box) {
        final wide = box.maxWidth >= 980;
        final main = [
          rulesPanel,
          const SizedBox(height: 12),
          timeline,
          const SizedBox(height: 12),
          legacy,
        ];
        return ListView(
          key: const Key('policy-section'),
          padding: const EdgeInsets.only(bottom: 24),
          children: [
            header,
            if (_error case final e?)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  e,
                  key: const Key('policy-error'),
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            const SizedBox(height: 12),
            chips,
            const SizedBox(height: 16),
            if (wide)
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: Column(children: main)),
                  const SizedBox(width: 16),
                  SizedBox(width: 340, child: preview),
                ],
              )
            else ...[
              ...main,
              const SizedBox(height: 12),
              preview,
            ],
          ],
        );
      },
    );
  }
}

class _ChipRow extends StatelessWidget {
  const _ChipRow({required this.label, required this.chips, this.trailing});

  final String label;
  final List<(String, String, bool, VoidCallback)> chips;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 6,
    runSpacing: 6,
    crossAxisAlignment: WrapCrossAlignment.center,
    children: [
      SizedBox(
        width: 88,
        child: Text(label, style: Theme.of(context).textTheme.bodySmall),
      ),
      for (final (id, text, selected, onTap) in chips)
        ChoiceChip(
          key: Key('policy-$id'),
          label: Text(text),
          selected: selected,
          onSelected: (_) => onTap(),
        ),
      ?trailing,
    ],
  );
}

class _AddPerson extends StatelessWidget {
  const _AddPerson({required this.people, required this.onPick});

  final List<Person> people;
  final ValueChanged<Person> onPick;

  @override
  Widget build(BuildContext context) => PopupMenuButton<Person>(
    key: const Key('policy-add-person'),
    tooltip: 'Give one person their own rules',
    enabled: people.isNotEmpty,
    onSelected: onPick,
    itemBuilder: (_) => [
      for (final p in people)
        PopupMenuItem(
          key: Key('policy-add-${p.userId}'),
          value: p,
          child: Text(displayName(p)),
        ),
    ],
    child: const Chip(avatar: Icon(Icons.add, size: 16), label: Text('Person')),
  );
}

String whyFailed(Object e) => switch (e) {
  CommandError(:final error) when error.detail.isNotEmpty => error.detail,
  ApiError(:final message) => message,
  _ => '$e',
};

Future<void> copyText(BuildContext context, String text) async {
  var copied = true;
  try {
    await Clipboard.setData(ClipboardData(text: text));
  } catch (_) {
    copied = false;
  }
  if (context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          copied ? 'Copied' : "Couldn't copy: select the text and copy it",
        ),
      ),
    );
  }
}
