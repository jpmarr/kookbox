import 'dart:async';
import 'dart:math';

import 'package:clock/clock.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../net/backoff.dart';
import '../../state/api.dart';
import '../../state/providers.dart';
import '../../ui/qr_view.dart';

const pairPollInterval = Duration(seconds: 2);

String formatPairCode(String code) =>
    code.length == 8 ? '${code.substring(0, 4)}-${code.substring(4)}' : code;

class PairingScreen extends ConsumerStatefulWidget {
  const PairingScreen({super.key});

  @override
  ConsumerState<PairingScreen> createState() => _PairingScreenState();
}

class _PairingScreenState extends ConsumerState<PairingScreen> {
  final _backoff = Backoff(
    initial: const Duration(seconds: 1),
    max: const Duration(seconds: 30),
  );
  PairingCode? _code;
  String? _error;
  Timer? _timer;

  KookboxApi get _api => ref.read(apiProvider);

  @override
  void initState() {
    super.initState();
    _pair();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _after(Duration d, void Function() f) {
    _timer?.cancel();
    _timer = Timer(d, f);
  }

  Duration _retryDelay() {
    final d = _backoff.next();
    return d < pairPollInterval ? pairPollInterval : d;
  }

  Future<void> _pair() async {
    _timer?.cancel();
    try {
      final code = await _api.startPairing();
      if (!mounted) return;
      _backoff.reset();
      setState(() {
        _code = code;
        _error = null;
      });
      _after(pairPollInterval, _poll);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _code = null;
        _error = e is ApiError ? e.message : "Can't reach kookbox right now.";
      });
      _after(_retryDelay(), _pair);
    }
  }

  Future<void> _poll() async {
    final code = _code;
    if (code == null) return _pair();
    final expires = code.expiresAt;
    if (expires != null && !clock.now().isBefore(expires)) return _pair();
    try {
      final room = await _api.claimPairing(code.pollToken);
      if (!mounted) return;
      _backoff.reset();
      if (room == null) return _after(pairPollInterval, _poll);
      await _becomeDisplay();
    } on ApiError catch (e) {
      if (!mounted) return;
      if (e.status == 410) return _pair();
      _after(_retryDelay(), _poll);
    } catch (_) {
      if (mounted) _after(_retryDelay(), _poll);
    }
  }

  Future<void> _becomeDisplay() async {
    try {
      await ref.read(sessionProvider.notifier).refresh();
    } catch (_) {}
    if (!mounted || ref.read(sessionProvider).isDisplay) return;
    _after(_retryDelay(), _becomeDisplay);
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final code = _code;
    return Scaffold(
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, box) {
            final side = min(box.biggest.shortestSide * 0.6, 520.0);
            return Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('kookbox', style: text.displaySmall),
                    const SizedBox(height: 8),
                    Text(
                      'Make this screen a display',
                      style: text.headlineSmall,
                    ),
                    const SizedBox(height: 24),
                    if (code == null)
                      SizedBox.square(
                        dimension: side,
                        child: Center(
                          child: _error == null
                              ? const CircularProgressIndicator()
                              : Text(_error!, textAlign: TextAlign.center),
                        ),
                      )
                    else ...[
                      QrView(
                        code.url,
                        size: side,
                        semanticLabel: 'Pairing QR code',
                      ),
                      const SizedBox(height: 16),
                      SelectableText(
                        formatPairCode(code.code),
                        key: const Key('pair-code'),
                        style: text.displayMedium?.copyWith(
                          fontFeatures: const [FontFeature.tabularFigures()],
                          letterSpacing: 4,
                        ),
                      ),
                    ],
                    const SizedBox(height: 16),
                    Text(
                      "Scan with a moderator's phone",
                      style: text.titleLarge,
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
