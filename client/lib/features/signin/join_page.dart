import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../state/api.dart';
import '../../state/providers.dart';
import '../../ui/avatar.dart';

final _ownerLinkProvider = FutureProvider.autoDispose
    .family<HandoffPreview?, String>((ref, token) async {
      try {
        return await ref.read(apiProvider).previewInvite(token);
      } catch (_) {
        return null;
      }
    });

class JoinPage extends ConsumerStatefulWidget {
  const JoinPage({super.key});

  @override
  ConsumerState<JoinPage> createState() => _JoinPageState();
}

class _JoinPageState extends ConsumerState<JoinPage> {
  final _name = TextEditingController();
  Avatar _avatar = Avatar.random();
  String? _error;
  bool _busy = false;
  bool _joined = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _submit(String token, {HandoffPreview? owner}) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final signedIn = ref.read(sessionProvider).signedIn;
      final joined = await ref
          .read(sessionProvider.notifier)
          .join(
            token,
            owner?.name ?? _name.text.trim(),
            avatar: signedIn || owner != null ? null : _avatar.key,
          );
      if (!mounted) return;
      setState(() => _joined = true);
      final link = ref.read(joinTokenProvider.notifier);
      if (ref.read(joinTokenProvider) == token) link.set(null);
      final room = joined.room;
      context.go(room.isEmpty ? '/' : '/room/${Uri.encodeComponent(room)}');
    } on ApiError catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (e) {
      if (mounted) setState(() => _error = 'Joining failed: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final token = ref.watch(joinTokenProvider);
    final session = ref.watch(sessionProvider);
    final preview = token == null || token.isEmpty
        ? null
        : ref.watch(_ownerLinkProvider(token));
    final owner = preview?.value;
    return Scaffold(
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 360),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'kookbox',
                  style: Theme.of(context).textTheme.displaySmall,
                ),
                const SizedBox(height: 12),
                if (_joined || (preview?.isLoading ?? false))
                  const CircularProgressIndicator()
                else if (token == null || token.isEmpty)
                  const Text(
                    'This invite link is incomplete. Open the whole link again.',
                    textAlign: TextAlign.center,
                  )
                else ...[
                  if (owner != null)
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        AvatarBadge(
                          userId: owner.userId,
                          avatar: owner.avatar,
                          name: owner.name,
                          size: 32,
                        ),
                        const SizedBox(width: 10),
                        Flexible(
                          child: Text(owner.name, key: const Key('join-owner')),
                        ),
                      ],
                    )
                  else if (session.signedIn)
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        AvatarBadge(
                          userId: session.userId,
                          avatar: session.avatar,
                          name: session.name ?? '',
                          size: 32,
                        ),
                        const SizedBox(width: 10),
                        Flexible(
                          child: Text(
                            'Join as ${session.name}',
                            key: const Key('join-as'),
                          ),
                        ),
                      ],
                    )
                  else ...[
                    TextField(
                      key: const Key('join-name'),
                      controller: _name,
                      autofocus: true,
                      decoration: const InputDecoration(labelText: 'Your name'),
                      onSubmitted: (_) => _submit(token),
                    ),
                    const SizedBox(height: 16),
                    ValueListenableBuilder(
                      valueListenable: _name,
                      builder: (_, name, _) => AvatarBadge(
                        avatar: _avatar.key,
                        name: name.text,
                        size: 56,
                      ),
                    ),
                    const SizedBox(height: 8),
                    AvatarPicker(
                      value: _avatar,
                      onChanged: (a) => setState(() => _avatar = a),
                    ),
                  ],
                  if (_error != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(
                        _error!,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    ),
                  const SizedBox(height: 12),
                  FilledButton(
                    key: const Key('join-submit'),
                    onPressed: _busy
                        ? null
                        : () => _submit(token, owner: owner),
                    child: Text(
                      owner != null ? 'Sign in as owner' : 'Join the room',
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
