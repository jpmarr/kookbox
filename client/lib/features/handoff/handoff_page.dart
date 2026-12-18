import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/router.dart';
import '../../net/backoff.dart';
import '../../state/api.dart';
import '../../state/providers.dart';
import '../../ui/avatar.dart';

enum _Stage { loading, retry, confirm, redeeming, redeemed, noRooms, failed }

class HandoffPage extends ConsumerStatefulWidget {
  const HandoffPage({super.key});

  @override
  ConsumerState<HandoffPage> createState() => _HandoffPageState();
}

class _HandoffPageState extends ConsumerState<HandoffPage> {
  _Stage _stage = _Stage.loading;
  HandoffPreview? _preview;
  String? _error;
  String? _token;
  int _gen = 0;

  @override
  void initState() {
    super.initState();
    _start(ref.read(joinTokenProvider));
  }

  void _start(String? token) {
    final gen = ++_gen;
    _token = token;
    _preview = null;
    _error = null;
    if (token == null || token.isEmpty) {
      _stage = _Stage.failed;
      _error = 'This sign-in link is incomplete. Open the whole link again.';
    } else {
      _stage = _Stage.loading;
      _load(token, gen);
    }
  }

  bool _stale(int gen) => !mounted || gen != _gen;

  String _gone(ApiError e) => e.status == 410 || e.status == 404
      ? 'This sign-in code has expired or was already used. '
            'Make a new one on your other device.'
      : e.message;

  Future<void> _load(String token, int gen) async {
    try {
      final p = await ref.read(apiProvider).previewHandoff(token);
      if (!_stale(gen)) {
        setState(() {
          _preview = p;
          _stage = _Stage.confirm;
        });
      }
    } on ApiError catch (e) {
      if (_stale(gen)) return;
      final transient = e.status == 429 || e.status >= 500;
      setState(() {
        _stage = transient ? _Stage.retry : _Stage.failed;
        _error = transient
            ? "Couldn't check the link just now (${e.message})."
            : _gone(e);
      });
    } catch (e) {
      if (!_stale(gen)) {
        setState(() {
          _stage = _Stage.retry;
          _error = "Couldn't reach kookbox to check the link.";
        });
      }
    }
  }

  Future<void> _confirm() async {
    final gen = _gen;
    final session = ref.read(sessionProvider);
    final replace = session.signedIn && session.userId != _preview!.userId;
    setState(() {
      _stage = _Stage.redeeming;
      _error = null;
    });
    try {
      await ref
          .read(sessionProvider.notifier)
          .redeemHandoff(_token!, replace: replace);
    } on ApiError catch (e) {
      if (e.status == 409) {
        try {
          await ref.read(sessionProvider.notifier).refresh();
        } catch (_) {}
        if (!_stale(gen)) {
          setState(() {
            _stage = _Stage.confirm;
            _error =
                'Who is signed in on this device changed. '
                'Check and confirm again.';
          });
        }
        return;
      }
      if (!_stale(gen)) {
        setState(() {
          _stage = _Stage.failed;
          _error = _gone(e);
        });
      }
      return;
    } catch (e) {
      if (!_stale(gen)) {
        setState(() {
          _stage = _Stage.confirm;
          _error = 'Signing in failed: $e';
        });
      }
      return;
    }
    if (_stale(gen)) return;
    setState(() => _stage = _Stage.redeemed);
    await _settle(gen);
  }

  Future<void> _settle(int gen) async {
    final backoff = Backoff(
      initial: const Duration(seconds: 1),
      max: const Duration(seconds: 15),
    );
    while (!_stale(gen)) {
      try {
        final status = await ref.read(sessionProvider.notifier).refresh();
        if (status == 200 || status == 401) break;
      } catch (_) {}
      await Future<void>.delayed(backoff.next());
    }
    if (!mounted || gen != _gen) return;
    final session = ref.read(sessionProvider);
    if (!session.signedIn) {
      setState(() {
        _stage = _Stage.failed;
        _error = "Signing in didn't stick on this browser. Make a new code.";
      });
      return;
    }
    if (session.userId != _preview?.userId) {
      setState(() {
        _stage = _Stage.failed;
        _error =
            'This browser is now signed in as ${session.name} — '
            "the handoff didn't take.";
      });
      return;
    }
    final home = session.homeRoom(defaultRoom);
    if (home == null) {
      setState(() => _stage = _Stage.noRooms);
    } else {
      context.go('/room/${Uri.encodeComponent(home)}');
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final session = ref.watch(sessionProvider);
    ref.listen(joinTokenProvider, (_, next) => setState(() => _start(next)));
    final p = _preview;
    final errorStyle = TextStyle(color: Theme.of(context).colorScheme.error);
    final children = switch (_stage) {
      _Stage.loading || _Stage.redeemed => [const CircularProgressIndicator()],
      _Stage.failed => [
        Text(
          _error ?? '',
          key: const Key('handoff-failed'),
          textAlign: TextAlign.center,
        ),
      ],
      _Stage.retry => [
        Text(
          _error ?? '',
          key: const Key('handoff-retry-message'),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 12),
        FilledButton(
          key: const Key('handoff-retry'),
          onPressed: () => setState(() => _start(_token)),
          child: const Text('Try again'),
        ),
      ],
      _Stage.noRooms => [
        Text(
          "You're signed in as ${session.name ?? p?.name}, "
          "but you aren't in any rooms yet.",
          key: const Key('handoff-no-rooms'),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 8),
        const Text(
          'Ask someone in a room for an invite link or QR code.',
          textAlign: TextAlign.center,
        ),
      ],
      _Stage.confirm || _Stage.redeeming => [
        AvatarBadge(
          userId: p!.userId,
          avatar: p.avatar,
          name: p.name,
          size: 72,
        ),
        const SizedBox(height: 12),
        Text(
          'Sign in as ${p.name} on this device?',
          key: const Key('handoff-question'),
          textAlign: TextAlign.center,
          style: text.titleLarge,
        ),
        if (session.signedIn && session.userId == p.userId) ...[
          const SizedBox(height: 12),
          Text(
            "You're already signed in as ${p.name} here.",
            key: const Key('handoff-same-user'),
            textAlign: TextAlign.center,
          ),
        ],
        if (session.signedIn && session.userId != p.userId) ...[
          const SizedBox(height: 12),
          Text(
            'This device is signed in as ${session.name}. '
            'Continuing signs ${session.name} out here.',
            key: const Key('handoff-replace-warning'),
            textAlign: TextAlign.center,
            style: errorStyle,
          ),
        ],
        if (_error != null) ...[
          const SizedBox(height: 8),
          Text(_error!, textAlign: TextAlign.center, style: errorStyle),
        ],
        const SizedBox(height: 16),
        FilledButton(
          key: const Key('handoff-confirm'),
          onPressed: _stage == _Stage.redeeming ? null : _confirm,
          child: Text('Sign in as ${p.name}'),
        ),
        TextButton(
          onPressed: _stage == _Stage.redeeming ? null : () => context.go('/'),
          child: const Text('Cancel'),
        ),
      ],
    };
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 360),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('kookbox', style: text.displaySmall),
                  const SizedBox(height: 16),
                  ...children,
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
