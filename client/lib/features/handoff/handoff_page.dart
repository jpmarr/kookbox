import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/router.dart';
import '../../state/api.dart';
import '../../state/providers.dart';
import '../../ui/avatar.dart';

enum _Stage { loading, confirm, redeeming, noRooms, failed }

class HandoffPage extends ConsumerStatefulWidget {
  const HandoffPage({super.key});

  @override
  ConsumerState<HandoffPage> createState() => _HandoffPageState();
}

class _HandoffPageState extends ConsumerState<HandoffPage> {
  _Stage _stage = _Stage.loading;
  HandoffPreview? _preview;
  String? _error;
  late final String? _token;

  @override
  void initState() {
    super.initState();
    _token = ref.read(joinTokenProvider);
    final token = _token;
    if (token == null || token.isEmpty) {
      _stage = _Stage.failed;
      _error = 'This sign-in link is incomplete. Open the whole link again.';
    } else {
      _load(token);
    }
  }

  String _gone(ApiError e) => e.status == 410 || e.status == 404
      ? 'This sign-in code has expired or was already used. '
            'Make a new one on your other device.'
      : e.message;

  Future<void> _load(String token) async {
    try {
      final p = await ref.read(apiProvider).previewHandoff(token);
      if (mounted) {
        setState(() {
          _preview = p;
          _stage = _Stage.confirm;
        });
      }
    } on ApiError catch (e) {
      if (mounted) {
        setState(() {
          _stage = _Stage.failed;
          _error = _gone(e);
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _stage = _Stage.failed;
          _error = 'Checking the link failed: $e';
        });
      }
    }
  }

  Future<void> _confirm() async {
    final token = _token!;
    final replace = ref.read(sessionProvider).signedIn;
    setState(() {
      _stage = _Stage.redeeming;
      _error = null;
    });
    try {
      await ref
          .read(sessionProvider.notifier)
          .redeemHandoff(token, replace: replace);
      if (!mounted) return;
      final home = ref.read(sessionProvider).homeRoom(defaultRoom);
      if (home == null) {
        setState(() => _stage = _Stage.noRooms);
      } else {
        context.go('/room/${Uri.encodeComponent(home)}');
      }
    } on ApiError catch (e) {
      if (mounted) {
        setState(() {
          _stage = _Stage.failed;
          _error = _gone(e);
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _stage = _Stage.confirm;
          _error = 'Signing in failed: $e';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final session = ref.watch(sessionProvider);
    final p = _preview;
    final errorStyle = TextStyle(color: Theme.of(context).colorScheme.error);
    final children = switch (_stage) {
      _Stage.loading => [const CircularProgressIndicator()],
      _Stage.failed => [
        Text(
          _error ?? '',
          key: const Key('handoff-failed'),
          textAlign: TextAlign.center,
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
        AvatarBadge(avatar: p!.avatar, name: p.name, size: 72),
        const SizedBox(height: 12),
        Text(
          'Sign in as ${p.name} on this device?',
          key: const Key('handoff-question'),
          textAlign: TextAlign.center,
          style: text.titleLarge,
        ),
        if (session.signedIn && session.name != p.name) ...[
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
                ...children,
              ],
            ),
          ),
        ),
      ),
    );
  }
}
