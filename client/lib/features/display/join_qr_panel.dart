import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../net/backoff.dart';
import '../../state/api.dart';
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
  JoinCodePoller(this._fetch, {Backoff? backoff})
    : _backoff =
          backoff ??
          Backoff(
            initial: const Duration(seconds: 2),
            max: const Duration(minutes: 1),
          ),
      super(null);

  final Future<JoinCode> Function() _fetch;
  final Backoff _backoff;
  Timer? _timer;
  bool _disposed = false;

  void start() => _poll();

  Future<void> _poll() async {
    _timer?.cancel();
    try {
      final code = await _fetch();
      if (_disposed) return;
      _backoff.reset();
      value = code;
      _timer = Timer(joinCodeRefetchDelay(code, clock.now()), _poll);
    } catch (_) {
      if (_disposed) return;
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
    super.dispose();
  }
}

class JoinQrPanel extends ConsumerStatefulWidget {
  const JoinQrPanel({super.key, required this.roomId});

  final String roomId;

  @override
  ConsumerState<JoinQrPanel> createState() => _JoinQrPanelState();
}

class _JoinQrPanelState extends ConsumerState<JoinQrPanel> {
  late final JoinCodePoller _poller;

  @override
  void initState() {
    super.initState();
    final api = ref.read(apiProvider);
    _poller = JoinCodePoller(() => api.joinCode(widget.roomId))..start();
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
                QrView(url, size: 200, semanticLabel: 'Scan to join'),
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
