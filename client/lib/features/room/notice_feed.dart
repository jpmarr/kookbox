import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../domain/notices.dart';
import '../../net/room_connection.dart';
import '../../protocol/protocol.dart';
import '../../skin/skin.dart';
import '../../state/api.dart';
import '../../state/providers.dart';
import '../../ui/toast_queue.dart';

const _echoWindow = Duration(seconds: 10);
const _membersRefresh = Duration(seconds: 30);

/// Turns live room events into toasts and status flashes; it draws nothing itself.
class RoomNoticeFeed extends ConsumerStatefulWidget {
  const RoomNoticeFeed({
    super.key,
    required this.roomId,
    required this.send,
    this.bottomInset = 0,
  });

  final String roomId;
  final Future<Result> Function(Command) send;

  final double bottomInset;

  @override
  ConsumerState<RoomNoticeFeed> createState() => _RoomNoticeFeedState();
}

class _RoomNoticeFeedState extends ConsumerState<RoomNoticeFeed> {
  final _announced = <String, DateTime>{};
  final _expiry = <String, Timer>{};
  DateTime? _membersAt;
  late final ToastQueue _toasts;
  late final ToastInset _inset;

  @override
  void initState() {
    super.initState();
    _toasts = ref.read(toastQueueProvider);
    _inset = ref.read(toastInsetProvider.notifier);
    _membersAt = clock.now();
    ref.listenManual(roomProvider(widget.roomId), _onView);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _inset.set(widget.bottomInset);
    });
  }

  @override
  void dispose() {
    for (final t in _expiry.values) {
      t.cancel();
    }
    _toasts.clearScope(widget.roomId);
    WidgetsBinding.instance.addPostFrameCallback((_) => _inset.set(0));
    super.dispose();
  }

  Map<String, RoomMember> get _members =>
      ref.read(roomMembersProvider(widget.roomId)).value ?? const {};

  NoticeContext _context(RoomView view) {
    final local = clock.now().millisecondsSinceEpoch;
    return NoticeContext(
      self: ref.read(sessionProvider).userId,
      serverNowMs: view.serverNow(local) ?? local,
      names: {for (final m in _members.values) m.userId: m.name},
    );
  }

  void _onView(RoomView? prev, RoomView next) {
    if (prev != null &&
        next.status == LinkStatus.live &&
        prev.status != LinkStatus.live) {
      ref.invalidate(roomMembersProvider(widget.roomId));
      _membersAt = clock.now();
    }
    final event = next.event;
    if (prev == null ||
        event == null ||
        next.replayed ||
        next.status != LinkStatus.live) {
      return;
    }
    final ctx = _context(next);
    for (final n in noticesFor(prev.room, event, ctx)) {
      switch (n) {
        case ToastNotice():
          _toast(n, ctx);
        case StatusNotice():
          ref
              .read(statusFlashProvider)
              .show(
                StatusData(
                  glyph: n.glyph,
                  label: n.label,
                  actor: _actor(n.actorId, null),
                ),
              );
        case RetractNotice():
          _retract(n.tag);
      }
    }
  }

  void _retract(String tag) {
    _announced.remove(tag);
    _expiry.remove(tag)?.cancel();
    _toasts.retract(tag);
  }

  void _toast(ToastNotice n, NoticeContext ctx) {
    final tag = n.tag;
    final now = clock.now();
    _announced.removeWhere((_, at) => now.difference(at) > _echoWindow);
    if (tag != null) {
      if (_announced.containsKey(tag)) return;
      _announced[tag] = now;
    }
    final offer = n.vote;
    if (offer != null && tag != null) {
      final left = offer.poll.endsAtUnixMs.toInt() - ctx.serverNowMs;
      _expiry.remove(tag)?.cancel();
      _expiry[tag] = Timer(Duration(milliseconds: left), () => _retract(tag));
    }
    _toasts.show(
      ToastData.rich(
        n.runs,
        kind: n.kind,
        detail: n.detail,
        actor: _actor(n.actorId, n.actorName),
        tag: tag,
        actions: offer == null
            ? const []
            : [
                ToastAction(
                  'Keep',
                  () => _vote(offer, VoteChoice.VOTE_CHOICE_KEEP),
                  tone: ToastActionTone.keep,
                ),
                ToastAction(
                  'Skip',
                  () => _vote(offer, VoteChoice.VOTE_CHOICE_SKIP),
                  tone: ToastActionTone.skip,
                ),
              ],
      ),
      scope: widget.roomId,
    );
  }

  ActorData? _actor(String? userId, String? name) {
    if (userId == null || userId.isEmpty) return null;
    final session = ref.read(sessionProvider);
    if (userId == session.userId) {
      return ActorData(name: session.name ?? 'You', avatar: session.avatar);
    }
    final m = _members[userId];
    if (m == null) _refreshMembers();
    return ActorData(name: m?.name ?? name ?? 'Someone', avatar: m?.avatar);
  }

  void _refreshMembers() {
    final now = clock.now();
    final last = _membersAt;
    if (last != null && now.difference(last) < _membersRefresh) return;
    _membersAt = now;
    ref.invalidate(roomMembersProvider(widget.roomId));
  }

  Future<void> _vote(QueueEntry offered, VoteChoice choice) async {
    final tag = pollTag(offered.id);
    _retract(tag);
    final view = ref.read(roomProvider(widget.roomId));
    final ctx = _context(view);
    final room = view.room;
    final current = [
      ?room.nowPlaying,
      ...room.queue,
    ].where((e) => e.id == offered.id).firstOrNull;
    final title = offered.track.title;
    if (current == null ||
        current.poll.endsAtUnixMs != offered.poll.endsAtUnixMs ||
        current.poll.startedByUserId != offered.poll.startedByUserId ||
        !canJoinVote(current, room, ctx)) {
      _toasts.show(ToastData('The vote on $title has ended'));
      return;
    }
    try {
      await widget.send(
        Command(
          vote: Vote(entryId: offered.id, choice: choice),
        ),
      );
    } catch (e) {
      final detail = e is CommandError && e.error.detail.isNotEmpty
          ? e.error.detail
          : '$e';
      _toasts.show(
        ToastData('Could not vote on $title: $detail', kind: ToastKind.error),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(roomMembersProvider(widget.roomId));
    return const SizedBox.shrink();
  }
}
