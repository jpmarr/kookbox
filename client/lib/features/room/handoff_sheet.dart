import 'package:clock/clock.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../state/api.dart';
import '../../ui/countdown.dart';
import '../../ui/qr_view.dart';

Future<void> showHandoff(BuildContext context) => showModalBottomSheet<void>(
  context: context,
  showDragHandle: true,
  isScrollControlled: true,
  builder: (_) => const HandoffSheet(),
);

class HandoffSheet extends ConsumerStatefulWidget {
  const HandoffSheet({super.key});

  @override
  ConsumerState<HandoffSheet> createState() => _HandoffSheetState();
}

class _HandoffSheetState extends ConsumerState<HandoffSheet> {
  Handoff? _handoff;
  DateTime? _expiresAt;
  String? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _create();
  }

  Future<void> _create() async {
    setState(() {
      _busy = true;
      _error = null;
      _handoff = null;
      _expiresAt = null;
    });
    try {
      final h = await ref.read(apiProvider).createHandoff();
      final expires = h.localExpiresAt;
      if (mounted) {
        setState(() {
          _handoff = h;
          _expiresAt = expires;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _handoff = null;
          _error = 'Making a code failed: $e';
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final h = _handoff;
    final expires = _expiresAt;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Add another device', style: text.titleLarge),
            const SizedBox(height: 8),
            const Text(
              'Scan this with your other phone or tablet to sign in as you.',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            if (h != null)
              Countdown(
                until: expires ?? clock.now(),
                builder: (left) {
                  final live = expires == null || left > Duration.zero;
                  return Column(
                    children: [
                      Opacity(
                        opacity: live ? 1 : 0.2,
                        child: QrView(
                          h.url,
                          size: 240,
                          semanticLabel: 'Sign-in QR code',
                        ),
                      ),
                      LocalOnlyLinkHint(h.url, width: 240),
                      const SizedBox(height: 8),
                      SelectableText(
                        h.url,
                        key: const Key('handoff-url'),
                        textAlign: TextAlign.center,
                        style: text.bodySmall,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        live
                            ? 'Works once, for ${formatCountdown(left)}'
                            : 'This code has expired',
                        key: const Key('handoff-countdown'),
                      ),
                    ],
                  );
                },
              )
            else if (_error != null)
              Text(
                _error!,
                key: const Key('handoff-error'),
                textAlign: TextAlign.center,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              )
            else
              const SizedBox.square(
                dimension: 240,
                child: Center(child: CircularProgressIndicator()),
              ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              key: const Key('handoff-new'),
              onPressed: _busy ? null : _create,
              icon: const Icon(Icons.refresh),
              label: const Text('New code'),
            ),
          ],
        ),
      ),
    );
  }
}
