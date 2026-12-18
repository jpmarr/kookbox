import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../motion/motion_scope.dart';
import '../skin/skin.dart';
import '../skin/skin_scope.dart';
import 'toast_queue.dart';

void showToast(BuildContext context, ToastData data, {Key? key}) =>
    ProviderScope.containerOf(
      context,
      listen: false,
    ).read(toastQueueProvider).show(data.withKey(key));

void toastVia(ScaffoldMessengerState messenger, ToastData data, {Key? key}) {
  if (messenger.mounted) showToast(messenger.context, data, key: key);
}

class ToastHost extends ConsumerWidget {
  const ToastHost({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final media = MediaQuery.of(context);
    final bottom =
        ref.watch(toastInsetProvider) +
        media.viewInsets.bottom +
        media.viewPadding.bottom +
        12;
    return Stack(
      fit: StackFit.expand,
      children: [
        child,
        IgnorePointer(
          child: Center(
            child: Material(
              type: MaterialType.transparency,
              child: _StatusFlashView(flash: ref.watch(statusFlashProvider)),
            ),
          ),
        ),
        if (!ref.watch(toastLaneClaimProvider))
          Positioned(
            left: 0,
            right: 0,
            bottom: bottom,
            child: const ToastLane(),
          ),
      ],
    );
  }
}

/// Shows the current toast, centred in the space it is given.
class ToastLane extends ConsumerWidget {
  const ToastLane({super.key, this.maxWidth = 460});

  final double maxWidth;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final queue = ref.watch(toastQueueProvider);
    final motion = MotionScope.of(context).profile;
    return ListenableBuilder(
      listenable: queue,
      builder: (context, _) {
        final shown = queue.current;
        return AnimatedSwitcher(
          key: ValueKey('toasts-${context.skin.id}'),
          duration: motion.standard,
          reverseDuration: motion.fade,
          switchInCurve: motion.enter,
          switchOutCurve: motion.fadeCurve,
          transitionBuilder: (child, animation) => motion.reduced
              ? FadeTransition(opacity: animation, child: child)
              : FadeTransition(
                  opacity: animation,
                  child: SlideTransition(
                    position: Tween(
                      begin: const Offset(0, .35),
                      end: Offset.zero,
                    ).animate(animation),
                    child: ScaleTransition(
                      scale: Tween(begin: .94, end: 1.0).animate(animation),
                      child: child,
                    ),
                  ),
                ),
          child: shown == null
              ? const SizedBox.shrink(key: ValueKey('no-toast'))
              : _Toast(
                  key: ValueKey('toast-${shown.id}'),
                  shown: shown,
                  queue: queue,
                  maxWidth: maxWidth,
                ),
        );
      },
    );
  }
}

class _Toast extends StatelessWidget {
  const _Toast({
    super.key,
    required this.shown,
    required this.queue,
    required this.maxWidth,
  });

  final ShownToast shown;
  final ToastQueue queue;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: queue,
      builder: (context, child) =>
          IgnorePointer(ignoring: queue.current?.id != shown.id, child: child),
      child: Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxWidth),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: MouseRegion(
              onEnter: (_) => queue.pause(),
              onExit: (_) => queue.resume(),
              child: Dismissible(
                key: ValueKey('dismiss-${shown.id}'),
                onDismissed: (_) => queue.dismiss(shown.id),
                child: GestureDetector(
                  onTap: () => queue.dismiss(shown.id),
                  child: Semantics(
                    container: true,
                    liveRegion: true,
                    child: Material(
                      type: MaterialType.transparency,
                      child: KeyedSubtree(
                        key: shown.data.widgetKey,
                        child: context.skin.toast(context, shown.data),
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

class _StatusFlashView extends StatefulWidget {
  const _StatusFlashView({required this.flash});

  final StatusFlash flash;

  @override
  State<_StatusFlashView> createState() => _StatusFlashViewState();
}

class _StatusFlashViewState extends State<_StatusFlashView> {
  var _visible = false;
  Timer? _hide;

  @override
  void initState() {
    super.initState();
    widget.flash.addListener(_shown);
  }

  @override
  void didUpdateWidget(_StatusFlashView old) {
    super.didUpdateWidget(old);
    if (old.flash != widget.flash) {
      old.flash.removeListener(_shown);
      widget.flash.addListener(_shown);
    }
  }

  @override
  void dispose() {
    widget.flash.removeListener(_shown);
    _hide?.cancel();
    super.dispose();
  }

  void _shown() {
    _hide?.cancel();
    _hide = Timer(statusHold, () {
      if (mounted) setState(() => _visible = false);
    });
    setState(() => _visible = true);
  }

  @override
  Widget build(BuildContext context) {
    final data = widget.flash.data;
    if (data == null) return const SizedBox.shrink();
    final motion = MotionScope.of(context).profile;
    return AnimatedOpacity(
      key: const Key('status-overlay'),
      opacity: _visible ? 1 : 0,
      duration: motion.fade,
      curve: motion.fadeCurve,
      child: AnimatedScale(
        scale: _visible || motion.reduced ? 1 : .9,
        duration: motion.fade,
        curve: motion.enter,
        child: Semantics(
          liveRegion: true,
          label: data.label,
          child: context.skin.statusOverlay(context, data),
        ),
      ),
    );
  }
}
