import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../state/providers.dart';

/// Dev sign-in: a name only, until device sessions land.
class SignInPage extends ConsumerStatefulWidget {
  const SignInPage({super.key, this.from});

  final String? from;

  @override
  ConsumerState<SignInPage> createState() => _SignInPageState();
}

class _SignInPageState extends ConsumerState<SignInPage> {
  final _name = TextEditingController();
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(devNameProvider.notifier).signIn(_name.text.trim());
      if (!mounted) return;
      final from = widget.from;
      context.go(from != null && from.startsWith('/') ? from : '/');
    } catch (e) {
      if (mounted) setState(() => _error = 'Sign-in failed: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 360),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('kookbox', style: Theme.of(context).textTheme.displaySmall),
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
          ),
        ),
      ),
    );
  }
}
