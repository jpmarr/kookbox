import 'dart:async';

import 'package:clock/clock.dart';
import 'package:material_ui/material_ui.dart';

import '../../domain/notices.dart' show plainText;
import '../../domain/room_strip.dart';
import '../../net/room_connection.dart';
import '../../skin/skin.dart';
import '../../skin/skin_scope.dart';
import '../../ui/wall_clock.dart';

const _maxWakeMs = 3600 * 1000;
const _overhang = 8.0;

class QuotaBadge extends StatefulWidget {
  const QuotaBadge({
    super.key,
    required this.view,
    required this.child,
    this.self,
  });

  final RoomView view;
  final String? self;
  final Widget child;

  @override
  State<QuotaBadge> createState() => _QuotaBadgeState();
}

class _QuotaBadgeState extends State<QuotaBadge> {
  Timer? _wake;

  @override
  void dispose() {
    _wake?.cancel();
    super.dispose();
  }

  void _explain(StripLine line) =>
      showToast(context, ToastData.rich(line.runs, tag: 'quota'));

  @override
  Widget build(BuildContext context) {
    final view = widget.view;
    final local = clock.now().millisecondsSinceEpoch;
    final state = quotaState(
      StripInput(
        status: view.status,
        room: view.room,
        localNowMs: local,
        serverNowMs: view.serverNow(local) ?? local,
        statusSinceMs: local,
        self: widget.self,
        wallClock: (ms) => wallClock(context, ms, view.serverOffsetMs),
      ),
    );
    _wake?.cancel();
    final wake = state.wakeInMs;
    if (wake != null) {
      _wake = Timer(Duration(milliseconds: wake.clamp(16, _maxWakeMs)), () {
        if (mounted) setState(() {});
      });
    }
    final line = state.line, badge = state.badge;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        widget.child,
        if (line != null && badge != null)
          Positioned(
            top: -_overhang,
            right: -_overhang,
            child: Semantics(
              button: true,
              label: plainText(line.runs),
              excludeSemantics: true,
              onTap: () => _explain(line),
              child: GestureDetector(
                key: const Key('quota-badge'),
                behavior: HitTestBehavior.opaque,
                onTap: () => _explain(line),
                child: context.skin.quotaBadge(
                  context,
                  QuotaBadgeData(label: badge, tone: line.tone),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
