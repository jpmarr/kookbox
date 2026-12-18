import 'dart:async';
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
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
  String? _confirmedAs;
  String? _askAs;
  String? _askRoom;
  String? _askName;
  String? _failure;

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

  void _resetConsent() {
    _confirmedAs = null;
    _askAs = null;
    _askRoom = null;
    _askName = null;
  }

  Future<void> _pair() async {
    _timer?.cancel();
    _resetConsent();
    _failure = null;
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
    final as = ref.read(sessionProvider).userId ?? '';
    try {
      final room = await _api.claimPairing(
        code.pollToken,
        as: as,
        replace: _confirmedAs == as,
      );
      if (!mounted) return;
      _backoff.reset();
      if (room == null) return _after(pairPollInterval, _poll);
      await _becomeDisplay();
    } on ApiError catch (e) {
      if (!mounted) return;
      if (e.status == 410) return _settleGone();
      if (e.status == 409) return _askAgain(e.body['room'] as String?);
      if (e.status >= 500 && await _claimedAnyway() == true) return;
      if (mounted) _after(_retryDelay(), _poll);
    } catch (_) {
      if (await _claimedAnyway() == true) return;
      if (mounted) _after(_retryDelay(), _poll);
    }
  }

  /// Whether an earlier claim already turned this browser into a display;
  /// null when the session could not be checked.
  Future<bool?> _claimedAnyway() async {
    final int status;
    try {
      status = await ref.read(sessionProvider.notifier).refresh();
    } catch (_) {
      return null;
    }
    if (!mounted) return true;
    if (status != 200 && status != 401) return null;
    return ref.read(sessionProvider).isDisplay;
  }

  Future<void> _settleGone() async {
    final claimed = await _claimedAnyway();
    if (!mounted || claimed == true) return;
    if (claimed == null) {
      _after(_retryDelay(), _settleGone);
    } else {
      _pair();
    }
  }

  Future<void> _askAgain(String? room) async {
    _timer?.cancel();
    final int status;
    try {
      status = await ref.read(sessionProvider.notifier).refresh();
    } catch (_) {
      if (mounted) _after(_retryDelay(), _poll);
      return;
    }
    if (!mounted) return;
    final session = ref.read(sessionProvider);
    if (status != 200 || !session.signedIn || session.isDisplay) {
      setState(_resetConsent);
      _after(status == 401 ? pairPollInterval : _retryDelay(), _poll);
      return;
    }
    setState(() {
      _confirmedAs = null;
      _askAs = session.userId;
      _askRoom = room;
      _askName = session.name;
    });
  }

  void _confirmReplace() {
    setState(() {
      _confirmedAs = _askAs;
      _askAs = null;
    });
    _poll();
  }

  Future<void> _becomeDisplay() async {
    final int status;
    try {
      status = await ref.read(sessionProvider.notifier).refresh();
    } catch (_) {
      if (mounted) _after(_retryDelay(), _becomeDisplay);
      return;
    }
    if (!mounted) return;
    if (status == 200 && ref.read(sessionProvider).isDisplay) return;
    if (status == 200 || status == 401) {
      _timer?.cancel();
      setState(() {
        _code = null;
        _failure =
            "This browser didn't keep the display sign-in. If you're on "
            'plain HTTP, set KOOKBOX_INSECURE_COOKIES=1 or use HTTPS.';
      });
      return;
    }
    _after(_retryDelay(), _becomeDisplay);
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final code = _code;
    final session = ref.watch(sessionProvider);
    final person = session.signedIn && !session.isDisplay
        ? session.name ?? 'The signed-in person'
        : null;
    final asking = _askAs != null;
    final question = _askRoom == null
        ? 'Turn this browser into a display?'
        : 'Turn this browser into a display for $_askRoom?';
    final who = _askName ?? person ?? 'The signed-in person';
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
                    if (_failure != null) ...[
                      Text(
                        _failure!,
                        key: const Key('pair-failure'),
                        textAlign: TextAlign.center,
                        style: text.titleMedium,
                      ),
                      const SizedBox(height: 12),
                      FilledButton(
                        key: const Key('pair-start-again'),
                        onPressed: () {
                          setState(() => _failure = null);
                          _pair();
                        },
                        child: const Text('Start again'),
                      ),
                    ] else if (code == null)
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
                      LocalOnlyLinkHint(code.url, width: side),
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
                    if (asking) ...[
                      Text(
                        '$question $who will be signed out here.',
                        key: const Key('pair-replace-question'),
                        textAlign: TextAlign.center,
                        style: text.titleLarge,
                      ),
                      const SizedBox(height: 12),
                      FilledButton(
                        key: const Key('pair-replace-confirm'),
                        onPressed: _confirmReplace,
                        child: const Text('Turn into a display'),
                      ),
                      TextButton(
                        onPressed: () => context.go('/'),
                        child: const Text('Cancel'),
                      ),
                    ] else ...[
                      Text(
                        "Scan with a moderator's phone",
                        style: text.titleLarge,
                      ),
                      if (person != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: Text(
                            '$person is signed in on this browser. '
                            "You'll be asked before they're signed out.",
                            key: const Key('pair-personal-note'),
                            textAlign: TextAlign.center,
                          ),
                        ),
                    ],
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
