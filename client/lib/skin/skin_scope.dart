import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../fx/fx_host.dart';
import '../fx/weather.dart';
import '../motion/fx_level.dart';
import '../motion/motion_scope.dart';
import '../theme/art_accent.dart';
import '../theme/art_palette.dart';
import '../theme/core_tokens.dart';
import '../theme/resolver.dart';
import '../theme/token_tween.dart';
import '../theme/tokens.dart';
import 'registry.dart';
import 'skin.dart';

export '../ui/toast_host.dart' show showToast, toastVia;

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
  const SkinData(this.skin, this.tokens, this.fx, [this.level = FxLevel.off]);

  final Skin skin;
  final ThemeTokens tokens;
  final Set<FxSlot> fx;
  final FxLevel level;

  @override
  bool operator ==(Object other) =>
      other is SkinData &&
      identical(other.skin, skin) &&
      other.tokens == tokens &&
      other.level == level &&
      setEquals(other.fx, fx);

  @override
  int get hashCode =>
      Object.hash(skin, tokens, level, Object.hashAllUnordered(fx));
}

extension SkinContext on BuildContext {
  Skin get skin => SkinScope.of(this).skin;
  ThemeTokens get tokens => SkinScope.of(this).tokens;
  FxLevel get fxLevel => SkinScope.of(this).level;
}

class _SkinScopeState extends ConsumerState<SkinScope> {
  TokenTween? _tween;
  List<Color> _art = const [];
  ({ThemeTokens tokens, List<Color> art, Skin skin})? _accentKey;
  ThemeTokens? _accented;
  bool _artTarget = false, _guard = false;

  ThemeTokens _target(ResolvedTheme theme, Skin skin) {
    if (theme.tokens[Tk.artAccent] != true ||
        ref.watch(a11yPrefsProvider).highContrast) {
      _art = const [];
      return theme.tokens;
    }
    final palette = ref.watch(ambientPaletteProvider);
    if (palette != null) _art = palette;
    final key = _accentKey;
    if (key == null ||
        key.tokens != theme.tokens ||
        !listEquals(key.art, _art) ||
        !identical(key.skin, skin)) {
      _accentKey = (tokens: theme.tokens, art: _art, skin: skin);
      _accented = artAccented(theme.tokens, _art, skin.contrastPairs);
    }
    return _accented!;
  }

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
    final level = motion.reduced ? FxLevel.off : ref.watch(fxLevelProvider);
    final target = _target(theme, skin);
    final art = target != theme.tokens;
    final tween = _tween!;
    if (target != tween.target) {
      _guard = art || _artTarget || (_guard && tween.isAnimating);
    }
    _artTarget = art;
    tween.retarget(target, motion);
    return ValueListenableBuilder(
      valueListenable: tween,
      child: widget.child,
      builder: (context, frame, child) {
        final tokens = _guard && frame != tween.target
            ? readableAccent(frame, tween.target, skin.contrastPairs)
            : frame;
        return _SkinInherited(
          data: SkinData(skin, tokens, theme.fx, level),
          child: Theme(
            data: skin.material(tokens),
            child: _Layers(
              skin: skin,
              theme: theme,
              tokens: tokens,
              child: child!,
            ),
          ),
        );
      },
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
    final weather = skin.flameFx
        ? theme.fx.intersection(weatherSlots)
        : const <FxSlot>{};
    final fx = theme.fx.difference(weather).toList()
      ..sort((a, b) => a.index.compareTo(b.index));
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
        FxHost(
          level: context.fxLevel,
          palette: skin.fxPalette(tokens),
          enabled: skin.flameFx,
          weather: weather,
          still: (context, slot) => skin.fx(context, slot, animate: false),
          child: Stack(
            fit: StackFit.expand,
            children: [
              child,
              IgnorePointer(
                child: AnimatedSwitcher(
                  duration: motion.fade,
                  layoutBuilder: _fill,
                  child: Stack(
                    key: ValueKey(
                      'fx-${skin.id}-${fx.map((f) => f.name).join(',')}',
                    ),
                    fit: StackFit.expand,
                    children: [
                      for (final f in fx)
                        skin.fx(
                          context,
                          f,
                          animate: context.fxLevel != FxLevel.off,
                        ),
                    ],
                  ),
                ),
              ),
            ],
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
