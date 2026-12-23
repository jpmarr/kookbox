import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../domain/notices.dart';
import '../domain/room_strip.dart';
import '../motion/choreographed_queue.dart';
import '../domain/poll.dart';
import '../fx/fx_cue.dart';

export '../domain/poll.dart' show PollPhase;
import '../motion/motion_profile.dart';
import '../protocol/protocol.dart';
import '../theme/art_palette.dart';
import '../theme/core_tokens.dart';
import '../theme/contrast.dart';
import '../theme/tokens.dart';
import 'skin_scope.dart';

enum FxSlot { snow, sparkle, glow, petals, fireworks }

typedef ToastKind = NoticeKind;

/// Every part lays out like [full] and paints only its own share.
enum TilePart { full, surface, content, extras }

class QueueTileData {
  const QueueTileData({
    required this.entry,
    this.role = TileRole.queued,
    this.flash = 0,
    this.position,
    this.large = false,
    this.detail,
    this.skipping = false,
    this.poll,
    this.voteFailed = false,
    this.avatarAnchor,
    this.roomy = false,
    this.part = TilePart.full,
  });

  final QueueEntry entry;
  final TileRole role;
  final TilePart part;
  final double flash;
  final int? position;
  final bool large;

  final bool roomy;

  /// When it is due, or how it ended.
  final String? detail;
  final bool skipping;
  final PollData? poll;
  final bool voteFailed;

  /// Marks the avatar, where a request's comet lands.
  final Key? avatarAnchor;
}

class PlayingData {
  const PlayingData({
    required this.entry,
    this.large = false,
    this.pinned = false,
    this.elapsedMs,
    this.progress,
    this.poll,
    this.voteFailed = false,
    this.transport,
    this.rating,
    this.onRate,
    this.part = TilePart.full,
    this.collapse = 0,
  });

  final QueueEntry? entry;
  final bool large;

  /// How far the pinned tile has shrunk towards its strip, 0 → 1.
  final double collapse;
  final TilePart part;
  final PollData? poll;
  final bool voteFailed;

  final bool pinned;
  final int? elapsedMs;
  final ValueListenable<double>? progress;
  final TransportData? transport;

  /// The listener's stars for the entry; null hides the rater.
  final int? rating;
  final ValueChanged<int>? onRate;
}

class TransportData {
  const TransportData({
    required this.paused,
    this.pausedBy,
    this.pausedBySelf = false,
    this.stalled = false,
    this.busy = false,
    this.live = true,
    this.onToggle,
    this.volume,
    this.localVolume = false,
    this.onVolume,
    this.onVolumeEnd,
    this.onVolumeCancel,
    this.onSkip,
    this.skipReady = false,
  });

  final bool paused;

  final ActorData? pausedBy;
  final bool pausedBySelf, stalled, busy, live;

  /// Null hides the play/pause button.
  final VoidCallback? onToggle;

  /// Null hides the volume slider; a null value disables it.
  final ValueListenable<int?>? volume;

  /// The slider sets this device's own level, not the room's.
  final bool localVolume;
  final ValueChanged<int>? onVolume, onVolumeEnd;
  final VoidCallback? onVolumeCancel;

  /// Null hides the skip button; [skipReady] false disables it.
  final VoidCallback? onSkip;
  final bool skipReady;

  bool get hasControls => onToggle != null || onSkip != null || volume != null;

  /// A stall blocks pausing, but never resuming.
  bool get canToggle =>
      onToggle != null && live && !busy && (paused || !stalled);

  bool get canSkip => onSkip != null && live && skipReady;

  String? get status => !paused
      ? null
      : pausedBy == null
      ? 'Paused'
      : pausedBySelf
      ? 'Paused by you'
      : 'Paused by ${pausedBy!.name}';
}

class PollControls {
  const PollControls({
    required this.status,
    this.mine,
    this.onKeep,
    this.onSkip,
  });

  final String status;
  final VoteChoice? mine;
  final VoidCallback? onKeep, onSkip;
}

class PollData {
  const PollData({
    required this.keep,
    required this.skip,
    required this.remaining,
    this.phase = PollPhase.running,
    this.presence = 1,
    this.animate = true,
    this.anchor,
    this.controls,
  });

  /// Voter ids in the order they voted: one wedge each.
  final List<String> keep, skip;

  /// Fraction of the poll's time left, 1 → 0.
  final ValueListenable<double> remaining;
  final PollPhase phase;

  /// How far the pie has grown into the avatar's place, 0 → 1.
  final double presence;
  final bool animate;

  /// Marks where a win's burst should centre.
  final Key? anchor;
  final PollControls? controls;
}

class ActorData {
  const ActorData({required this.name, this.avatar, this.userId});

  final String name;
  final String? userId;

  /// An avatar key (`icon:colour`); null draws the name's initial.
  final String? avatar;
}

enum ToastActionTone { neutral, keep, skip }

class ToastAction {
  const ToastAction(
    this.label,
    this.onPressed, {
    this.tone = ToastActionTone.neutral,
  });

  final String label;
  final VoidCallback onPressed;
  final ToastActionTone tone;
}

class ToastData {
  ToastData(
    String message, {
    this.kind = ToastKind.info,
    this.detail,
    this.actor,
    this.actions = const [],
    this.tag,
    this.widgetKey,
  }) : runs = [TextRun(message)],
       position = 0,
       count = 0;

  const ToastData.rich(
    this.runs, {
    this.kind = ToastKind.info,
    this.detail,
    this.actor,
    this.actions = const [],
    this.tag,
    this.widgetKey,
    this.position = 0,
    this.count = 0,
  });

  final List<TextRun> runs;
  final ToastKind kind;
  final String? detail;
  final ActorData? actor;
  final List<ToastAction> actions;

  /// A newer toast with the same tag replaces this one.
  final String? tag;
  final Key? widgetKey;

  /// "[position] of [count]" while more than one toast is queued; 0 hides it.
  final int position, count;

  String get message => plainText(runs);

  ToastData withCounter(int position, int count) => ToastData.rich(
    runs,
    kind: kind,
    detail: detail,
    actor: actor,
    actions: actions,
    tag: tag,
    widgetKey: widgetKey,
    position: position,
    count: count,
  );

  ToastData withKey(Key? key) => key == null
      ? this
      : ToastData.rich(
          runs,
          kind: kind,
          detail: detail,
          actor: actor,
          actions: actions,
          tag: tag,
          widgetKey: key,
          position: position,
          count: count,
        );
}

class TabBarData {
  const TabBarData({
    required this.tabs,
    required this.selected,
    required this.onSelect,
  });

  final List<(IconData, String)> tabs;
  final int selected;
  final ValueChanged<int> onSelect;
}

class BalloonData {
  const BalloonData({required this.text, required this.author});

  final String text, author;
}

class AvatarData {
  const AvatarData({
    required this.icon,
    required this.colour,
    required this.initial,
    required this.size,
    this.image,
  });

  final IconData? icon;
  final Color colour;
  final String initial;
  final double size;

  final ImageProvider? image;
}

class ChartRowData {
  const ChartRowData({
    required this.rank,
    required this.title,
    this.subtitle = '',
    this.leading,
    this.sourceBadge,
    this.onTap,
    this.onMore,
    this.numeralKey,
    this.weeping = false,
  });

  final int rank;
  final String title, subtitle;

  /// An avatar framed by [Skin.avatarFrame], or a track's [Skin.trackArt].
  final Widget? leading;
  final Widget? sourceBadge;
  final VoidCallback? onTap;
  final VoidCallback? onMore;

  /// Put on the rank numeral, so effects can find it.
  final Key? numeralKey;

  /// A still tear on the numeral, for when effects are off.
  final bool weeping;
}

class MemberRowData {
  const MemberRowData({
    required this.avatar,
    required this.name,
    required this.online,
    this.role = '',
    this.self = false,
    this.detail = '',
    this.banLine,
    this.onTap,
    this.onMore,
  });

  /// The member's avatar, already framed by [Skin.avatarFrame].
  final Widget avatar;
  final String name;
  final bool online;

  final String role;
  final bool self;

  final String detail;

  final String? banLine;
  final VoidCallback? onTap;

  /// Long press or secondary click.
  final VoidCallback? onMore;
}

class StatusData {
  const StatusData({required this.glyph, this.label, this.actor});

  final StatusGlyph glyph;
  final String? label;
  final ActorData? actor;
}

/// The room status strip: connection, ban or quota.
class QuotaData {
  const QuotaData({
    required this.line,
    this.actionLabel,
    this.onAction,
    this.floating = false,
  });

  final StripLine line;
  final bool floating;
  final String? actionLabel;
  final VoidCallback? onAction;
}

class QuotaBadgeData {
  const QuotaBadgeData({required this.label, this.tone = StripTone.normal});

  final String label;
  final StripTone tone;
}

class HeroData {
  const HeroData({
    required this.entry,
    this.elapsedMs,
    this.durationMs = 0,
    this.progress,
    this.poll,
    this.voteFailed = false,
    this.part = TilePart.full,
  });

  final QueueEntry? entry;
  final TilePart part;
  final int? elapsedMs;
  final int durationMs;
  final ValueListenable<double>? progress;
  final PollData? poll;
  final bool voteFailed;
}

class DockData {
  const DockData({required this.request, this.transport});

  /// Null shows the request action alone.
  final TransportData? transport;

  final Widget request;
}

class ActionData {
  const ActionData({
    required this.icon,
    required this.label,
    required this.onPressed,
    this.key,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onPressed;
  final Key? key;
}

enum LibraryRowKind {
  artist,
  album,
  loose,
  track,
  loading,
  failed,
  header,
  more,
}

class LibraryRowData {
  const LibraryRowData({
    required this.kind,
    required this.title,
    this.subtitle = '',
    this.depth = 0,
    this.expanded = false,
    this.track,
    this.queued,
    this.isNew = false,
    this.banned,
    this.onTap,
    this.requestable = false,
    this.onRequest,
    this.requestHint,
    this.sourceBadge,
    this.menu = false,
    this.othersRating = false,
    this.tags = const [],
    this.selected,
    this.cover,
  });

  final LibraryRowKind kind;
  final String title, subtitle;
  final int depth;
  final bool expanded;
  final Track? track;

  /// "Playing" or "Requested", when the track is in the room's queue.
  final String? queued;
  final bool isNew;

  /// "Banned", or when the ban ends.
  final String? banned;
  final VoidCallback? onTap;

  /// Whether the row shows a Request button; [onRequest] null shows it disabled with [requestHint].
  final bool requestable;
  final VoidCallback? onRequest;
  final String? requestHint;

  final Widget? sourceBadge;

  /// The row has a menu, so the end keeps room for its hover button.
  final bool menu;

  /// The track's stars are another listener's, not the viewer's.
  final bool othersRating;

  /// The track's library tags, shown on the subtitle line.
  final List<String> tags;

  /// Whether a selecting listing has the row ticked; null when the listing is not selecting.
  final bool? selected;

  /// An artist's or album's artwork, [coverSize] square.
  final Widget? cover;

  static const coverSize = 32.0;

  int get stars => track != null && track!.hasRating() ? track!.rating : 0;
}

abstract class Skin {
  const Skin();

  String get id;
  String get name;
  TokenSchema get schema;
  TokenPatch get highContrast;
  MotionProfile get motion;
  Set<FxSlot> get supportedFx;

  /// Whether weather and one-shot cues play on the Flame layers.
  bool get flameFx => false;

  FxPalette fxPalette(ThemeTokens t) => FxPalette(
    ink: t.color(Tk.onSurface),
    accent: t.color(Tk.accent),
    accentAlt: t.color(Tk.balloon),
    keep: voteColour(t, keep: true),
    danger: t.color(Tk.danger),
    balloon: t.color(Tk.balloon),
  );
  Set<String> get shaders => const {};
  Set<String> get assets => const {};

  /// The colour combinations a theme must keep readable; checked on the token values, not the live art.
  List<ContrastPair> get contrastPairs => const [];

  ThemeData material(ThemeTokens t);

  /// Flow height of a queue tile, before text scaling.
  double tileExtent(TileRole role) => switch (role) {
    TileRole.history => 40,
    TileRole.playing => 120,
    TileRole.queued => 58,
  };

  double get roomQueuedExtent => 68;

  /// Transparent space above the playing tile's surface. While the tile is
  /// pinned, the list is clipped by this much so nothing scrolls through it.
  double get pinnedTopInset => 0;

  /// Height of a library row, before text scaling.
  double get libraryRowExtent => 52;

  double get chartRowExtent => 58;

  Color voteColour(ThemeTokens t, {required bool keep}) =>
      t.color(keep ? Tk.accent : Tk.danger);

  double get pollControlsExtent => 40;

  /// Extra height a queued tile needs for a poll without controls.
  double get spectatorPollExtent => 0;

  Widget background(BuildContext context, ThemeTokens t);
  Widget queueTile(BuildContext context, QueueTileData d);
  Widget playingTile(BuildContext context, PlayingData d);
  Widget pollPie(BuildContext context, PollData d, {double size = 56});
  Widget pollBurst(BuildContext context, Color colour, {VoidCallback? onDone});
  Widget toast(BuildContext context, ToastData d);
  Widget tabBar(BuildContext context, TabBarData d);
  Widget balloon(BuildContext context, BalloonData d);
  Widget avatarFrame(BuildContext context, AvatarData d);

  Widget trackArt(BuildContext context, Track track, double size) =>
      avatarFrame(
        context,
        AvatarData(
          icon: Icons.music_note,
          colour: context.tokens.color(Tk.avatar('blue')),
          initial: '',
          size: size,
          image: track.artUrl.isEmpty
              ? null
              : ResizeImage.resizeIfNeeded(
                  (size * 3).round(),
                  null,
                  artImage(track.artUrl),
                ),
        ),
      );
  Widget chartRow(BuildContext context, ChartRowData d);
  Widget memberRow(BuildContext context, MemberRowData d);
  Widget libraryRow(BuildContext context, LibraryRowData d);
  Widget statusOverlay(BuildContext context, StatusData d);
  Widget quotaStrip(BuildContext context, QuotaData d);
  Widget quotaBadge(BuildContext context, QuotaBadgeData d);
  Widget displayHero(BuildContext context, HeroData d);
  Widget primaryAction(BuildContext context, ActionData d);

  Widget litIcon(BuildContext context, Widget child);

  Widget dock(BuildContext context, DockData d);
  Widget fx(BuildContext context, FxSlot slot, {required bool animate});

  void verify() {
    schema.requireAll(coreTokenSpecs);
    for (final key in paletteKeys) {
      if (!highContrast.values.containsKey(key)) {
        throw ArgumentError('$id high contrast must set $key');
      }
    }
    for (final key in highContrast.values.keys) {
      final error = schema.specs[key]?.check(highContrast.values[key]);
      if (schema.specs[key] == null || error != null) {
        throw ArgumentError('$id high-contrast $key: ${error ?? 'unknown'}');
      }
    }
    final labels = <String>{};
    for (final p in contrastPairs) {
      if (!labels.add(p.label)) {
        throw ArgumentError('$id has two contrast pairs named ${p.label}');
      }
      for (final key in p.keys) {
        if (schema.specs[key]?.type != TokenType.color) {
          throw ArgumentError('$id contrast ${p.label}: $key is not a colour');
        }
      }
    }
    for (final tokens in [
      schema.defaults,
      schema.defaults.apply(highContrast),
    ]) {
      for (final r in checkContrast(contrastPairs, tokens)) {
        if (!r.passes) throw ArgumentError('$id defaults: $r');
      }
    }
  }
}
