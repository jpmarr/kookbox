import 'package:clock/clock.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../domain/roster.dart';
import '../../protocol/protocol.dart';
import '../../skin/skin.dart';
import '../../skin/skin_scope.dart';
import '../../state/api.dart';
import '../../state/providers.dart';
import '../../theme/core_tokens.dart';
import '../../ui/avatar.dart';
import '../room/member_sheet.dart';
import 'admin_page.dart';
import 'admin_ui.dart';
import 'role_editor.dart';

enum MemberFilter {
  all('All'),
  owner('Owners'),
  moderator('Moderators'),
  dj('DJs'),
  listener('Listeners'),
  banned('Banned');

  const MemberFilter(this.label);
  final String label;

  bool matches(Person p) => switch (this) {
    all => true,
    banned => p.ban != null,
    _ => p.role == name,
  };
}

const _widePane = 760.0;

class MembersSection extends ConsumerStatefulWidget {
  const MembersSection({super.key, required this.roomId, this.user});

  final String roomId;
  final String? user;

  @override
  ConsumerState<MembersSection> createState() => _MembersSectionState();
}

class _MembersSectionState extends ConsumerState<MembersSection> {
  final _search = TextEditingController();
  var _filter = MemberFilter.all;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _select(String? user) => Router.neglect(
    context,
    () => context.go(
      adminPath(widget.roomId, section: AdminSection.members, user: user),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final roomId = widget.roomId;
    final view = ref.watch(roomProvider(roomId));
    final session = ref.watch(sessionProvider);
    final members = ref.watch(roomMembersProvider(roomId));
    if (members.error case ApiError(status: 403)) {
      return const Center(
        key: Key('admin-members-forbidden'),
        child: Text("You can't manage members here"),
      );
    }
    final roster = buildRoster(
      members: members.value ?? const {},
      present: view.room.present,
      bans: view.room.bans,
      self: session.userId,
    );
    final people = [...roster.connected, ...roster.offline];
    final selected = people.where((p) => p.userId == widget.user).firstOrNull;
    final query = _search.text.trim().toLowerCase();
    final shown = [
      for (final p in people)
        if (_filter.matches(p) &&
            (query.isEmpty || displayName(p).toLowerCase().contains(query)))
          p,
    ];
    final offset = view.serverOffsetMs ?? 0;

    Widget list() => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          key: const Key('admin-members-search'),
          controller: _search,
          decoration: const InputDecoration(
            prefixIcon: Icon(Icons.search),
            hintText: 'Search people',
          ),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final f in MemberFilter.values)
              ChoiceChip(
                key: Key('admin-members-filter-${f.name}'),
                label: Text(f.label),
                selected: f == _filter,
                onSelected: (_) => setState(() => _filter = f),
              ),
          ],
        ),
        const SizedBox(height: 8),
        Expanded(
          child: members.isLoading && !members.hasValue
              ? const Center(child: CircularProgressIndicator())
              : shown.isEmpty
              ? const Center(child: Text('Nobody matches'))
              : ListView(
                  children: [
                    for (final p in shown)
                      _MemberRow(
                        person: p,
                        selected: p.userId == widget.user,
                        banLine: p.ban == null
                            ? null
                            : banLine(
                                p.ban!,
                                clock.now(),
                                serverOffsetMs: offset,
                              ),
                        onTap: () => _select(p.userId),
                      ),
                  ],
                ),
        ),
      ],
    );

    Widget detail() => widget.user == null
        ? const Center(child: Text('Pick someone to manage'))
        : selected == null
        ? members.isLoading
              ? const Center(child: CircularProgressIndicator())
              : const Center(
                  key: Key('admin-member-missing'),
                  child: Text('Not a member of this room'),
                )
        : MemberDetail(
            key: ValueKey(selected.userId),
            roomId: roomId,
            person: selected,
            onRemoved: () => _select(null),
          );

    return LayoutBuilder(
      builder: (context, box) {
        if (box.maxWidth >= _widePane) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(width: 320, child: list()),
              const VerticalDivider(width: 32),
              Expanded(child: detail()),
            ],
          );
        }
        if (widget.user == null) return list();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextButton.icon(
              key: const Key('admin-member-back'),
              onPressed: () => _select(null),
              icon: const Icon(Icons.arrow_back),
              label: const Text('Members'),
            ),
            Expanded(child: detail()),
          ],
        );
      },
    );
  }
}

class _MemberRow extends StatelessWidget {
  const _MemberRow({
    required this.person,
    required this.selected,
    required this.banLine,
    required this.onTap,
  });

  final Person person;
  final bool selected;
  final String? banLine;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = person;
    final danger = context.tokens.color(Tk.danger);
    return ListTile(
      key: Key('admin-member-${p.userId}'),
      selected: selected,
      leading: AvatarBadge(
        userId: p.userId,
        avatar: p.avatar,
        name: displayName(p),
      ),
      title: Text(displayName(p), overflow: TextOverflow.ellipsis),
      subtitle: Text(
        [
          if (p.role.isNotEmpty) p.role,
          p.online ? 'Connected' : 'Offline',
          ?banLine,
        ].join(' · '),
        style: banLine == null ? null : TextStyle(color: danger),
      ),
      onTap: onTap,
    );
  }
}

class MemberDetail extends ConsumerWidget {
  const MemberDetail({
    super.key,
    required this.roomId,
    required this.person,
    required this.onRemoved,
  });

  final String roomId;
  final Person person;
  final VoidCallback onRemoved;

  Future<Result> _send(WidgetRef ref, Command c) =>
      ref.read(roomProvider(roomId).notifier).send(c);

  Future<void> _remove(BuildContext context, WidgetRef ref) async {
    final name = displayName(person);
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Remove $name from the room?'),
        content: Text(
          '$name loses access and their invites are revoked. '
          'They can come back with a new invite or join code.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            key: const Key('remove-member-confirm'),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    final messenger = ScaffoldMessenger.maybeOf(context);
    try {
      await ref.read(apiProvider).removeMember(roomId, person.userId);
      onRemoved();
    } catch (e) {
      if (messenger != null) {
        toastVia(
          messenger,
          ToastData(
            'Could not remove $name: ${e is ApiError ? e.message : e}',
            kind: ToastKind.error,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = person;
    final name = displayName(p);
    final text = Theme.of(context).textTheme;
    final danger = context.tokens.color(Tk.danger);
    final manage = p.manage;
    final offset = ref.watch(
      roomProvider(roomId).select((v) => v.serverOffsetMs ?? 0),
    );
    final actions = [
      if (manage?.ban ?? false)
        p.ban == null
            ? OutlinedButton.icon(
                key: const Key('admin-member-ban'),
                onPressed: () => banMember(
                  context,
                  p,
                  (c) => _send(ref, c),
                  () => ref.read(roomProvider(roomId)).serverOffsetMs ?? 0,
                ),
                icon: const Icon(Icons.block),
                label: const Text('Ban…'),
              )
            : OutlinedButton.icon(
                key: const Key('admin-member-unban'),
                onPressed: () => liftBan(context, p, (c) => _send(ref, c)),
                icon: const Icon(Icons.lock_open),
                label: const Text('Lift ban'),
              ),
      if (canRemovePicture(p))
        OutlinedButton.icon(
          key: const Key('admin-member-remove-picture'),
          onPressed: () => removeMemberPicture(context, roomId, p),
          icon: const Icon(Icons.hide_image_outlined),
          label: const Text('Remove picture'),
        ),
      if ((manage?.edit ?? false) && !p.self && !(p.member?.former ?? false))
        OutlinedButton.icon(
          key: const Key('admin-member-remove'),
          style: OutlinedButton.styleFrom(foregroundColor: danger),
          onPressed: () => _remove(context, ref),
          icon: const Icon(Icons.person_remove_outlined),
          label: const Text('Remove from room…'),
        ),
    ];
    return SingleChildScrollView(
      key: Key('admin-member-detail-${p.userId}'),
      padding: const EdgeInsets.only(bottom: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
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
            const SizedBox(height: 12),
            Text(p.description),
          ],
          if (p.ban != null) ...[
            const SizedBox(height: 10),
            Text(
              banLine(p.ban!, clock.now(), serverOffsetMs: offset),
              style: text.bodyMedium?.copyWith(color: danger),
            ),
          ],
          if (manage?.edit ?? false) ...[
            const SizedBox(height: 20),
            const SectionTitle('Role & permissions'),
            AdminPanel(
              child: RoleEditor(
                key: ValueKey(roleEditorKey(p)),
                roomId: roomId,
                person: p,
              ),
            ),
          ],
          if (actions.isNotEmpty) ...[
            const SizedBox(height: 20),
            const SectionTitle('Actions'),
            Wrap(spacing: 8, runSpacing: 8, children: actions),
          ],
          if (manage == null && !p.self) ...[
            const SizedBox(height: 20),
            Text(
              "You can't manage $name.",
              key: const Key('admin-member-unmanageable'),
              style: text.bodySmall,
            ),
          ],
        ],
      ),
    );
  }
}
