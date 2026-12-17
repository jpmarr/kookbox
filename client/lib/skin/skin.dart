import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../motion/choreographed_queue.dart';
import '../domain/poll.dart';

export '../domain/poll.dart' show PollPhase;
import '../motion/motion_profile.dart';
import '../protocol/protocol.dart';
import '../theme/core_tokens.dart';
import '../theme/tokens.dart';

enum FxSlot { snow, sparkle, glow }

enum ToastKind { info, error }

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
  });

  final QueueEntry entry;
  final TileRole role;
  final double flash;
  final int? position;
  final bool large;

  /// When it is due, or how it ended.
  final String? detail;
  final bool skipping;
  final PollData? poll;
  final bool voteFailed;
}

class PlayingData {
  const PlayingData({
    required this.entry,
    this.large = false,
    this.compact = false,
    this.elapsedMs,
    this.progress,
    this.poll,
    this.voteFailed = false,
  });

  final QueueEntry? entry;
  final bool large;
  final PollData? poll;
  final bool voteFailed;

  final bool compact;
  final int? elapsedMs;
  final ValueListenable<double>? progress;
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

class ToastData {
  const ToastData(this.message, {this.kind = ToastKind.info});

  final String message;
  final ToastKind kind;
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
  });

  final IconData? icon;
  final Color colour;
  final String initial;
  final double size;
}

class ChartRowData {
  const ChartRowData({
    required this.rank,
    required this.title,
    required this.subtitle,
    this.delta = 0,
  });

  final int rank;
  final String title, subtitle;

  /// Places moved since the last chart; positive is up.
  final int delta;
}

class StatusData {
  const StatusData(this.text, {this.actionLabel, this.onAction});

  final String text;
  final String? actionLabel;
  final VoidCallback? onAction;
}

class QuotaData {
  const QuotaData({required this.used, required this.limit, this.resetsIn});

  final int used, limit;
  final Duration? resetsIn;
}

class HeroData {
  const HeroData({
    required this.entry,
    this.elapsedMs,
    this.durationMs = 0,
    this.progress,
  });

  final QueueEntry? entry;
  final int? elapsedMs;
  final int durationMs;
  final ValueListenable<double>? progress;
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

abstract class Skin {
  const Skin();

  String get id;
  String get name;
  TokenSchema get schema;
  TokenPatch get highContrast;
  MotionProfile get motion;
  Set<FxSlot> get supportedFx;
  Set<String> get shaders => const {};
  Set<String> get assets => const {};

  ThemeData material(ThemeTokens t);

  /// Flow height of a queue tile, before text scaling.
  double tileExtent(TileRole role) => switch (role) {
    TileRole.history => 40,
    TileRole.playing => 120,
    TileRole.queued => 58,
  };

  Color voteColour(ThemeTokens t, {required bool keep}) =>
      t.color(keep ? Tk.accent : Tk.danger);

  double get pollControlsExtent => 40;

  Widget background(BuildContext context, ThemeTokens t);
  Widget queueTile(BuildContext context, QueueTileData d);
  Widget playingTile(BuildContext context, PlayingData d);
  Widget pollPie(BuildContext context, PollData d, {double size = 56});
  Widget pollBurst(BuildContext context, Color colour, {VoidCallback? onDone});
  Widget toast(BuildContext context, ToastData d);
  Widget tabBar(BuildContext context, TabBarData d);
  Widget balloon(BuildContext context, BalloonData d);
  Widget avatarFrame(BuildContext context, AvatarData d);
  Widget chartRow(BuildContext context, ChartRowData d);
  Widget statusOverlay(BuildContext context, StatusData d);
  Widget quotaStrip(BuildContext context, QuotaData d);
  Widget displayHero(BuildContext context, HeroData d);
  Widget primaryAction(BuildContext context, ActionData d);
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
  }
}
