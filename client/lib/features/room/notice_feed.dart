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
import '../../state/room_state.dart';
import '../../state/toast_prefs.dart';
import '../../ui/toast_queue.dart';

const _echoWindow = Duration(seconds: 10);
const _membersRefresh = Duration(seconds: 30);
const _returnWindow = Duration(seconds: 60);

/// Turns live room events into toasts and status flashes; it draws nothing itself.
class RoomNoticeFeed extends ConsumerStatefulWidget {
  const RoomNoticeFeed({
    super.key,
    required this.roomId,
    required this.send,
    this.bottomInset = 0,
    this.spectator = false,
  });

  final String roomId;
  final Future<Result> Function(Command) send;

  final double bottomInset;

  /// Announces everything and offers no votes.
  final bool spectator;

  @override
  ConsumerState<RoomNoticeFeed> createState() => _RoomNoticeFeedState();
}

class _RoomNoticeFeedState extends ConsumerState<RoomNoticeFeed> {
  final _announced = <String, DateTime>{};
  final _expiry = <String, Timer>{};
  final _offers = <String, QueueEntry>{};
  final _heard = <String, String>{};
  final _heardAvatar = <String, String?>{};
  DateTime? _membersAt;
  String _epoch = '';
  Map<String, PresentUser> _roster = const {};
  Set<String> _returning = {};
  DateTime? _returningUntil;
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
      if (mounted) _inset.claim(this, widget.bottomInset);
    });
  }

  @override
  void dispose() {
    for (final t in _expiry.values) {
      t.cancel();
    }
    final room = widget.roomId;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _toasts.clearScope(room);
      _inset.release(this);
    });
    super.dispose();
  }

  Map<String, RoomMember> get _members =>
      ref.read(roomMembersProvider(widget.roomId)).value ?? const {};

  NoticeContext _context(RoomView view) {
    final local = clock.now().millisecondsSinceEpoch;
    return NoticeContext(
      self: widget.spectator ? null : ref.read(sessionProvider).userId,
      serverNowMs: view.serverNow(local) ?? local,
      names: {
        ..._heard,
        for (final p in view.room.present.values) p.userId: p.name,
        for (final m in _members.values) m.userId: m.name,
      },
    );
  }

  void _onView(RoomView? prev, RoomView next) {
    _reconcileOffers(next);
    _learnNames(next.room);
    _trackRoster(next.room);
    final event = next.event;
    if (event != null && _returned(event)) return;
    if (prev == null ||
        event == null ||
        next.replayed ||
        next.status != LinkStatus.live) {
      return;
    }
    final ctx = _context(next);
    final muted = widget.spectator
        ? const <NoticeTopic>{}
        : ref.read(mutedToastsProvider);
    for (final n in noticesFor(prev.room, event, ctx)) {
      switch (n) {
        case ToastNotice():
          if (toastAllowed(n, muted)) _toast(n, ctx);
        case StatusNotice():
          ref
              .read(statusFlashProvider)
              .show(
                StatusData(
                  glyph: n.glyph,
                  label: n.label,
                  actor: _actor(n.actorId, n.actorName),
                ),
              );
        case RetractNotice():
          _retract(n.tag);
      }
    }
  }

  void _trackRoster(RoomState room) {
    final epoch = room.epoch;
    if (epoch.isEmpty) return;
    if (epoch != _epoch) {
      if (_epoch.isNotEmpty) {
        _returning = _roster.keys
            .where((id) => !room.present.containsKey(id))
            .toSet();
        _returningUntil = clock.now().add(_returnWindow);
      }
      _epoch = epoch;
    }
    _roster = room.present;
  }

  /// Whether [event] is someone from before a server restart coming back.
  bool _returned(Event event) {
    if (event.whichBody() != Event_Body.presenceChanged) return false;
    final p = event.presenceChanged;
    final until = _returningUntil;
    if (!p.online || until == null || clock.now().isAfter(until)) return false;
    return _returning.remove(p.user.userId);
  }

  void _reconcileOffers(RoomView view) {
    if (_offers.isEmpty) return;
    final ctx = _context(view);
    final room = view.room;
    for (final MapEntry(key: tag, value: offered) in [..._offers.entries]) {
      final current = _entryIn(room, offered.id);
      if (current == null ||
          !_samePoll(current, offered) ||
          !canJoinVote(current, room, ctx)) {
        _retract(tag);
      }
    }
  }

  void _learnNames(RoomState room) {
    void heard(String id, String name) {
      if (id.isNotEmpty && name.trim().isNotEmpty) _heard[id] = name.trim();
    }

    for (final p in room.played) {
      heard(p.entry.requestedByUserId, p.entry.requestedByName);
      heard(p.byUserId, p.byName);
    }
    final live = [?room.nowPlaying, ...room.queue];
    for (final e in live) {
      heard(e.requestedByUserId, e.requestedByName);
      heard(e.dedicatedToUserId, e.dedicatedToName);
      if (e.hasPoll()) heard(e.poll.startedByUserId, e.poll.startedByName);
    }
    _learnAvatars(live, fresh: true);
    _learnAvatars([for (final p in room.played) p.entry], fresh: false);
  }

  void _learnAvatars(List<QueueEntry> entries, {required bool fresh}) {
    void heard(String id, bool has, String avatar) {
      if (id.isEmpty) return;
      if (fresh) {
        _heardAvatar[id] = has ? avatar : null;
      } else {
        _heardAvatar.putIfAbsent(id, () => has ? avatar : null);
      }
    }

    for (final e in entries) {
      heard(e.requestedByUserId, e.hasRequestedByAvatar(), e.requestedByAvatar);
      heard(e.dedicatedToUserId, e.hasDedicatedToAvatar(), e.dedicatedToAvatar);
    }
  }

  static QueueEntry? _entryIn(RoomState room, String id) =>
      [?room.nowPlaying, ...room.queue].where((e) => e.id == id).firstOrNull;

  static bool _samePoll(QueueEntry a, QueueEntry b) =>
      a.poll.endsAtUnixMs == b.poll.endsAtUnixMs &&
      a.poll.startedByUserId == b.poll.startedByUserId;

  void _retract(String tag) {
    _offers.remove(tag);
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
      _offers[tag] = offer;
    }
    _toasts.show(
      ToastData.rich(
        n.runs,
        kind: n.kind,
        detail: n.detail,
        actor: _actor(n.actorId, n.actorName, n.actorAvatar),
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

  ActorData? _actor(String? userId, String? name, [String? fallbackAvatar]) {
    if (userId == null || userId.isEmpty) return null;
    final session = ref.read(sessionProvider);
    if (userId == session.userId) {
      return ActorData(
        name: session.name ?? 'You',
        avatar: session.avatar,
        userId: userId,
      );
    }
    final m = _members[userId];
    final present = ref.read(roomProvider(widget.roomId)).room.present[userId];
    if (m == null && present == null) _refreshMembers();
    final known = m?.name ?? present?.name ?? _heard[userId] ?? name;
    final avatar =
        m?.avatar ?? present?.avatar ?? _heardAvatar[userId] ?? fallbackAvatar;
    return ActorData(
      name: known == null || known.isEmpty ? 'Someone' : known,
      avatar: avatar == null || avatar.isEmpty ? null : avatar,
      userId: userId,
    );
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
    if (_offers[tag] != offered) return;
    _retract(tag);
    final view = ref.read(roomProvider(widget.roomId));
    final room = view.room;
    final current = _entryIn(room, offered.id);
    final title = offered.track.title;
    if (current == null ||
        !_samePoll(current, offered) ||
        !canJoinVote(current, room, _context(view))) {
      _toasts.show(
        ToastData('The vote on $title has ended'),
        scope: widget.roomId,
      );
      return;
    }
    try {
      await widget.send(
        Command(
          vote: Vote(entryId: offered.id, choice: choice),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      final detail = e is CommandError && e.error.detail.isNotEmpty
          ? e.error.detail
          : '$e';
      _toasts.show(
        ToastData('Could not vote on $title: $detail', kind: ToastKind.error),
        scope: widget.roomId,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(roomMembersProvider(widget.roomId));
    return const SizedBox.shrink();
  }
}
