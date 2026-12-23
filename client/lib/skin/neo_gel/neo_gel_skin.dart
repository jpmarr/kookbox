import 'package:material_ui/material_ui.dart';

import '../../fx/fx_cue.dart';
import '../../motion/choreographed_queue.dart';
import '../../motion/motion_profile.dart';
import '../../protocol/protocol.dart';
import '../../theme/contrast.dart';
import '../../theme/core_tokens.dart';
import '../../theme/tokens.dart';
import '../common.dart';
import '../skin.dart';
import '../skin_scope.dart';
import 'background.dart';
import 'chart_row.dart';
import 'controls.dart';
import 'hero.dart';
import 'library_row.dart';
import 'materials.dart';
import 'member_row.dart';
import 'notices.dart';
import 'poll_pie.dart';
import 'tiles.dart';
import 'transport.dart';

class NeoGelSkin extends Skin {
  const NeoGelSkin();

  static const skinId = 'neo-gel';

  static final _schema = TokenSchema(
    [
      ...coreTokenSpecs,
      const TokenSpec.number(NgTk.gloss, min: 0, max: 1),
      const TokenSpec.number(NgTk.glow, min: 0, max: 1),
      const TokenSpec.number(NgTk.frost, min: 0, max: 1),
      const TokenSpec.color(NgTk.keep),
      const TokenSpec.color(NgTk.accentAlt),
      const TokenSpec.color(NgTk.blob1),
      const TokenSpec.color(NgTk.blob2),
      const TokenSpec.color(NgTk.blob3),
      const TokenSpec.number(NgTk.grain, min: 0, max: 1),
      const TokenSpec.number(NgTk.scanline, min: 0, max: 1),
      const TokenSpec.flag(NgTk.artTint),
    ],
    {
      Tk.brightness: 'dark',
      Tk.background: const Color(0xFF0D0A1A),
      Tk.backgroundAlt: const Color(0xFF1C142C),
      Tk.surface: const Color(0xFF1A1428),
      Tk.surfaceAlt: const Color(0xFF2A2140),
      Tk.onSurface: const Color(0xFFF3EEFA),
      Tk.muted: const Color(0xFFA39BB5),
      Tk.outline: const Color(0xFF3A3150),
      Tk.accent: const Color(0xFFFF4D7A),
      Tk.onAccent: const Color(0xFF1A0010),
      Tk.danger: const Color(0xFFFF4D6A),
      Tk.balloon: const Color(0xFFFFE066),
      Tk.onBalloon: const Color(0xFF3B3000),
      Tk.radiusTile: 14.0,
      Tk.radiusPanel: 22.0,
      Tk.spaceUnit: 8.0,
      Tk.elevation: 8.0,
      Tk.artAccent: false,
      Tk.avatar('red'): const Color(0xFFE5484D),
      Tk.avatar('orange'): const Color(0xFFEF7C22),
      Tk.avatar('amber'): const Color(0xFFE9A800),
      Tk.avatar('green'): const Color(0xFF4EA533),
      Tk.avatar('teal'): const Color(0xFF1F9A92),
      Tk.avatar('blue'): const Color(0xFF3E7BFA),
      Tk.avatar('indigo'): const Color(0xFF6E56CF),
      Tk.avatar('pink'): const Color(0xFFD9468F),
      NgTk.gloss: .9,
      NgTk.glow: .32,
      NgTk.frost: 0.0,
      NgTk.keep: const Color(0xFF3DDC84),
      NgTk.accentAlt: const Color(0xFFFFB04A),
      NgTk.blob1: const Color(0xBFC2185B),
      NgTk.blob2: const Color(0x80FF7043),
      NgTk.blob3: const Color(0x995E35B1),
      NgTk.grain: 1.0,
      NgTk.scanline: 1.0,
      NgTk.artTint: true,
      ...soundDefaults,
    },
  );

  static final _highContrast = TokenPatch({
    Tk.brightness: 'dark',
    Tk.background: const Color(0xFF000000),
    Tk.backgroundAlt: const Color(0xFF000000),
    Tk.surface: const Color(0xFF000000),
    Tk.surfaceAlt: const Color(0xFF141414),
    Tk.onSurface: const Color(0xFFFFFFFF),
    Tk.muted: const Color(0xFFE0E0E0),
    Tk.outline: const Color(0xFFFFFFFF),
    Tk.accent: const Color(0xFFFF8FAB),
    Tk.onAccent: const Color(0xFF000000),
    Tk.danger: const Color(0xFFFF8A95),
    Tk.balloon: const Color(0xFFFFE066),
    Tk.onBalloon: const Color(0xFF000000),
    NgTk.accentAlt: const Color(0xFFFFD08A),
    NgTk.gloss: 0.0,
    NgTk.glow: 0.0,
    NgTk.frost: 0.0,
    NgTk.blob1: const Color(0x00000000),
    NgTk.blob2: const Color(0x00000000),
    NgTk.blob3: const Color(0x00000000),
    NgTk.grain: 0.0,
    NgTk.scanline: 0.0,
    NgTk.artTint: false,
  });

  @override
  String get id => skinId;

  @override
  String get name => 'Neo-gel';

  @override
  TokenSchema get schema => _schema;

  @override
  TokenPatch get highContrast => _highContrast;

  // Panels are translucent onSurface glass; the shader's art-lit blobs are not modelled.
  static const _panel = [ContrastLayer(Tk.onSurface, .12)];
  static const _pollWell = [ContrastLayer(Tk.onSurface, .07)];
  static const _hoveredRow = [
    ContrastLayer(Tk.onSurface, .06),
    ContrastLayer(Tk.onSurface, .05),
  ];

  static ContrastPair _pill(String label, String key) => ContrastPair(
    label,
    fg: pillLabel(key),
    layers: [..._hoveredRow, ContrastLayer(key, .16)],
    base: Tk.background,
  );

  @override
  List<ContrastPair> get contrastPairs => [
    ..._fixedPairs,
    _pill('New pills', Tk.accent),
    _pill('Queued pills', NgTk.keep),
    _pill('Banned pills', Tk.danger),
    const ContrastPair(
      'Banned titles',
      fg: ContrastLayer(Tk.danger),
      layers: _hoveredRow,
      base: Tk.background,
    ),
  ];

  static const _fixedPairs = [
    ContrastPair(
      'Text on panels',
      fg: ContrastLayer(Tk.onSurface),
      layers: _panel,
      base: Tk.background,
    ),
    ContrastPair(
      'Secondary text',
      fg: ContrastLayer(Tk.onSurface, .55),
      layers: _panel,
      base: Tk.background,
    ),
    ContrastPair(
      'Keep votes',
      fg: ContrastLayer(NgTk.keep),
      layers: _pollWell,
      base: Tk.background,
    ),
    ContrastPair(
      'Skip votes',
      fg: ContrastLayer(Tk.danger),
      layers: _pollWell,
      base: Tk.background,
    ),
    ContrastPair(
      'Source badges',
      fg: ContrastLayer(Tk.muted),
      layers: _panel,
      base: Tk.background,
      min: uiContrast,
    ),
    ContrastPair(
      'Accent highlights',
      fg: ContrastLayer(Tk.accent),
      layers: _panel,
      base: Tk.background,
    ),
    ContrastPair(
      'Accent on dialogs',
      fg: ContrastLayer(Tk.accent),
      base: Tk.surface,
    ),
    ContrastPair(
      'Accent on raised surfaces',
      fg: ContrastLayer(Tk.accent),
      base: Tk.surfaceAlt,
    ),
    ContrastPair(
      'Secondary highlights',
      fg: ContrastLayer(NgTk.accentAlt),
      layers: _panel,
      base: Tk.background,
    ),
    ContrastPair(
      'Dedications',
      fg: ContrastLayer(Tk.onBalloon),
      base: Tk.balloon,
    ),
    ContrastPair('Buttons', fg: ContrastLayer(Tk.onAccent), base: Tk.accent),
    ContrastPair(
      'Keep buttons',
      fg: ContrastLayer(Tk.onAccent),
      base: NgTk.keep,
    ),
    ContrastPair(
      'Skip buttons',
      fg: ContrastLayer(Tk.onAccent),
      base: Tk.danger,
    ),
  ];

  @override
  MotionProfile get motion => MotionProfile.neoGel;

  @override
  Set<FxSlot> get supportedFx => const {
    FxSlot.snow,
    FxSlot.glow,
    FxSlot.petals,
    FxSlot.fireworks,
  };

  @override
  bool get flameFx => true;

  @override
  FxPalette fxPalette(ThemeTokens t) => FxPalette(
    ink: t.color(Tk.onSurface),
    accent: t.color(Tk.accent),
    accentAlt: t.color(NgTk.accentAlt),
    keep: t.color(NgTk.keep),
    danger: t.color(Tk.danger),
    balloon: t.color(Tk.balloon),
  );

  @override
  Set<String> get shaders => const {
    'shaders/neo_gel_bg.frag',
    'shaders/gel.frag',
  };

  @override
  ThemeData material(ThemeTokens t) =>
      materialFromTokens(t, text: figtreeTheme, buttonRadius: 999).copyWith(
        tooltipTheme: TooltipThemeData(
          decoration: BoxDecoration(
            color: t.color(Tk.surfaceAlt),
            borderRadius: BorderRadius.circular(8),
          ),
          textStyle: figtree(12, 600, t.color(Tk.onSurface)),
        ),
      );

  @override
  Widget background(BuildContext context, ThemeTokens t) =>
      NeoGelBackground(tokens: t);

  @override
  double tileExtent(TileRole role) => switch (role) {
    TileRole.history => 40,
    TileRole.playing => 190,
    TileRole.queued => 56,
  };

  @override
  Widget queueTile(BuildContext context, QueueTileData d) => NeoGelQueueTile(d);

  @override
  Widget playingTile(BuildContext context, PlayingData d) =>
      NeoGelPlayingTile(d);

  @override
  Widget pollPie(BuildContext context, PollData d, {double size = 56}) =>
      NeoGelPollPie(d, size: size);

  @override
  Widget pollBurst(
    BuildContext context,
    Color colour, {
    VoidCallback? onDone,
  }) => NeoGelPollBurst(colour: colour, onDone: onDone);

  @override
  double get pollControlsExtent => 38;

  @override
  double get pinnedTopInset => 8;

  @override
  Color voteColour(ThemeTokens t, {required bool keep}) =>
      t.color(keep ? NgTk.keep : Tk.danger);

  @override
  Widget toast(BuildContext context, ToastData d) => NeoGelToast(d);

  @override
  Widget tabBar(BuildContext context, TabBarData d) => NeoGelTabBar(d);

  @override
  Widget balloon(BuildContext context, BalloonData d) => NeoGelBalloon(d);

  @override
  Widget avatarFrame(BuildContext context, AvatarData d) => NeoGelAvatar(d);

  @override
  Widget trackArt(BuildContext context, Track track, double size) =>
      ArtThumb(track: track, size: size, radius: 8);

  @override
  Widget chartRow(BuildContext context, ChartRowData d) => NeoGelChartRow(d);

  @override
  Widget memberRow(BuildContext context, MemberRowData d) => NeoGelMemberRow(d);

  @override
  Widget libraryRow(BuildContext context, LibraryRowData d) =>
      NeoGelLibraryRow(d);

  @override
  Widget statusOverlay(BuildContext context, StatusData d) => NeoGelStatus(d);

  @override
  Widget quotaStrip(BuildContext context, QuotaData d) => NeoGelQuotaStrip(d);

  @override
  Widget quotaBadge(BuildContext context, QuotaBadgeData d) =>
      NeoGelQuotaBadge(d);

  @override
  Widget displayHero(BuildContext context, HeroData d) => NeoGelHero(d);

  @override
  Widget dock(BuildContext context, DockData d) => NeoGelDock(d);

  @override
  Widget primaryAction(BuildContext context, ActionData d) => Tooltip(
    message: d.label,
    child: GelButton(
      key: d.key,
      circle: true,
      semanticLabel: d.label,
      onPressed: d.onPressed,
      child: Icon(d.icon),
    ),
  );

  @override
  Widget litIcon(BuildContext context, Widget child) => GelSurface(
    kind: GelKind.candy,
    radius: 17,
    tint: context.tokens.color(Tk.accent),
    child: child,
  );

  @override
  Widget fx(BuildContext context, FxSlot slot, {required bool animate}) {
    final t = context.tokens;
    return switch (slot) {
      FxSlot.snow => SnowLayer(
        color: t.color(Tk.onSurface).withValues(alpha: .8),
        animate: animate,
      ),
      FxSlot.glow => DecoratedBox(
        decoration: BoxDecoration(
          gradient: RadialGradient(
            colors: [
              t.color(Tk.accent).withValues(alpha: .18),
              t.color(Tk.accent).withValues(alpha: 0),
            ],
          ),
        ),
      ),
      FxSlot.petals => PetalStill(
        colors: [
          t.color(Tk.accent),
          t.color(NgTk.accentAlt),
          t.color(Tk.onSurface),
        ],
      ),
      FxSlot.sparkle || FxSlot.fireworks => const SizedBox.shrink(),
    };
  }
}
