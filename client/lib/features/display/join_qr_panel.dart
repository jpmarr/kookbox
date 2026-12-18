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
const joinCodeMaxRefetch = Duration(seconds: 10);

Duration joinCodeRefetchDelay(JoinCode code, DateTime now) {
  final delay = code.mode == JoinMode.rotating
      ? code.rotatesAt?.difference(now) ?? joinCodeMaxRefetch
      : joinCodeMaxRefetch;
  if (delay < joinCodeMinRefetch) return joinCodeMinRefetch;
  return delay > joinCodeMaxRefetch ? joinCodeMaxRefetch : delay;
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
      final code = raw.shifted(serverOffset(raw.serverNow));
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

bool joinCodeShown(JoinCode? code) =>
    code != null && code.mode != JoinMode.hidden && code.url != null;

/// Polls [roomId]'s join code, refreshing the session if it has lapsed.
JoinCodePoller roomJoinCodePoller(WidgetRef ref, String roomId) {
  final api = ref.read(apiProvider);
  return JoinCodePoller(
    () => api.joinCode(roomId),
    onUnauthorized: () async {
      try {
        await ref.read(sessionProvider.notifier).refresh();
      } catch (_) {}
    },
  )..start();
}

class JoinQrPanel extends ConsumerStatefulWidget {
  const JoinQrPanel({
    super.key,
    required this.roomId,
    this.qrSize = 200,
    this.large = false,
    this.poller,
  });

  final String roomId;
  final double qrSize;

  /// Sized to be read across a room.
  final bool large;

  /// Shared with other panels; otherwise the panel polls for itself.
  final JoinCodePoller? poller;

  @override
  ConsumerState<JoinQrPanel> createState() => _JoinQrPanelState();
}

class _JoinQrPanelState extends ConsumerState<JoinQrPanel> {
  JoinCodePoller? _own;

  JoinCodePoller get _poller =>
      widget.poller ?? (_own ??= roomJoinCodePoller(ref, widget.roomId));

  @override
  void dispose() {
    _own?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder(
      valueListenable: _poller,
      builder: (context, code, _) {
        if (code == null || !joinCodeShown(code)) {
          return const SizedBox.shrink();
        }
        final url = code.url!;
        final text = Theme.of(context).textTheme;
        final title = widget.large ? text.headlineMedium : text.titleMedium;
        final small = widget.large ? text.titleLarge : text.bodySmall;
        final card = Card(
          key: const Key('join-qr'),
          child: Padding(
            padding: EdgeInsets.all(widget.large ? 22 : 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                QrView(url, size: widget.qrSize, semanticLabel: 'Scan to join'),
                SizedBox(height: widget.large ? 14 : 8),
                Text(
                  'Scan to join',
                  style: title?.copyWith(fontWeight: FontWeight.w800),
                ),
                if (isLoopbackLink(url))
                  LocalOnlyLinkHint(
                    url,
                    width: widget.qrSize,
                    style: widget.large ? text.bodyMedium : null,
                  )
                else if (code.approval)
                  Text('A moderator lets you in', style: small),
                if (!isLoopbackLink(url) &&
                    code.mode == JoinMode.rotating &&
                    code.rotatesAt != null)
                  Countdown(
                    until: code.rotatesAt!,
                    builder: (left) => Text(
                      'New code in ${formatCountdown(left)}',
                      style: small,
                    ),
                  ),
              ],
            ),
          ),
        );
        return widget.large
            ? SizedBox(width: double.infinity, child: card)
            : card;
      },
    );
  }
}
