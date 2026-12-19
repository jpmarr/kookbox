import 'package:clock/clock.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../domain/roster.dart';
import '../../protocol/protocol.dart';
import '../../skin/skin.dart';
import '../../skin/skin_scope.dart';
import '../../state/api.dart';
import '../../state/providers.dart';
import '../../theme/core_tokens.dart';
import '../../ui/avatar.dart';
import 'devices_sheet.dart';
import 'member_sheet.dart';
import 'room_dock.dart';

class UsersView extends ConsumerWidget {
  const UsersView({
    super.key,
    required this.roomId,
    required this.send,
    this.onChart,
  });

  final String roomId;
  final Future<Result> Function(Command) send;
  final ValueChanged<String>? onChart;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final view = ref.watch(roomProvider(roomId));
    final room = view.room;
    final offset = view.serverOffsetMs ?? 0;
    final session = ref.watch(sessionProvider);
    final members = ref.watch(roomMembersProvider(roomId));
    final error = members.error;
    final selfBanned = room.bans.any(
      (b) => b.target.userId.isNotEmpty && b.target.userId == session.userId,
    );
    final forbidden = selfBanned || (error is ApiError && error.status == 403);
    final roster = buildRoster(
      members: forbidden ? const {} : members.value ?? const {},
      present: room.present,
      bans: room.bans,
      self: session.userId,
      selfDescription: session.description,
    );
    final now = clock.now();
    void open(Person p) => showMemberSheet(
      context,
      roomId: roomId,
      person: p,
      send: send,
      serverOffsetMs: () => ref.read(roomProvider(roomId)).serverOffsetMs ?? 0,
      onChart: p.userId.isEmpty ? null : onChart,
    );
    Widget row(Person p) => KeyedSubtree(
      key: Key('member-${p.userId}'),
      child: context.skin.memberRow(
        context,
        MemberRowData(
          avatar: AvatarBadge(
            userId: p.userId,
            avatar: p.avatar,
            name: displayName(p),
          ),
          name: displayName(p),
          online: p.online,
          role: p.role,
          self: p.self,
          detail: p.description.split('\n').first,
          banLine: p.ban == null
              ? null
              : banLine(p.ban!, now, serverOffsetMs: offset),
          onTap: () => open(p),
          onMore: () => open(p),
        ),
      ),
    );
    return ListView(
      key: const Key('users-view'),
      padding: const EdgeInsets.only(bottom: dockClearance),
      children: [
        UsersSection('Connected', count: roster.connected.length, live: true),
        for (final p in roster.connected) row(p),
        if (roster.offline.isNotEmpty) ...[
          UsersSection('Offline', count: roster.offline.length),
          for (final p in roster.offline) row(p),
        ],
        if (forbidden)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
            child: Text(
              "While you're banned you can only see who's here right now.",
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
        if (session.canHandoff) ...[
          const UsersSection('My devices'),
          ListTile(
            key: const Key('users-my-devices'),
            contentPadding: const EdgeInsets.symmetric(horizontal: 20),
            leading: const Icon(Icons.devices),
            title: const Text('Devices & passkeys'),
            subtitle: const Text('See where you are signed in'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => showDevices(context),
          ),
        ],
      ],
    );
  }
}

class UsersSection extends StatelessWidget {
  const UsersSection(this.title, {super.key, this.count, this.live = false});

  final String title;
  final int? count;
  final bool live;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final faint = t.color(Tk.onSurface).withValues(alpha: .5);
    final style = Theme.of(context).textTheme.labelSmall?.copyWith(
      letterSpacing: 1.6,
      fontWeight: FontWeight.w700,
      color: faint,
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 6),
      child: Row(
        children: [
          Text(title.toUpperCase(), style: style),
          if (count != null) ...[
            const SizedBox(width: 8),
            Text(
              '$count',
              style: style?.copyWith(
                color: live ? t.color(Tk.avatar('green')) : faint,
              ),
            ),
          ],
          const SizedBox(width: 10),
          Expanded(
            child: Container(
              height: 1,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    faint.withValues(alpha: .3),
                    faint.withValues(alpha: 0),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
