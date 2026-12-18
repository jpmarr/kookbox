import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'frame_clock.dart';
import 'motion_profile.dart';

class MotionScope extends ConsumerStatefulWidget {
  const MotionScope({super.key, required this.child, this.clock});

  final Widget child;

  final FrameClock? clock;

  static MotionContext of(BuildContext context) {
    final scope = context
        .dependOnInheritedWidgetOfExactType<_MotionInherited>();
    assert(scope != null, 'no MotionScope above this widget');
    return scope!.motion;
  }

  @override
  ConsumerState<MotionScope> createState() => _MotionScopeState();
}

class _MotionScopeState extends ConsumerState<MotionScope>
    with SingleTickerProviderStateMixin {
  late final bool _ownsClock;
  late final FrameClock _clock;

  @override
  void initState() {
    super.initState();
    _ownsClock = widget.clock == null;
    _clock = widget.clock ?? TickerFrameClock(this);
  }

  @override
  void didUpdateWidget(MotionScope old) {
    super.didUpdateWidget(old);
    assert(
      identical(old.clock, widget.clock),
      'a MotionScope keeps its clock for life',
    );
  }

  @override
  void dispose() {
    if (_ownsClock) _clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final profile = ref.watch(motionProfileProvider);
    final reduce = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    return _MotionInherited(
      motion: MotionContext(
        clock: _clock,
        profile: reduce ? profile.asReduced() : profile,
      ),
      child: widget.child,
    );
  }
}

class MotionOverride extends StatelessWidget {
  const MotionOverride({super.key, required this.reduced, required this.child});

  final bool reduced;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final parent = MotionScope.of(context);
    final base = ProviderScope.containerOf(
      context,
      listen: false,
    ).read(motionProfileProvider);
    return _MotionInherited(
      motion: MotionContext(
        clock: parent.clock,
        profile: reduced ? base.asReduced() : base,
      ),
      child: child,
    );
  }
}

@immutable
class MotionContext {
  const MotionContext({required this.clock, required this.profile});

  final FrameClock clock;
  final MotionProfile profile;

  @override
  bool operator ==(Object other) =>
      other is MotionContext &&
      identical(other.clock, clock) &&
      identical(other.profile, profile);

  @override
  int get hashCode => Object.hash(clock, profile);
}

class _MotionInherited extends InheritedWidget {
  const _MotionInherited({required this.motion, required super.child});

  final MotionContext motion;

  @override
  bool updateShouldNotify(_MotionInherited old) => old.motion != motion;
}
