import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../state/providers.dart';

class JoinPage extends ConsumerStatefulWidget {
  const JoinPage({super.key});

  @override
  ConsumerState<JoinPage> createState() => _JoinPageState();
}

class _JoinPageState extends ConsumerState<JoinPage> {
  final _name = TextEditingController();
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _submit(String token) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final room = await ref
          .read(sessionProvider.notifier)
          .join(token, _name.text.trim());
      if (!mounted) return;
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
    return Scaffold(
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 360),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('kookbox', style: Theme.of(context).textTheme.displaySmall),
              const SizedBox(height: 12),
              if (token == null || token.isEmpty)
                const Text(
                  'This invite link is incomplete. Open the whole link again.',
                  textAlign: TextAlign.center,
                )
              else ...[
                if (session.signedIn)
                  Text('Join as ${session.name}', key: const Key('join-as'))
                else
                  TextField(
                    key: const Key('join-name'),
                    controller: _name,
                    autofocus: true,
                    decoration: const InputDecoration(labelText: 'Your name'),
                    onSubmitted: (_) => _submit(token),
                  ),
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
                  onPressed: _busy ? null : () => _submit(token),
                  child: const Text('Join the room'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
