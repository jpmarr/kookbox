import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../net/backoff.dart';
import '../../state/api.dart';
import '../../state/providers.dart';
import '../../ui/countdown.dart';
import '../../ui/qr_view.dart';

const joinCodeMinRefetch = Duration(seconds: 5);
const joinCodeFrozenRefetch = Duration(seconds: 60);
const joinCodeHiddenRefetch = Duration(seconds: 30);

Duration joinCodeRefetchDelay(JoinCode code, DateTime now) {
  final delay = switch (code.mode) {
    JoinMode.rotating =>
      code.rotatesAt?.difference(now) ?? joinCodeFrozenRefetch,
    JoinMode.frozen => joinCodeFrozenRefetch,
    JoinMode.hidden => joinCodeHiddenRefetch,
  };
  return delay < joinCodeMinRefetch ? joinCodeMinRefetch : delay;
}

class JoinCodePoller extends ValueNotifier<JoinCode?> {
  JoinCodePoller(this._fetch, {Backoff? backoff, this.onUnauthorized})
    : _backoff =
          backoff ??
          Backoff(
            initial: const Duration(seconds: 2),
            max: const Duration(minutes: 1),
          ),
      super(null);

  final Future<JoinCode> Function() _fetch;
  final void Function()? onUnauthorized;
  final Backoff _backoff;
  Timer? _timer;
  Timer? _expiry;
  bool _disposed = false;

  void start() => _poll();

  void _show(JoinCode? code) {
    _expiry?.cancel();
    final now = clock.now();
    if (code != null && code.expired(now)) code = null;
    value = code;
    final expires = code?.expiresAt;
    if (expires != null) {
      _expiry = Timer(expires.difference(now), () => value = null);
    }
  }

  Future<void> _poll() async {
    _timer?.cancel();
    try {
      final raw = await _fetch();
      if (_disposed) return;
      final skew = raw.serverNow?.difference(clock.now()) ?? Duration.zero;
      final code = raw.shifted(skew);
      _backoff.reset();
      _show(code);
      _timer = Timer(joinCodeRefetchDelay(code, clock.now()), _poll);
    } catch (e) {
      if (_disposed) return;
      if (e is ApiError && const {401, 403, 404}.contains(e.status)) {
        _show(null);
        if (e.status == 401) onUnauthorized?.call();
      }
      final wait = _backoff.next();
      _timer = Timer(
        wait < joinCodeMinRefetch ? joinCodeMinRefetch : wait,
        _poll,
      );
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    _expiry?.cancel();
    super.dispose();
  }
}

class JoinQrPanel extends ConsumerStatefulWidget {
  const JoinQrPanel({super.key, required this.roomId, this.qrSize = 200});

  final String roomId;
  final double qrSize;

  @override
  ConsumerState<JoinQrPanel> createState() => _JoinQrPanelState();
}

class _JoinQrPanelState extends ConsumerState<JoinQrPanel> {
  late final JoinCodePoller _poller;

  @override
  void initState() {
    super.initState();
    final api = ref.read(apiProvider);
    _poller = JoinCodePoller(
      () => api.joinCode(widget.roomId),
      onUnauthorized: _sessionEnded,
    )..start();
  }

  Future<void> _sessionEnded() async {
    try {
      await ref.read(sessionProvider.notifier).refresh();
    } catch (_) {}
  }

  @override
  void dispose() {
    _poller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder(
      valueListenable: _poller,
      builder: (context, code, _) {
        final url = code?.url;
        if (code == null || code.mode == JoinMode.hidden || url == null) {
          return const SizedBox.shrink();
        }
        final text = Theme.of(context).textTheme;
        return Card(
          key: const Key('join-qr'),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                QrView(url, size: widget.qrSize, semanticLabel: 'Scan to join'),
                const SizedBox(height: 8),
                Text('Scan to join', style: text.titleMedium),
                if (code.approval)
                  Text('A moderator lets you in', style: text.bodySmall),
                if (code.mode == JoinMode.rotating && code.rotatesAt != null)
                  Countdown(
                    until: code.rotatesAt!,
                    builder: (left) => Text(
                      'New code in ${formatCountdown(left)}',
                      style: text.bodySmall,
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}
