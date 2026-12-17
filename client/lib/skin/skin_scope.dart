import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../motion/motion_scope.dart';
import '../theme/resolver.dart';
import '../theme/token_tween.dart';
import '../theme/tokens.dart';
import 'registry.dart';
import 'skin.dart';

class SkinScope extends ConsumerStatefulWidget {
  const SkinScope({super.key, required this.child});

  final Widget child;

  static SkinData of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<_SkinInherited>();
    assert(scope != null, 'no SkinScope above this widget');
    return scope!.data;
  }

  @override
  ConsumerState<SkinScope> createState() => _SkinScopeState();
}

@immutable
class SkinData {
  const SkinData(this.skin, this.tokens, this.fx);

  final Skin skin;
  final ThemeTokens tokens;
  final Set<FxSlot> fx;

  @override
  bool operator ==(Object other) =>
      other is SkinData &&
      identical(other.skin, skin) &&
      other.tokens == tokens &&
      setEquals(other.fx, fx);

  @override
  int get hashCode => Object.hash(skin, tokens, Object.hashAllUnordered(fx));
}

extension SkinContext on BuildContext {
  Skin get skin => SkinScope.of(this).skin;
  ThemeTokens get tokens => SkinScope.of(this).tokens;
}

class _SkinScopeState extends ConsumerState<SkinScope> {
  TokenTween? _tween;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _tween ??= TokenTween(
      ref.read(resolvedThemeProvider).tokens,
      clock: MotionScope.of(context).clock,
    );
  }

  @override
  void dispose() {
    _tween?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = ref.watch(resolvedThemeProvider);
    final skin = ref.watch(activeSkinProvider);
    final motion = MotionScope.of(context).profile;
    final tween = _tween!..retarget(theme.tokens, motion);
    return ValueListenableBuilder(
      valueListenable: tween,
      child: widget.child,
      builder: (context, tokens, child) => _SkinInherited(
        data: SkinData(skin, tokens, theme.fx),
        child: Theme(
          data: skin.material(tokens),
          child: _Layers(
            skin: skin,
            theme: theme,
            tokens: tokens,
            child: child!,
          ),
        ),
      ),
    );
  }
}

class _Layers extends StatelessWidget {
  const _Layers({
    required this.skin,
    required this.theme,
    required this.tokens,
    required this.child,
  });

  final Skin skin;
  final ResolvedTheme theme;
  final ThemeTokens tokens;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final motion = MotionScope.of(context).profile;
    final fx = theme.fx.toList()..sort((a, b) => a.index.compareTo(b.index));
    return Stack(
      fit: StackFit.expand,
      children: [
        AnimatedSwitcher(
          duration: motion.fade,
          switchInCurve: motion.fadeCurve,
          switchOutCurve: motion.fadeCurve,
          layoutBuilder: _fill,
          child: KeyedSubtree(
            key: ValueKey('background-${skin.id}'),
            child: skin.background(context, tokens),
          ),
        ),
        child,
        IgnorePointer(
          child: AnimatedSwitcher(
            duration: motion.fade,
            layoutBuilder: _fill,
            child: Stack(
              key: ValueKey('fx-${skin.id}-${fx.map((f) => f.name).join(',')}'),
              fit: StackFit.expand,
              children: [
                for (final f in fx)
                  skin.fx(context, f, animate: !motion.reduced),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

Widget _fill(Widget? current, List<Widget> previous) =>
    Stack(fit: StackFit.expand, children: [...previous, ?current]);

class _SkinInherited extends InheritedWidget {
  const _SkinInherited({required this.data, required super.child});

  final SkinData data;

  @override
  bool updateShouldNotify(_SkinInherited old) => old.data != data;
}

void showToast(BuildContext context, ToastData data, {Key? key}) =>
    toastVia(ScaffoldMessenger.of(context), data, key: key);

void toastVia(ScaffoldMessengerState messenger, ToastData data, {Key? key}) {
  messenger.showSnackBar(
    SnackBar(
      key: key,
      backgroundColor: Colors.transparent,
      elevation: 0,
      padding: EdgeInsets.zero,
      behavior: SnackBarBehavior.floating,
      content: Builder(builder: (context) => context.skin.toast(context, data)),
    ),
  );
}
