import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../domain/notices.dart' show activeBan;
import '../../fx/fx_host.dart';
import '../../net/room_connection.dart';
import '../../protocol/protocol.dart';
import '../../skin/skin.dart';
import '../../skin/skin_scope.dart';
import '../../state/room_state.dart';
import '../display/speaker.dart';
import 'quota_badge.dart';
import 'volume_control.dart';

const dockClearance = 110.0;

typedef ActorLookup = ActorData? Function(String userId);

TransportData pauseStatus(
  RoomState room, {
  String? self,
  ActorLookup? actorOf,
}) {
  final by = room.pausedBy;
  final byName = room.pausedByName;
  return TransportData(
    paused: room.paused,
    pausedBy: by == null
        ? null
        : actorOf?.call(by) ??
              (by == self
                  ? ActorData(name: 'you', userId: by)
                  : byName == null
                  ? null
                  : ActorData(name: byName, userId: by)),
    pausedBySelf: by != null && by == self,
    stalled: room.stalled,
  );
}

const _banRecheckMs = 60 * 60 * 1000;

int _wallClock() => DateTime.now().millisecondsSinceEpoch;

class RoomDock extends StatefulWidget {
  const RoomDock({
    super.key,
    required this.view,
    required this.send,
    required this.onRequest,
    this.self,
    this.actorOf,
    this.canTransport = false,
    this.canVolume = false,
    this.canSkip = false,
    this.listening,
    this.onLevelChosen,
    this.clock = _wallClock,
  });

  final RoomView view;
  final Future<Result> Function(Command) send;
  final VoidCallback onRequest;
  final String? self;
  final ActorLookup? actorOf;
  final bool canTransport, canVolume, canSkip;

  /// This device's speaker while it plays; the slider then sets its level.
  final Speaker? listening;
  final ValueChanged<int>? onLevelChosen;
  final int Function() clock;

  @override
  State<RoomDock> createState() => _RoomDockState();
}

class _RoomDockState extends State<RoomDock> {
  late final _volume = VolumeControl(
    (v) => _command(
      Command(setVolume: SetVolume(volume: v)),
      'Could not change the volume',
      tag: 'volume-error',
    ),
  );
  var _toggling = false, _skipping = false;
  Timer? _banEnds;

  RoomState get _room => widget.view.room;

  @override
  void initState() {
    super.initState();
    _volume.sync(_room.volume);
  }

  @override
  void didUpdateWidget(RoomDock old) {
    super.didUpdateWidget(old);
    if (widget.view.status != LinkStatus.live || widget.listening != null) {
      _volume.cancel();
    }
    _volume.sync(_room.volume);
  }

  @override
  void dispose() {
    _banEnds?.cancel();
    _volume.dispose();
    super.dispose();
  }

  Future<bool> _command(Command cmd, String failure, {String? tag}) async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    String? error;
    try {
      await widget.send(cmd);
    } on CommandError catch (e) {
      error = e.error.detail.isEmpty ? e.toString() : e.error.detail;
    } catch (e) {
      error = '$e';
    }
    if (error != null && messenger != null && mounted) {
      toastVia(
        messenger,
        ToastData('$failure: $error', kind: ToastKind.error, tag: tag),
      );
    }
    return error == null;
  }

  Future<void> _toggle() async {
    if (_toggling) return;
    final pause = !_room.paused;
    setState(() => _toggling = true);
    await _command(
      Command(setTransport: SetTransport(paused: pause)),
      pause ? 'Could not pause' : 'Could not resume',
    );
    if (mounted) setState(() => _toggling = false);
  }

  Future<void> _skip() async {
    final entry = _room.nowPlaying;
    if (entry == null || _skipping) return;
    setState(() => _skipping = true);
    await _command(
      Command(skip: Skip(entryId: entry.id)),
      'Could not skip ${entry.track.title}',
    );
    if (mounted) setState(() => _skipping = false);
  }

  /// Rebuilds when a timed ban lifts, so the controls come back on their own.
  bool _banned() {
    _banEnds?.cancel();
    _banEnds = null;
    final self = widget.self;
    final now = widget.view.serverNow(widget.clock());
    if (self == null || now == null) return false;
    final ban = activeBan(_room, self, now);
    if (ban == null) return false;
    if (ban.hasUntilUnixMs()) {
      final left = math.min(ban.untilUnixMs.toInt() - now + 1, _banRecheckMs);
      _banEnds = Timer(Duration(milliseconds: left), () {
        if (mounted) setState(() {});
      });
    }
    return true;
  }

  TransportData? _transport() {
    final banned = _banned();
    final toggle = widget.canTransport && !banned;
    final volume = widget.canVolume && !banned;
    final skip = widget.canSkip && !banned;
    if (!toggle && !volume && !skip) return null;
    final speaker = widget.listening;
    final status = pauseStatus(
      _room,
      self: widget.self,
      actorOf: widget.actorOf,
    );
    return TransportData(
      paused: status.paused,
      pausedBy: status.pausedBy,
      pausedBySelf: status.pausedBySelf,
      stalled: status.stalled,
      busy: _toggling,
      live: widget.view.status == LinkStatus.live,
      onToggle: toggle ? _toggle : null,
      volume: speaker != null
          ? (speaker.canSetLevel ? speaker.level : null)
          : (volume ? _volume.shown : null),
      localVolume: speaker != null,
      onVolume: speaker?.setLevel ?? _volume.drag,
      onVolumeEnd: speaker != null
          ? (v) {
              speaker.setLevel(v);
              widget.onLevelChosen?.call(v);
            }
          : (v) => unawaited(_volume.end(v)),
      onVolumeCancel: _volume.cancel,
      onSkip: skip ? _skip : null,
      skipReady:
          _room.nowPlaying != null &&
          !_skipping &&
          _room.allows('skip', fallback: widget.canSkip),
    );
  }

  @override
  Widget build(BuildContext context) {
    final skin = context.skin;
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 8, 14, 16),
        child: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: skin.dock(
              context,
              DockData(
                transport: _transport(),
                request: QuotaBadge(
                  view: widget.view,
                  self: widget.self,
                  child: FxAnchor(
                    id: 'request',
                    child: skin.primaryAction(
                      context,
                      ActionData(
                        key: const Key('request'),
                        icon: Icons.add,
                        label: 'Request a track',
                        onPressed: widget.onRequest,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
