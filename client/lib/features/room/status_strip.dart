import 'dart:async';

import 'package:clock/clock.dart';
import 'package:material_ui/material_ui.dart';

import '../../domain/room_strip.dart';
import '../../motion/motion_scope.dart';
import '../../net/room_connection.dart';
import '../../skin/skin.dart';
import '../../skin/skin_scope.dart';

const _weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

const _maxWakeMs = 3600 * 1000;

class RoomStatusStrip extends StatefulWidget {
  const RoomStatusStrip({
    super.key,
    required this.view,
    required this.onRetry,
    required this.onReload,
    this.self,
    this.personal = true,
  });

  final RoomView view;
  final String? self;
  final bool personal;
  final VoidCallback onRetry;
  final VoidCallback onReload;

  @override
  State<RoomStatusStrip> createState() => _RoomStatusStripState();
}

class _RoomStatusStripState extends State<RoomStatusStrip> {
  late int _since = _now();
  Timer? _wake;

  int _now() => clock.now().millisecondsSinceEpoch;

  @override
  void didUpdateWidget(RoomStatusStrip old) {
    super.didUpdateWidget(old);
    if (old.view.status != widget.view.status) _since = _now();
  }

  @override
  void dispose() {
    _wake?.cancel();
    super.dispose();
  }

  String _wallClock(int serverMs) {
    final offset = widget.view.serverOffsetMs ?? 0;
    final at = DateTime.fromMillisecondsSinceEpoch(serverMs - offset);
    final now = clock.now();
    final time = MaterialLocalizations.of(context).formatTimeOfDay(
      TimeOfDay.fromDateTime(at),
      alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
    );
    final sameDay =
        at.year == now.year && at.month == now.month && at.day == now.day;
    return sameDay ? time : '${_weekdays[at.weekday - 1]} $time';
  }

  @override
  Widget build(BuildContext context) {
    final view = widget.view;
    final local = _now();
    final state = stripState(
      StripInput(
        status: view.status,
        room: view.room,
        localNowMs: local,
        serverNowMs: view.serverNow(local) ?? local,
        statusSinceMs: _since,
        retryAtLocalMs: view.retryAtLocalMs,
        self: widget.self,
        personal: widget.personal,
        wallClock: _wallClock,
      ),
    );
    _wake?.cancel();
    final wake = state.wakeInMs;
    if (wake != null) {
      _wake = Timer(Duration(milliseconds: wake.clamp(16, _maxWakeMs)), () {
        if (mounted) setState(() {});
      });
    }
    final line = state.line;
    final motion = MotionScope.of(context).profile;
    return AnimatedSwitcher(
      key: ValueKey('strip-${context.skin.id}'),
      duration: motion.fade,
      switchInCurve: motion.fadeCurve,
      switchOutCurve: motion.fadeCurve,
      child: line == null
          ? const SizedBox(width: double.infinity, key: ValueKey('no-strip'))
          : Padding(
              key: ValueKey('strip-${line.icon}-${line.tone}-${line.action}'),
              padding: const EdgeInsets.fromLTRB(14, 4, 14, 6),
              child: Center(
                child: context.skin.quotaStrip(
                  context,
                  QuotaData(
                    line: line,
                    actionLabel: switch (line.action) {
                      StripAction.retry => 'Retry now',
                      StripAction.reload => 'Reload',
                      null => null,
                    },
                    onAction: switch (line.action) {
                      StripAction.retry => widget.onRetry,
                      StripAction.reload => widget.onReload,
                      null => null,
                    },
                  ),
                ),
              ),
            ),
    );
  }
}
