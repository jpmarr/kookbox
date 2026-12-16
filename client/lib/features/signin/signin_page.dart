import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../state/providers.dart';

class SignInPage extends ConsumerStatefulWidget {
  const SignInPage({super.key, this.from, this.reason});

  final String? from;
  final String? reason;

  @override
  ConsumerState<SignInPage> createState() => _SignInPageState();
}

class _SignInPageState extends ConsumerState<SignInPage> {
  final _name = TextEditingController();
  String? _error;
  bool _busy = false;
  late final Timer _retryTimer;

  @override
  void initState() {
    super.initState();
    _retryTimer = Timer.periodic(const Duration(seconds: 5), (_) {
      if (ref.read(sessionProvider).unreachable) _retry();
    });
  }

  @override
  void dispose() {
    _retryTimer.cancel();
    _name.dispose();
    super.dispose();
  }

  void _goBack() {
    final from = widget.from;
    context.go(from != null && from.startsWith('/') ? from : '/');
  }

  Future<void> _retry() async {
    if (_busy) return;
    setState(() => _busy = true);
    await ref.read(sessionProvider.notifier).start();
    if (!mounted) return;
    setState(() => _busy = false);
    if (ref.read(sessionProvider).signedIn) _goBack();
  }

  Future<void> _submit() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(sessionProvider.notifier).devSignIn(_name.text.trim());
      if (mounted) _goBack();
    } catch (e) {
      if (mounted) setState(() => _error = 'Sign-in failed: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(sessionProvider);
    final devAuth = session.devAuth;
    return Scaffold(
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 360),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('kookbox', style: Theme.of(context).textTheme.displaySmall),
              if (widget.reason == 'signed-out')
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 8),
                  child: Text('This device was signed out.'),
                ),
              if (session.unreachable) ...[
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 12),
                  child: Text("Can't reach kookbox right now."),
                ),
                FilledButton(
                  key: const Key('retry'),
                  onPressed: _busy ? null : _retry,
                  child: const Text('Try again'),
                ),
              ] else if (!devAuth)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 12),
                  child: Text(
                    'Ask someone in the room for an invite link or QR code.',
                    textAlign: TextAlign.center,
                  ),
                ),
              if (devAuth && !session.unreachable) ...[
                TextField(
                  key: const Key('name'),
                  controller: _name,
                  autofocus: true,
                  decoration: InputDecoration(
                    labelText: 'Your name',
                    errorText: _error,
                  ),
                  onSubmitted: (_) => _submit(),
                ),
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: _busy ? null : _submit,
                  child: const Text('Join'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
