import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../state/api.dart';
import '../../state/providers.dart';
import '../../ui/avatar.dart';

const joinRequestsOpenPoll = Duration(seconds: 10);
const joinRequestsIdlePoll = Duration(seconds: 30);

class JoinRequestsState {
  const JoinRequestsState({this.requests = const [], this.failed = false});

  final List<JoinRequest> requests;
  final bool failed;
}

class JoinRequestsPoller extends ValueNotifier<JoinRequestsState> {
  JoinRequestsPoller(this._fetch) : super(const JoinRequestsState());

  final Future<List<JoinRequest>> Function() _fetch;
  Timer? _timer;
  int _gen = 0;
  bool _open = false;
  bool _disposed = false;

  set open(bool v) {
    _open = v;
    if (v) refresh();
  }

  void drop(JoinRequest r) => value = JoinRequestsState(
    requests: [
      for (final x in value.requests)
        if (r.id == null ? x.userId != r.userId : x.id != r.id) x,
    ],
    failed: value.failed,
  );

  Future<void> refresh() async {
    _timer?.cancel();
    final gen = ++_gen;
    try {
      final list = await _fetch();
      if (!_disposed && gen == _gen) value = JoinRequestsState(requests: list);
    } on ApiError catch (e) {
      if (!_disposed && gen == _gen) {
        value = e.status == 403
            ? const JoinRequestsState()
            : JoinRequestsState(requests: value.requests, failed: true);
      }
    } catch (_) {
      if (!_disposed && gen == _gen) {
        value = JoinRequestsState(requests: value.requests, failed: true);
      }
    }
    if (_disposed || gen != _gen) return;
    _timer?.cancel();
    _timer = Timer(
      _open ? joinRequestsOpenPoll : joinRequestsIdlePoll,
      refresh,
    );
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    super.dispose();
  }
}

class JoinRequestsButton extends ConsumerStatefulWidget {
  const JoinRequestsButton({super.key, required this.roomId});

  final String roomId;

  @override
  ConsumerState<JoinRequestsButton> createState() => _JoinRequestsButtonState();
}

class _JoinRequestsButtonState extends ConsumerState<JoinRequestsButton> {
  late final JoinRequestsPoller _poller;

  @override
  void initState() {
    super.initState();
    final api = ref.read(apiProvider);
    _poller = JoinRequestsPoller(() => api.joinRequests(widget.roomId))
      ..refresh();
  }

  @override
  void dispose() {
    _poller.dispose();
    super.dispose();
  }

  Future<void> _openSheet() async {
    _poller.open = true;
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (_) => JoinRequestsSheet(roomId: widget.roomId, poller: _poller),
    );
    if (mounted) _poller.open = false;
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder(
      valueListenable: _poller,
      builder: (context, state, _) => IconButton(
        key: const Key('join-requests'),
        tooltip: 'Join requests',
        onPressed: _openSheet,
        icon: Badge.count(
          count: state.requests.length,
          isLabelVisible: state.requests.isNotEmpty,
          child: const Icon(Icons.person_add_alt),
        ),
      ),
    );
  }
}

class JoinRequestsSheet extends ConsumerStatefulWidget {
  const JoinRequestsSheet({
    super.key,
    required this.roomId,
    required this.poller,
  });

  final String roomId;
  final JoinRequestsPoller poller;

  @override
  ConsumerState<JoinRequestsSheet> createState() => _JoinRequestsSheetState();
}

class _JoinRequestsSheetState extends ConsumerState<JoinRequestsSheet> {
  final _busy = <String>{};
  String? _message;

  Future<void> _decide(JoinRequest r, bool approve) async {
    setState(() {
      _busy.add(r.userId);
      _message = null;
    });
    try {
      await ref.read(apiProvider).decideJoinRequest(widget.roomId, r, approve);
      widget.poller.drop(r);
      if (mounted) {
        setState(
          () => _message = approve
              ? '${r.name} is in.'
              : '${r.name} was turned away.',
        );
      }
    } on ApiError catch (e) {
      if (e.status == 409) widget.poller.drop(r);
      if (mounted) {
        setState(
          () => _message = e.status == 409
              ? 'Someone already answered ${r.name}.'
              : e.message,
        );
      }
    } catch (e) {
      if (mounted) setState(() => _message = 'That failed: $e');
    } finally {
      if (mounted) setState(() => _busy.remove(r.userId));
    }
    await widget.poller.refresh();
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final canDecide =
        ref.watch(sessionProvider).room(widget.roomId)?.canGrantListener ??
        false;
    return SafeArea(
      child: ValueListenableBuilder(
        valueListenable: widget.poller,
        builder: (context, state, _) => ListView(
          shrinkWrap: true,
          children: [
            ListTile(title: Text('Waiting to join', style: text.titleLarge)),
            if (_message != null)
              ListTile(
                key: const Key('join-requests-message'),
                title: Text(_message!),
              ),
            if (state.failed)
              ListTile(
                key: const Key('join-requests-failed'),
                title: const Text("Couldn't load join requests"),
                trailing: TextButton(
                  key: const Key('join-requests-retry'),
                  onPressed: widget.poller.refresh,
                  child: const Text('Retry'),
                ),
              )
            else if (state.requests.isEmpty)
              const ListTile(title: Text('Nobody is waiting.')),
            for (final r in state.requests)
              ListTile(
                key: ValueKey('join-request-${r.userId}'),
                leading: AvatarBadge(
                  userId: r.userId,
                  avatar: r.avatar,
                  name: r.name,
                ),
                title: Text(r.name),
                subtitle: canDecide
                    ? null
                    : const Text("You can't let listeners in here."),
                trailing: !canDecide
                    ? null
                    : Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          TextButton(
                            key: Key('deny-${r.userId}'),
                            onPressed: _busy.contains(r.userId)
                                ? null
                                : () => _decide(r, false),
                            child: const Text('Deny'),
                          ),
                          const SizedBox(width: 8),
                          FilledButton(
                            key: Key('approve-${r.userId}'),
                            onPressed: _busy.contains(r.userId)
                                ? null
                                : () => _decide(r, true),
                            child: const Text('Approve'),
                          ),
                        ],
                      ),
              ),
          ],
        ),
      ),
    );
  }
}
