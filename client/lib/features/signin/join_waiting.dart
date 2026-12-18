import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/router.dart';
import '../../state/providers.dart';
import '../../ui/avatar.dart';

const pendingPollInterval = Duration(seconds: 3);

class JoinWaitingView extends ConsumerStatefulWidget {
  const JoinWaitingView({super.key, required this.room});

  final String room;

  @override
  ConsumerState<JoinWaitingView> createState() => _JoinWaitingViewState();
}

class _JoinWaitingViewState extends ConsumerState<JoinWaitingView> {
  late final Timer _poll;
  bool _checking = false;

  @override
  void initState() {
    super.initState();
    _poll = Timer.periodic(pendingPollInterval, (_) => _check());
  }

  @override
  void dispose() {
    _poll.cancel();
    super.dispose();
  }

  Future<void> _check() async {
    final session = ref.read(sessionProvider);
    if (_checking || !session.isPending(widget.room)) return;
    _checking = true;
    try {
      await ref.read(sessionProvider.notifier).checkPending(widget.room);
    } catch (_) {
    } finally {
      _checking = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(sessionProvider);
    final text = Theme.of(context).textTheme;
    final denied = session.wasDenied(widget.room);
    return Scaffold(
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 360),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('kookbox', style: text.displaySmall),
                const SizedBox(height: 16),
                if (session.name != null) ...[
                  AvatarBadge(
                    userId: session.userId,
                    avatar: session.avatar,
                    name: session.name!,
                    size: 64,
                  ),
                  const SizedBox(height: 12),
                ],
                if (denied) ...[
                  Text(
                    "You weren't let into ${widget.room} this time.",
                    key: const Key('join-denied'),
                    textAlign: TextAlign.center,
                    style: text.titleMedium,
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Ask someone in the room if you think that was a mistake.',
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 12),
                  TextButton(
                    key: const Key('join-denied-ok'),
                    onPressed: () {
                      final home = session.signedIn
                          ? session.homeRoom(defaultRoom)
                          : null;
                      context.go(
                        home == null
                            ? '/signin'
                            : '/room/${Uri.encodeComponent(home)}',
                      );
                    },
                    child: const Text('OK'),
                  ),
                ] else ...[
                  Text(
                    'Waiting for a moderator to let you into ${widget.room}…',
                    key: const Key('join-waiting'),
                    textAlign: TextAlign.center,
                    style: text.titleMedium,
                  ),
                  const SizedBox(height: 16),
                  const CircularProgressIndicator(),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
