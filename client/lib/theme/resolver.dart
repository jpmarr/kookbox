import 'package:flutter/foundation.dart';

import '../skin/skin.dart';
import 'tokens.dart';

@immutable
class EventOverlay {
  const EventOverlay({
    required this.id,
    required this.priority,
    this.patch = const TokenPatch(),
    this.fx = const {},
  });

  final String id;
  final int priority;
  final TokenPatch patch;
  final Set<FxSlot> fx;
}

@immutable
class A11yPrefs {
  const A11yPrefs({this.highContrast = false});

  final bool highContrast;
}

@immutable
class ResolvedTheme {
  const ResolvedTheme({
    required this.skinId,
    required this.tokens,
    this.fx = const {},
    this.activeEventId,
  });

  final String skinId;
  final ThemeTokens tokens;
  final Set<FxSlot> fx;
  final String? activeEventId;

  @override
  bool operator ==(Object other) =>
      other is ResolvedTheme &&
      other.skinId == skinId &&
      other.tokens == tokens &&
      setEquals(other.fx, fx) &&
      other.activeEventId == activeEventId;

  @override
  int get hashCode =>
      Object.hash(skinId, tokens, Object.hashAllUnordered(fx), activeEventId);
}

/// Skin defaults ← room theme ← events (low to high priority) ← a11y.
ResolvedTheme resolveTheme(
  Skin skin, {
  TokenPatch room = const TokenPatch(),
  List<EventOverlay> events = const [],
  A11yPrefs a11y = const A11yPrefs(),
}) {
  final ordered = [...events]
    ..sort((a, b) {
      final p = a.priority.compareTo(b.priority);
      return p != 0 ? p : b.id.compareTo(a.id);
    });
  var tokens = skin.schema.defaults.apply(room);
  final fx = <FxSlot>{};
  for (final e in ordered) {
    tokens = tokens.apply(e.patch);
    fx.addAll(e.fx);
  }
  if (a11y.highContrast) tokens = tokens.apply(skin.highContrast);
  return ResolvedTheme(
    skinId: skin.id,
    tokens: tokens,
    fx: fx.intersection(skin.supportedFx),
    activeEventId: ordered.lastOrNull?.id,
  );
}
