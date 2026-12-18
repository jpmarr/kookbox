import 'dart:convert';
import 'dart:ui' show Color;

import '../protocol/protocol.dart' as pb;
import '../skin/registry.dart';
import '../skin/skin.dart';
import 'resolver.dart';
import 'tokens.dart';

Object? _json(pb.TokenValue v) => switch (v.whichValue()) {
  pb.TokenValue_Value.color => v.color,
  pb.TokenValue_Value.number => v.number,
  pb.TokenValue_Value.choice => v.choice,
  pb.TokenValue_Value.flag => v.flag,
  pb.TokenValue_Value.notSet => null,
};

/// Tokens the client can't use are dropped, so missing ones keep the skin's defaults.
ResolvedTheme themeFromProto(pb.ResolvedTheme t, Map<String, Skin> skins) {
  final skin = skins[t.skinId] ?? skins[defaultSkinId]!;
  final patch = skin.schema.validate({
    for (final MapEntry(:key, :value) in t.tokens.entries) key: _json(value),
  }).patch;
  final fx = {
    for (final name in t.fx) ...FxSlot.values.where((s) => s.name == name),
  }.intersection(skin.supportedFx);
  return ResolvedTheme(
    skinId: skin.id,
    tokens: skin.schema.defaults.apply(patch),
    fx: fx,
    activeEventId: t.activeEventId.isEmpty ? null : t.activeEventId,
  );
}

Map<String, Object?> themeOverrides(Skin skin, ThemeTokens tokens) => {
  for (final key in skin.schema.defaults.keys)
    if (tokens[key] != null && tokens[key] != skin.schema.defaults[key])
      key: switch (tokens[key]) {
        final Color c => formatHexColor(c),
        final v => v,
      },
};

/// The room's own token overrides, without any active event's.
Map<String, Object?> roomOverrides(
  pb.ResolvedTheme t,
  Map<String, Skin> skins,
) {
  if (t.roomTokensJson.isNotEmpty) {
    return (jsonDecode(t.roomTokensJson) as Map).cast<String, Object?>();
  }
  if (t.activeEventId.isNotEmpty) return const {};
  final theme = themeFromProto(t, skins);
  return themeOverrides(skins[theme.skinId]!, theme.tokens);
}
