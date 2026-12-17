import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../theme/resolver.dart';
import '../theme/tokens.dart';
import 'minimal/minimal_skin.dart';
import 'neo_gel/neo_gel_skin.dart';
import 'skin.dart';

const defaultSkinId = NeoGelSkin.skinId;

final skinRegistryProvider = Provider<Map<String, Skin>>(
  (_) => {
    for (final s in const <Skin>[NeoGelSkin(), MinimalSkin()]) s.id: s,
  },
);

class SkinOverride extends Notifier<String?> {
  @override
  String? build() {
    final id = Uri.base.queryParameters['skin'];
    return ref.read(skinRegistryProvider).containsKey(id) ? id : null;
  }

  void set(String? id) => state = id;

  void restore(String? id) {
    if (ref.mounted) state = id;
  }
}

final skinOverrideProvider = NotifierProvider<SkinOverride, String?>(
  SkinOverride.new,
);

class ServerTheme extends Notifier<ResolvedTheme?> {
  Object? _owner;

  @override
  ResolvedTheme? build() => null;

  void set(ResolvedTheme? theme, {Object? owner}) {
    _owner = owner;
    if (theme != state) state = theme;
  }

  void release(Object owner) {
    if (ref.mounted && identical(owner, _owner)) set(null);
  }
}

final serverThemeProvider = NotifierProvider<ServerTheme, ResolvedTheme?>(
  ServerTheme.new,
);

class EventInput {
  const EventInput({
    required this.id,
    required this.priority,
    this.patch = const {},
    this.fx = const {},
  });

  final String id;
  final int priority;
  final Map<String, Object?> patch;
  final Set<FxSlot> fx;
}

class ThemeInput {
  const ThemeInput({this.roomJson, this.events = const []});

  final String? roomJson;
  final List<EventInput> events;
}

class LocalThemeInput extends Notifier<ThemeInput> {
  @override
  ThemeInput build() => const ThemeInput();

  void set(ThemeInput input) => state = input;
}

final localThemeInputProvider = NotifierProvider<LocalThemeInput, ThemeInput>(
  LocalThemeInput.new,
);

class A11yPrefsNotifier extends Notifier<A11yPrefs> {
  @override
  A11yPrefs build() => const A11yPrefs();

  void set(A11yPrefs prefs) => state = prefs;
}

final a11yPrefsProvider = NotifierProvider<A11yPrefsNotifier, A11yPrefs>(
  A11yPrefsNotifier.new,
);

final activeSkinProvider = Provider<Skin>((ref) {
  final skins = ref.watch(skinRegistryProvider);
  final id =
      ref.watch(skinOverrideProvider) ?? ref.watch(serverThemeProvider)?.skinId;
  return skins[id] ?? skins[defaultSkinId]!;
});

final resolvedThemeProvider = Provider<ResolvedTheme>((ref) {
  final skin = ref.watch(activeSkinProvider);
  final a11y = ref.watch(a11yPrefsProvider);
  final server = ref.watch(serverThemeProvider);
  if (server != null && server.skinId == skin.id) {
    return a11y.highContrast
        ? ResolvedTheme(
            skinId: server.skinId,
            tokens: server.tokens.apply(skin.highContrast),
            fx: server.fx,
            activeEventId: server.activeEventId,
          )
        : server;
  }
  final local = ref.watch(localThemeProvider);
  return resolveTheme(
    skin,
    room: local.room.patch,
    events: local.events,
    a11y: a11y,
  );
});

class LocalTheme {
  const LocalTheme(this.room, this.events, this.eventErrors);

  final TokenValidation room;
  final List<EventOverlay> events;
  final List<TokenError> eventErrors;

  List<TokenError> get errors => [...room.errors, ...eventErrors];
}

final localThemeProvider = Provider<LocalTheme>((ref) {
  final schema = ref.watch(activeSkinProvider).schema;
  final input = ref.watch(localThemeInputProvider);
  final json = input.roomJson;
  final events = <EventOverlay>[];
  final eventErrors = <TokenError>[];
  for (final e in input.events) {
    final v = schema.validate(e.patch);
    events.add(
      EventOverlay(id: e.id, priority: e.priority, patch: v.patch, fx: e.fx),
    );
    eventErrors.addAll([
      for (final err in v.errors) TokenError('${e.id}/${err.key}', err.message),
    ]);
  }
  return LocalTheme(
    json == null
        ? const TokenValidation(TokenPatch(), [])
        : schema.decode(json),
    events,
    eventErrors,
  );
});
