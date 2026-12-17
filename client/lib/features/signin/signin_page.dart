import 'dart:async';

import 'package:clock/clock.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../platform/browser.dart';
import '../../state/api.dart';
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
  String? _passkeyError;
  bool _busy = false;
  late final Timer _retryTimer;
  PasskeyCeremony? _ceremony;
  bool _fetching = false;

  @override
  void initState() {
    super.initState();
    _prefetchPasskey();
    _retryTimer = Timer.periodic(const Duration(seconds: 5), (_) {
      if (ref.read(sessionProvider).unreachable) _retry();
      _prefetchPasskey();
    });
  }

  bool _fresh(PasskeyCeremony? c) =>
      c != null &&
      clock.now().isBefore(c.expiresAt.subtract(const Duration(seconds: 30)));

  // Fetched ahead of the tap: Safari refuses WebAuthn once a network round
  // trip separates it from the gesture.
  Future<void> _prefetchPasskey() async {
    if (_fetching || _fresh(_ceremony)) return;
    if (!ref.read(browserProvider).passkeysSupported) return;
    _fetching = true;
    try {
      final c = await ref.read(apiProvider).beginPasskeySignIn();
      if (mounted) setState(() => _ceremony = c);
    } catch (_) {
    } finally {
      _fetching = false;
    }
  }

  Future<void> _passkeySignIn() async {
    if (_busy) return;
    final session = ref.read(sessionProvider);
    var replace = false;
    if (session.signedIn) {
      replace = await _confirmReplace(session.name ?? 'someone') ?? false;
      if (!replace || !mounted) return;
    }
    final prefetched = _fresh(_ceremony) ? _ceremony : null;
    setState(() {
      _busy = true;
      _passkeyError = null;
      _ceremony = null;
    });
    try {
      final ceremony =
          prefetched ?? await ref.read(apiProvider).beginPasskeySignIn();
      if (ceremony == null) {
        throw const PasskeyException(PasskeyFailure.unsupported);
      }
      await ref
          .read(sessionProvider.notifier)
          .passkeySignIn(ceremony, replace: replace);
      if (mounted) _goBack();
    } on PasskeyException catch (e) {
      if (mounted && e.failure != PasskeyFailure.cancelled) {
        setState(() => _passkeyError = "This browser couldn't use a passkey.");
      }
    } on ApiError catch (e) {
      if (mounted) {
        setState(
          () => _passkeyError = e.status == 400
              ? "That passkey isn't registered here."
              : 'Passkey sign-in failed: $e',
        );
      }
    } catch (e) {
      if (mounted) setState(() => _passkeyError = 'Passkey sign-in failed: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
      _prefetchPasskey();
    }
  }

  Future<bool?> _confirmReplace(String name) => showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Switch account?'),
      content: Text(
        'This device is signed in as $name. Signing in with a passkey signs '
        '$name out here.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const Key('replace-session'),
          onPressed: () => Navigator.pop(context, true),
          child: const Text('Switch'),
        ),
      ],
    ),
  );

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
              ] else ...[
                if (_ceremony != null || _passkeyError != null) ...[
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    key: const Key('passkey-signin'),
                    onPressed: _busy ? null : _passkeySignIn,
                    icon: const Icon(Icons.key),
                    label: const Text('Sign in with a passkey'),
                  ),
                  if (_passkeyError case final error?)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(
                        error,
                        key: const Key('passkey-error'),
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    ),
                ],
                if (!devAuth)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 12),
                    child: Text(
                      'Ask someone in the room for an invite link or QR code.',
                      textAlign: TextAlign.center,
                    ),
                  ),
              ],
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
