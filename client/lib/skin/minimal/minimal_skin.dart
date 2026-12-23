import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../../domain/notices.dart';
import '../../domain/room_strip.dart';
import '../../motion/choreographed_queue.dart';
import '../../motion/content_morph.dart';
import '../../motion/motion_profile.dart';
import '../../protocol/protocol.dart';
import '../../theme/contrast.dart';
import '../../theme/core_tokens.dart';
import '../../theme/tokens.dart';
import '../../ui/avatar.dart';
import '../../ui/source_badge.dart';
import '../../ui/track_info.dart';
import '../common.dart';
import '../skin.dart';
import '../skin_scope.dart';
import '../star_rater.dart';
import '../transport_parts.dart';

const _rule = 'rule.width';
const _tabular = [FontFeature.tabularFigures()];
const _compactTransportWidth = 250.0;

class MinimalSkin extends Skin {
  const MinimalSkin();

  static const skinId = 'minimal';

  static final _schema = TokenSchema(
    [...coreTokenSpecs, const TokenSpec.number(_rule, min: .5, max: 4)],
    {
      Tk.brightness: 'light',
      Tk.background: const Color(0xFFF6F4EF),
      Tk.backgroundAlt: const Color(0xFFF6F4EF),
      Tk.surface: const Color(0xFFFFFFFF),
      Tk.surfaceAlt: const Color(0xFFECE9E1),
      Tk.onSurface: const Color(0xFF151515),
      Tk.muted: const Color(0xFF5E5E5E),
      Tk.outline: const Color(0xFF151515),
      Tk.accent: const Color(0xFFC8231C),
      Tk.onAccent: const Color(0xFFFFFFFF),
      Tk.danger: const Color(0xFFB3141B),
      Tk.balloon: const Color(0xFF151515),
      Tk.onBalloon: const Color(0xFF151515),
      Tk.radiusTile: 0.0,
      Tk.radiusPanel: 0.0,
      Tk.spaceUnit: 6.0,
      Tk.elevation: 0.0,
      Tk.artAccent: false,
      Tk.avatar('red'): const Color(0xFFD7261E),
      Tk.avatar('orange'): const Color(0xFFE2711D),
      Tk.avatar('amber'): const Color(0xFFE8B10E),
      Tk.avatar('green'): const Color(0xFF2E7D32),
      Tk.avatar('teal'): const Color(0xFF00796B),
      Tk.avatar('blue'): const Color(0xFF1F4FB8),
      Tk.avatar('indigo'): const Color(0xFF34306E),
      Tk.avatar('pink'): const Color(0xFFC2185B),
      _rule: 1.0,
      ...soundDefaults,
    },
  );

  static final _highContrast = TokenPatch({
    Tk.brightness: 'light',
    Tk.background: const Color(0xFFFFFFFF),
    Tk.backgroundAlt: const Color(0xFFFFFFFF),
    Tk.surface: const Color(0xFFFFFFFF),
    Tk.surfaceAlt: const Color(0xFFEEEEEE),
    Tk.onSurface: const Color(0xFF000000),
    Tk.muted: const Color(0xFF000000),
    Tk.outline: const Color(0xFF000000),
    Tk.accent: const Color(0xFFA00000),
    Tk.onAccent: const Color(0xFFFFFFFF),
    Tk.danger: const Color(0xFFA00000),
    Tk.balloon: const Color(0xFF000000),
    Tk.onBalloon: const Color(0xFF000000),
    _rule: 2.0,
  });

  @override
  String get id => skinId;

  @override
  String get name => 'Minimal';

  @override
  TokenSchema get schema => _schema;

  @override
  TokenPatch get highContrast => _highContrast;

  @override
  List<ContrastPair> get contrastPairs => const [
    ContrastPair(
      'Text on surfaces',
      fg: ContrastLayer(Tk.onSurface),
      base: Tk.surface,
    ),
    ContrastPair(
      'Text on the background',
      fg: ContrastLayer(Tk.onSurface),
      base: Tk.background,
    ),
    ContrastPair(
      'Secondary text',
      fg: ContrastLayer(Tk.muted),
      base: Tk.surface,
    ),
    ContrastPair(
      'Secondary text on the background',
      fg: ContrastLayer(Tk.muted),
      base: Tk.background,
    ),
    ContrastPair(
      'Dedications',
      fg: ContrastLayer(Tk.onBalloon),
      base: Tk.background,
    ),
    ContrastPair('Buttons', fg: ContrastLayer(Tk.onAccent), base: Tk.accent),
    ContrastPair(
      'Accent highlights',
      fg: ContrastLayer(Tk.accent),
      base: Tk.background,
    ),
    ContrastPair(
      'Accent on surfaces',
      fg: ContrastLayer(Tk.accent),
      base: Tk.surface,
    ),
    ContrastPair(
      'Accent on raised surfaces',
      fg: ContrastLayer(Tk.accent),
      base: Tk.surfaceAlt,
    ),
    ContrastPair(
      'Accent on admin panels',
      fg: ContrastLayer(Tk.accent),
      layers: [ContrastLayer(Tk.onSurface, .06)],
      base: Tk.background,
    ),
    ContrastPair(
      'Skip votes',
      fg: ContrastLayer(Tk.danger),
      base: Tk.surface,
      min: uiContrast,
    ),
  ];

  @override
  MotionProfile get motion => MotionProfile.minimal;

  @override
  Set<FxSlot> get supportedFx => const {};

  @override
  ThemeData material(ThemeTokens t) => materialFromTokens(
    t,
    text: (base) => base.copyWith(
      displayMedium: base.displayMedium?.copyWith(
        fontWeight: FontWeight.w300,
        letterSpacing: -1,
      ),
      headlineSmall: base.headlineSmall?.copyWith(fontWeight: FontWeight.w300),
      titleLarge: base.titleLarge?.copyWith(fontWeight: FontWeight.w600),
    ),
  );

  BorderSide _side(ThemeTokens t, {bool strong = false}) => BorderSide(
    color: strong ? t.color(Tk.onSurface) : t.color(Tk.surfaceAlt),
    width: t.number(_rule),
  );

  TextStyle _label(ThemeTokens t) => TextStyle(
    color: t.color(Tk.muted),
    fontSize: 11,
    letterSpacing: 1.5,
    fontFeatures: _tabular,
  );

  @override
  Widget background(BuildContext context, ThemeTokens t) =>
      ColoredBox(color: t.color(Tk.background));

  @override
  Widget queueTile(BuildContext context, QueueTileData d) {
    final t = context.tokens;
    final u = t.number(Tk.spaceUnit);
    final text = Theme.of(context).textTheme;
    final e = d.entry;
    final dim = d.role == TileRole.history ? .5 : 1.0;
    final surface = d.part.surface;
    final decoration = BoxDecoration(
      color: d.flash > 0 && surface
          ? t.color(Tk.accent).withValues(alpha: .12 * d.flash)
          : null,
      border: Border(
        bottom: surface
            ? _side(t)
            : _side(t).copyWith(color: const Color(0x00000000)),
      ),
    );
    if (d.part == TilePart.surface) {
      return Container(
        margin: EdgeInsets.symmetric(horizontal: u * 3),
        decoration: decoration,
        child: const SizedBox.expand(),
      );
    }
    return Container(
      margin: EdgeInsets.symmetric(horizontal: u * 3),
      padding: EdgeInsets.symmetric(vertical: d.large ? u * 2 : u * 1.5),
      decoration: decoration,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: [
          SizedBox(
            width: u * 6,
            child: Opacity(
              opacity: dim,
              child: Text(
                d.position?.toString().padLeft(2, '0') ??
                    (d.role == TileRole.history ? '—' : ''),
                style: _label(t).copyWith(fontSize: d.large ? 16 : 12),
              ),
            ),
          ),
          Expanded(
            child: Opacity(
              opacity: dim,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  MorphTag(
                    slot: MorphSlot.title,
                    alpha: dim,
                    child: Text(
                      e.track.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: (d.large ? text.headlineSmall : text.bodyLarge)
                          ?.copyWith(
                            color: d.role == TileRole.history
                                ? t.color(Tk.muted)
                                : t.color(Tk.onSurface),
                            decoration: d.skipping
                                ? TextDecoration.lineThrough
                                : null,
                          ),
                    ),
                  ),
                  Row(
                    children: [
                      ..._entryBadges(
                        e,
                        d.roomy && d.role == TileRole.queued ? u * 4 : u * 3,
                        recipient: d.role != TileRole.history && !d.roomy,
                      ),
                      Expanded(
                        child: LayoutBuilder(
                          builder: (context, box) => Row(
                            children: [
                              Flexible(
                                child: Text(
                                  [
                                        describeTrack(e.track),
                                        requester(e),
                                        if (e.dedication.isNotEmpty &&
                                            d.role != TileRole.history &&
                                            !d.roomy)
                                          recipientName(e) == null
                                              ? 'dedicated'
                                              : 'for ${recipientName(e)}',
                                        if (e.locked) 'locked',
                                        if (d.voteFailed) 'vote failed',
                                      ]
                                      .where((s) => s.isNotEmpty)
                                      .join(' / ')
                                      .toUpperCase(),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: _label(t),
                                ),
                              ),
                              if (d.detail case final detail?)
                                ConstrainedBox(
                                  constraints: BoxConstraints(
                                    maxWidth: box.maxWidth,
                                  ),
                                  child: Text(
                                    ' / ${detail.toUpperCase()}',
                                    key: const Key('tile-detail'),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: _label(t),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (d.roomy &&
                      d.role == TileRole.queued &&
                      e.dedication.isNotEmpty)
                    _comment(e, u),
                  if (d.poll case final poll? when d.role != TileRole.history)
                    _pollRow(context, poll),
                ],
              ),
            ),
          ),
          SourceBadge(e.track),
          const SizedBox(width: 48),
        ],
      ),
    );
  }

  Widget _comment(QueueEntry e, double u) => Padding(
    key: const Key('tile-comment'),
    padding: EdgeInsets.only(top: u / 2),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Flexible(
          child: Text(
            recipientName(e) == null
                ? '“${e.dedication}”'
                : '“${e.dedication}” — for ${recipientName(e)}',
            style: const TextStyle(fontStyle: FontStyle.italic),
          ),
        ),
        if (recipientBadge(e, u * 4) case final to?) ...[
          SizedBox(width: u),
          to,
        ],
      ],
    ),
  );

  List<Widget> _entryBadges(
    QueueEntry e,
    double size, {
    bool recipient = true,
  }) {
    if (e.requestedByUserId.isEmpty) return const [];
    final to = recipient && e.dedication.isNotEmpty
        ? recipientBadge(e, size * .75)
        : null;
    return [
      Tooltip(message: requester(e), child: requesterBadge(e, size)),
      if (to != null)
        Tooltip(
          key: const Key('minimal-recipient'),
          message: 'Dedicated to ${to.name}',
          child: Padding(
            padding: EdgeInsets.only(left: size / 6),
            child: to,
          ),
        ),
      SizedBox(width: size / 3),
    ];
  }

  @override
  double get spectatorPollExtent => 28;

  @override
  double tileExtent(TileRole role) => switch (role) {
    TileRole.history => 56,
    TileRole.playing => 140,
    TileRole.queued => 60,
  };

  @override
  Widget playingTile(BuildContext context, PlayingData d) {
    final t = context.tokens;
    final u = t.number(Tk.spaceUnit);
    final text = Theme.of(context).textTheme;
    final e = d.entry;
    final part = d.part;
    final rule = BoxDecoration(
      border: Border(
        left: BorderSide(
          color: part.surface ? t.color(Tk.accent) : const Color(0x00000000),
          width: u / 1.5,
        ),
      ),
    );
    final backing = d.pinned && part.surface
        ? BoxDecoration(color: t.color(Tk.background).withValues(alpha: 1))
        : const BoxDecoration();
    if (part == TilePart.surface) {
      return DecoratedBox(
        decoration: backing,
        child: Container(
          margin: EdgeInsets.fromLTRB(u * 3, u * 3, u * 3, u),
          decoration: rule,
          child: const SizedBox.expand(),
        ),
      );
    }
    final c = d.collapse.clamp(0.0, 1.0);
    Widget content(Widget w) => partOf(part.content, w);
    Widget extras(Widget w) => partOf(part.extras, w);
    return DecoratedBox(
      decoration: backing,
      child: Container(
        key: e == null || part != TilePart.full
            ? null
            : const Key('now-playing'),
        margin: EdgeInsets.fromLTRB(u * 3, u * 3, u * 3, u),
        padding: EdgeInsets.only(left: u * 2),
        decoration: rule,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            content(
              Row(
                children: [
                  folded(c, Text('NOW PLAYING', style: _label(t))),
                  if (e != null) SourceBadge(e.track),
                ],
              ),
            ),
            content(
              MorphTag(
                slot: MorphSlot.title,
                child: Text(
                  e?.track.title ?? 'Nothing playing',
                  style: d.large
                      ? text.displayMedium
                      : TextStyle.lerp(text.headlineSmall, text.titleMedium, c),
                ),
              ),
            ),
            if (e != null) ...[
              content(
                Row(
                  children: [
                    if (e.requestedByUserId.isNotEmpty) ...[
                      requesterBadge(e, u * 4),
                      SizedBox(width: u),
                    ],
                    Flexible(
                      child: Text(
                        [
                          describeTrack(e.track),
                          requester(e),
                        ].where((s) => s.isNotEmpty).join(' / '),
                        style: TextStyle(color: t.color(Tk.muted)),
                      ),
                    ),
                  ],
                ),
              ),
              if (e.dedication.isNotEmpty)
                folded(
                  c,
                  content(
                    Row(
                      children: [
                        if (recipientBadge(e, u * 4) case final to?) ...[
                          to,
                          SizedBox(width: u),
                        ],
                        Flexible(
                          child: Text(
                            recipientName(e) == null
                                ? '“${e.dedication}”'
                                : '“${e.dedication}” — for ${recipientName(e)}',
                            maxLines: d.large ? 3 : null,
                            overflow: d.large ? TextOverflow.ellipsis : null,
                            style: const TextStyle(fontStyle: FontStyle.italic),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              if (d.poll case final poll?) content(_pollRow(context, poll)),
              if (d.voteFailed) content(Text('VOTE FAILED', style: _label(t))),
              if (d.progress case final progress? when d.elapsedMs != null)
                extras(
                  Padding(
                    padding: EdgeInsets.only(top: u, right: u * 2),
                    child: ValueListenableBuilder<double>(
                      valueListenable: progress,
                      builder: (context, v, _) => Stack(
                        clipBehavior: Clip.none,
                        children: [
                          LinearProgressIndicator(
                            key: const Key('track-progress'),
                            value: v.clamp(0.0, 1.0),
                            minHeight: u / 2,
                            color: d.transport?.paused ?? false
                                ? t.color(Tk.muted)
                                : t.color(Tk.accent),
                            backgroundColor: t.color(Tk.surfaceAlt),
                          ),
                          if (d.transport case final pause? when pause.paused)
                            Positioned.fill(
                              child: PausedHandle(
                                value: v,
                                transport: pause,
                                knobSize: u * 2.5,
                                avatarSize: u * 2.5,
                                knob: ColoredBox(
                                  color: t.color(Tk.onSurface),
                                  child: Icon(
                                    Icons.pause,
                                    size: u * 2,
                                    color: t.color(Tk.surface),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
            if ((e, d.rating) case (_?, final rating?))
              folded(
                c,
                extras(
                  Padding(
                    padding: EdgeInsets.only(top: u),
                    child: StarRater(
                      value: rating,
                      onRate: d.onRate,
                      colour: t.color(Tk.onSurface),
                      emptyColour: t.color(Tk.muted),
                    ),
                  ),
                ),
              ),
            if (d.transport?.status case final status?
                when e == null || d.progress == null || d.elapsedMs == null)
              folded(
                c,
                extras(
                  Row(
                    children: [
                      if (d.transport?.pausedBy case final by?) ...[
                        actorBadge(by, u * 3),
                        SizedBox(width: u),
                      ],
                      Flexible(
                        child: Text(
                          status.toUpperCase(),
                          key: const Key('paused-by'),
                          style: _label(t)
                              .copyWith(color: t.color(Tk.onSurface)),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _transportBar(
    BuildContext context,
    TransportData d, {
    bool compact = false,
  }) {
    final t = context.tokens;
    final ink = t.color(Tk.onSurface);
    final volume = d.volume;
    return SizedBox(
      key: const Key('transport-bar'),
      height: 44,
      child: Row(
        children: [
          if (d.onToggle != null)
            TransportToggle(
              d: d,
              child: Container(
                width: 44,
                height: 36,
                decoration: BoxDecoration(
                  color: d.paused ? ink : t.color(Tk.surface),
                  border: Border.all(color: ink, width: 2),
                ),
                child: Icon(
                  d.paused ? Icons.play_arrow : Icons.pause,
                  size: 20,
                  color: d.paused ? t.color(Tk.surface) : ink,
                ),
              ),
            ),
          if (d.onToggle != null && d.onSkip != null) const SizedBox(width: 8),
          if (d.onSkip != null)
            TransportSkip(
              d: d,
              child: Container(
                width: 44,
                height: 36,
                decoration: BoxDecoration(
                  color: t.color(Tk.surface),
                  border: Border.all(color: ink, width: 2),
                ),
                child: Icon(Icons.skip_next, size: 20, color: ink),
              ),
            ),
          if ((d.onToggle != null || d.onSkip != null) && volume != null)
            const SizedBox(width: 12),
          if (volume != null)
            Expanded(
              child: ValueListenableBuilder<int?>(
                valueListenable: volume,
                builder: (context, v, _) => Row(
                  children: [
                    if (!compact || d.localVolume) ...[
                      Icon(
                        volumeIcon(v, local: d.localVolume),
                        size: 16,
                        color: t.color(Tk.muted),
                      ),
                      const SizedBox(width: 8),
                    ],
                    Expanded(
                      child: VolumeSlider(
                        d: d,
                        value: v,
                        theme: SliderTheme.of(context).copyWith(
                          trackHeight: 2,
                          trackShape: const RectangularSliderTrackShape(),
                          activeTrackColor: ink,
                          inactiveTrackColor: t
                              .color(Tk.outline)
                              .withValues(alpha: .25),
                          disabledActiveTrackColor: t.color(Tk.muted),
                          disabledInactiveTrackColor: t.color(Tk.surfaceAlt),
                          overlayShape: SliderComponentShape.noOverlay,
                          thumbShape: PaintedKnob(
                            const Size(4, 16),
                            (canvas, r, on) => canvas.drawRect(
                              r,
                              Paint()
                                ..color = on
                                    ? t.color(Tk.accent)
                                    : t.color(Tk.muted),
                            ),
                          ),
                        ),
                      ),
                    ),
                    if (!compact)
                      SizedBox(
                        width: 30,
                        child: Text(
                          v == null ? '–' : '$v',
                          key: const Key('volume-value'),
                          textAlign: TextAlign.right,
                          style: _label(t).copyWith(color: ink),
                        ),
                      ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  @override
  Widget pollPie(BuildContext context, PollData d, {double size = 56}) {
    final t = context.tokens;
    return Semantics(
      label: 'Skip vote: ${d.skip.length} to skip, ${d.keep.length} to keep',
      child: Opacity(
        opacity: d.presence.clamp(0.0, 1.0),
        child: SizedBox.square(
          dimension: size,
          child: CustomPaint(
            painter: _FlatPie(
              d.keep.length,
              d.skip.length,
              d.remaining,
              keep: t.color(Tk.onSurface),
              skip: t.color(Tk.danger),
              track: t.color(Tk.surfaceAlt),
              timer: t.color(Tk.accent),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget pollBurst(BuildContext context, Color colour, {VoidCallback? onDone}) {
    WidgetsBinding.instance.addPostFrameCallback((_) => onDone?.call());
    return const SizedBox.shrink();
  }

  Widget _pollRow(BuildContext context, PollData poll) {
    final t = context.tokens;
    final c = poll.controls;
    final pie = KeyedSubtree(
      key: poll.anchor,
      child: pollPie(context, poll, size: 24),
    );
    final gap = SizedBox(width: t.number(Tk.spaceUnit));
    if (c == null) return Row(children: [pie, gap]);
    final voting = c.mine == null;
    final keep = voting ? c.onKeep : null;
    final skip = voting ? c.onSkip : null;
    return LayoutBuilder(
      builder: (context, box) {
        final room = box.maxWidth - 24 - gap.width!;
        final statusMin = MediaQuery.textScalerOf(context).scale(56);
        final compact =
            (keep != null || skip != null) &&
            room - _voteButtonsWidth(context) < statusMin;
        final choice = c.mine == VoteChoice.VOTE_CHOICE_KEEP ? 'KEEP' : 'SKIP';
        final mine = c.mine == null
            ? null
            : room - textWidth(context, 'VOTED $choice', _label(t)) < statusMin
            ? choice
            : 'VOTED $choice';
        Widget vote(String key, String label, IconData icon, VoidCallback on) =>
            compact
            ? IconButton(
                key: Key(key),
                onPressed: on,
                tooltip: label,
                visualDensity: VisualDensity.compact,
                icon: Icon(icon, size: 20),
              )
            : TextButton(key: Key(key), onPressed: on, child: Text(label));
        return Row(
          children: [
            pie,
            gap,
            Expanded(
              child: Text(
                c.status.toUpperCase(),
                key: const Key('poll-status'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: _label(t),
              ),
            ),
            if (mine != null)
              Text(mine, key: const Key('poll-mine'), style: _label(t)),
            if (keep != null)
              vote('vote-keep', 'Keep', Icons.thumb_up_outlined, keep),
            if (skip != null) vote('vote-skip', 'Skip', Icons.skip_next, skip),
          ],
        );
      },
    );
  }

  double _voteButtonsWidth(BuildContext context) {
    final style = Theme.of(context).textTheme.labelLarge ?? const TextStyle();
    return [
      'Keep',
      'Skip',
    ].fold(0.0, (w, l) => w + math.max(64, textWidth(context, l, style) + 24));
  }

  @override
  Widget toast(BuildContext context, ToastData d) {
    final t = context.tokens;
    final u = t.number(Tk.spaceUnit);
    final ink = t.color(Tk.onSurface);
    final sub = [
      ?d.detail,
      if (d.count > 1) '${d.position} of ${d.count}',
    ].join(' / ');
    final actor = d.actor;
    return Container(
      padding: EdgeInsets.all(u * 2),
      decoration: BoxDecoration(
        color: t.color(Tk.surface),
        border: Border.fromBorderSide(
          _side(t, strong: true).copyWith(
            color: d.kind == ToastKind.error ? t.color(Tk.danger) : ink,
          ),
        ),
      ),
      child: Row(
        children: [
          if (actor != null) ...[
            actorBadge(actor, u * 4),
            SizedBox(width: u * 1.5),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text.rich(
                  runsSpan(
                    d.runs,
                    TextStyle(color: ink),
                    const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
                if (sub.isNotEmpty) Text(sub.toUpperCase(), style: _label(t)),
              ],
            ),
          ),
          for (final a in d.actions)
            TextButton(
              key: Key('toast-action-${a.label}'),
              onPressed: a.onPressed,
              style: TextButton.styleFrom(
                foregroundColor: a.tone == ToastActionTone.skip
                    ? t.color(Tk.danger)
                    : ink,
              ),
              child: Text(a.label.toUpperCase()),
            ),
        ],
      ),
    );
  }

  @override
  Widget tabBar(BuildContext context, TabBarData d) {
    final t = context.tokens;
    final u = t.number(Tk.spaceUnit);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: t.color(Tk.surface),
        border: Border(bottom: _side(t)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (i, (_, label)) in d.tabs.indexed)
            InkWell(
              onTap: () => d.onSelect(i),
              child: Container(
                padding: EdgeInsets.symmetric(
                  horizontal: u * 2,
                  vertical: u * 1.5,
                ),
                decoration: BoxDecoration(
                  border: i == d.selected
                      ? Border(
                          bottom: BorderSide(
                            color: t.color(Tk.accent),
                            width: t.number(_rule) * 3,
                          ),
                        )
                      : null,
                ),
                child: Text(
                  label.toUpperCase(),
                  style: _label(t).copyWith(
                    color: i == d.selected
                        ? t.color(Tk.onSurface)
                        : t.color(Tk.muted),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  @override
  Widget balloon(BuildContext context, BalloonData d) {
    final t = context.tokens;
    final u = t.number(Tk.spaceUnit);
    return Container(
      padding: EdgeInsets.only(left: u * 2),
      decoration: BoxDecoration(border: Border(left: _side(t, strong: true))),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '“${d.text}”',
            style: TextStyle(
              color: t.color(Tk.onBalloon),
              fontSize: 18,
              fontStyle: FontStyle.italic,
            ),
          ),
          Text('— ${d.author.toUpperCase()}', style: _label(t)),
        ],
      ),
    );
  }

  @override
  Widget avatarFrame(BuildContext context, AvatarData d) {
    final t = context.tokens;
    return Container(
      width: d.size,
      height: d.size,
      decoration: BoxDecoration(
        color: t.color(Tk.surface),
        border: Border.fromBorderSide(
          BorderSide(color: d.colour, width: d.size / 12),
        ),
      ),
      alignment: Alignment.center,
      child: framedPicture(
        d,
        circle: false,
        d.icon == null
            ? Text(
                d.initial,
                style: TextStyle(
                  fontSize: d.size * .45,
                  color: t.color(Tk.onSurface),
                  fontWeight: FontWeight.w300,
                ),
              )
            : Icon(d.icon, size: d.size * .5, color: d.colour),
      ),
    );
  }

  @override
  Widget memberRow(BuildContext context, MemberRowData d) {
    final t = context.tokens;
    final u = t.number(Tk.spaceUnit);
    final detail = d.banLine ?? d.detail;
    return InkWell(
      onTap: d.onTap,
      onLongPress: d.onMore,
      onSecondaryTap: d.onMore,
      child: Container(
        padding: EdgeInsets.symmetric(horizontal: u * 2, vertical: u),
        decoration: BoxDecoration(border: Border(bottom: _side(t))),
        child: Opacity(
          opacity: d.online ? 1 : .5,
          child: Row(
            children: [
              d.avatar,
              SizedBox(width: u * 1.5),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      [d.name, if (d.self) '(you)'].join(' '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (detail.isNotEmpty)
                      Text(
                        detail,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: _label(t).copyWith(
                          color: d.banLine != null ? t.color(Tk.danger) : null,
                        ),
                      ),
                  ],
                ),
              ),
              if (d.role.isNotEmpty)
                Text(d.role.toUpperCase(), style: _label(t)),
            ],
          ),
        ),
      ),
    );
  }

  @override
  double get libraryRowExtent => 48;

  @override
  Widget libraryRow(BuildContext context, LibraryRowData d) {
    final t = context.tokens;
    final u = t.number(Tk.spaceUnit);
    final indent = u * 3 + u * 4 * d.depth;
    final text = Theme.of(context).textTheme;
    switch (d.kind) {
      case LibraryRowKind.header:
        return Padding(
          padding: EdgeInsets.fromLTRB(indent, u * 3, u * 3, 0),
          child: Row(
            children: [
              Text(
                d.title.toUpperCase(),
                style: _label(t).copyWith(color: t.color(Tk.onSurface)),
              ),
              if (d.subtitle.isNotEmpty) ...[
                SizedBox(width: u * 2),
                Flexible(
                  child: Text(
                    d.subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: _label(t),
                  ),
                ),
              ],
            ],
          ),
        );
      case LibraryRowKind.loading || LibraryRowKind.failed:
        return InkWell(
          onTap: d.onTap,
          child: Padding(
            padding: EdgeInsets.only(left: indent),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                d.title.toUpperCase(),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: _label(t),
              ),
            ),
          ),
        );
      case LibraryRowKind.more:
        return InkWell(
          onTap: d.onTap,
          child: Padding(
            padding: EdgeInsets.only(left: indent),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                d.title,
                style: text.labelLarge?.copyWith(
                  color: d.onTap == null
                      ? t.color(Tk.muted)
                      : t.color(Tk.accent),
                ),
              ),
            ),
          ),
        );
      case LibraryRowKind.artist ||
          LibraryRowKind.album ||
          LibraryRowKind.loose ||
          LibraryRowKind.track:
        final marks = [
          if (d.isNew) 'new',
          ?d.queued?.toLowerCase(),
          ?d.banned?.toLowerCase(),
        ].join(' / ');
        return LayoutBuilder(
          builder: (context, c) {
            final compact = c.maxWidth < 480;
            final request = compact
                ? IconButton.filled(
                    onPressed: d.onRequest,
                    tooltip: 'Request',
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.playlist_add),
                  )
                : FilledButton(
                    onPressed: d.onRequest,
                    child: const Text('Request'),
                  );
            return InkWell(
              onTap: d.onTap,
              child: Container(
                padding: EdgeInsets.fromLTRB(
                  compact ? u * 2 + u * 2 * d.depth : indent,
                  0,
                  compact ? u : u * 3,
                  0,
                ),
                decoration: BoxDecoration(border: Border(bottom: _side(t))),
                child: Row(
                  children: [
                    if (d.selected case final selected?)
                      Padding(
                        padding: EdgeInsets.only(right: u * 2),
                        child: Icon(
                          selected
                              ? Icons.check_box
                              : Icons.check_box_outline_blank,
                          key: const Key('row-select'),
                          size: 20,
                          color: t.color(selected ? Tk.onSurface : Tk.muted),
                        ),
                      )
                    else if (d.kind != LibraryRowKind.track)
                      Icon(
                        d.expanded ? Icons.expand_more : Icons.chevron_right,
                        size: 18,
                        color: t.color(Tk.muted),
                      ),
                    if (d.cover case final cover?)
                      Padding(
                        padding: EdgeInsets.symmetric(horizontal: u * 2),
                        child: cover,
                      ),
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            d.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: text.bodyLarge?.copyWith(
                              color: d.banned != null
                                  ? t.color(Tk.danger)
                                  : t.color(Tk.onSurface),
                            ),
                          ),
                          if (d.subtitle.isNotEmpty ||
                              marks.isNotEmpty ||
                              d.tags.isNotEmpty)
                            Text(
                              [
                                d.subtitle.toUpperCase(),
                                marks.toUpperCase(),
                                d.tags.map((tag) => '#$tag').join(' '),
                              ].where((s) => s.isNotEmpty).join(' / '),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: _label(t),
                            ),
                        ],
                      ),
                    ),
                    if (d.stars > 0)
                      StarRater(
                        key: const Key('row-stars'),
                        value: d.stars,
                        size: 12,
                        label: d.othersRating ? 'Their rating' : 'Your rating',
                        colour: d.othersRating
                            ? t.color(Tk.accent)
                            : t.color(Tk.onSurface),
                        emptyColour: t.color(Tk.muted),
                      ),
                    ?d.sourceBadge,
                    if (d.requestable)
                      d.requestHint == null
                          ? request
                          : Tooltip(message: d.requestHint, child: request),
                    if (d.menu && !compact) const SizedBox(width: 48),
                  ],
                ),
              ),
            );
          },
        );
    }
  }

  @override
  double get chartRowExtent => 52;

  @override
  Widget chartRow(BuildContext context, ChartRowData d) {
    final t = context.tokens;
    final u = t.number(Tk.spaceUnit);
    return InkWell(
      onTap: d.onTap,
      onLongPress: d.onMore,
      onSecondaryTap: d.onMore,
      child: Container(
        constraints: BoxConstraints(minHeight: chartRowExtent),
        padding: EdgeInsets.symmetric(horizontal: u * 2),
        decoration: BoxDecoration(border: Border(bottom: _side(t))),
        child: Row(
          children: [
            SizedBox(
              width: u * 6,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Text(
                    d.rank.toString().padLeft(2, '0'),
                    key: d.numeralKey,
                    style: const TextStyle(
                      fontSize: 22,
                      fontFeatures: _tabular,
                    ),
                  ),
                  if (d.weeping)
                    const Positioned(
                      right: 0,
                      bottom: 0,
                      child: Icon(
                        Icons.water_drop_outlined,
                        key: Key('chart-tear'),
                        size: 12,
                      ),
                    ),
                ],
              ),
            ),
            if (d.leading case final l?) ...[l, SizedBox(width: u * 2)],
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(d.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                  if (d.subtitle.isNotEmpty)
                    Text(
                      d.subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: _label(t),
                    ),
                ],
              ),
            ),
            ?d.sourceBadge,
            if (d.onTap != null) const Icon(Icons.chevron_right, size: 18),
          ],
        ),
      ),
    );
  }

  @override
  Widget statusOverlay(BuildContext context, StatusData d) {
    final t = context.tokens;
    final u = t.number(Tk.spaceUnit);
    final actor = d.actor;
    return Container(
      color: t.color(Tk.onSurface),
      padding: EdgeInsets.all(u * 2),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            statusGlyphIcon(d.glyph),
            color: t.color(Tk.background),
            size: u * 5,
          ),
          if (d.label != null) ...[
            SizedBox(width: u),
            Text(
              d.label!.toUpperCase(),
              style: _label(t).copyWith(color: t.color(Tk.background)),
            ),
          ],
          if (actor != null) ...[
            SizedBox(width: u * 1.5),
            actorBadge(actor, u * 4),
          ],
        ],
      ),
    );
  }

  @override
  Widget quotaStrip(BuildContext context, QuotaData d) {
    final t = context.tokens;
    final u = t.number(Tk.spaceUnit);
    final colour = switch (d.line.tone) {
      StripTone.danger => t.color(Tk.danger),
      _ => t.color(Tk.onSurface),
    };
    final text = Text.rich(
      runsSpan(
        [
          for (final r in d.line.runs)
            TextRun(r.text.toUpperCase(), strong: r.strong),
        ],
        _label(t).copyWith(color: colour),
        const TextStyle(fontWeight: FontWeight.w800),
      ),
    );
    return Container(
      padding: EdgeInsets.symmetric(horizontal: u * 2, vertical: u * .5),
      decoration: d.floating
          ? BoxDecoration(
              color: t.color(Tk.surface),
              border: Border.fromBorderSide(_side(t)),
            )
          : BoxDecoration(border: Border(bottom: _side(t))),
      child: Row(
        mainAxisSize: d.floating ? MainAxisSize.min : MainAxisSize.max,
        children: [
          if (d.floating) Flexible(child: text) else Expanded(child: text),
          if (d.actionLabel != null)
            TextButton(onPressed: d.onAction, child: Text(d.actionLabel!)),
        ],
      ),
    );
  }

  @override
  Widget quotaBadge(BuildContext context, QuotaBadgeData d) {
    final t = context.tokens;
    final colour = d.tone == StripTone.normal
        ? t.color(Tk.onSurface)
        : t.color(Tk.danger);
    return Container(
      constraints: const BoxConstraints(minWidth: 20),
      height: 20,
      padding: const EdgeInsets.symmetric(horizontal: 4),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: t.color(Tk.background),
        border: Border.all(color: colour, width: 1.5),
      ),
      child: Text(
        d.label,
        style: _label(t).copyWith(
          color: colour,
          letterSpacing: 0,
          fontWeight: FontWeight.w800,
          height: 1,
        ),
      ),
    );
  }

  @override
  Widget displayHero(BuildContext context, HeroData d) {
    final t = context.tokens;
    final u = t.number(Tk.spaceUnit);
    final surface = d.part == TilePart.surface;
    final tile = playingTile(
      context,
      PlayingData(
        entry: d.entry,
        large: true,
        poll: d.poll,
        voteFailed: d.voteFailed,
        part: d.part,
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (surface) Expanded(child: tile) else tile,
        if (d.elapsedMs != null && d.durationMs > 0)
          partOf(
            d.part.extras,
            Padding(
              padding: EdgeInsets.fromLTRB(u * 3, u, u * 3, u * 2),
              child: HeroProgress(
                data: d,
                bar: (v) => LinearProgressIndicator(
                  key: const Key('track-progress'),
                  value: v,
                  minHeight: t.number(_rule) * 2,
                  color: t.color(Tk.accent),
                  backgroundColor: t.color(Tk.surfaceAlt),
                ),
              ),
            ),
          ),
      ],
    );
  }

  @override
  Widget dock(BuildContext context, DockData d) {
    final request = d.request;
    final transport = d.transport;
    if (transport == null || !transport.hasControls) {
      return Align(
        alignment: Alignment.centerRight,
        heightFactor: 1,
        child: request,
      );
    }
    final t = context.tokens;
    final u = t.number(Tk.spaceUnit);
    return Container(
      key: const Key('dock'),
      padding: EdgeInsets.fromLTRB(u * 3, u, u, u),
      decoration: BoxDecoration(
        color: t.color(Tk.surface),
        border: Border.fromBorderSide(_side(t, strong: true)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: .38),
            blurRadius: 24,
            spreadRadius: 2,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Row(
        children: [
          Expanded(
            child: LayoutBuilder(
              builder: (context, c) => _transportBar(
                context,
                transport,
                compact:
                    transport.onSkip != null &&
                    c.maxWidth < _compactTransportWidth,
              ),
            ),
          ),
          SizedBox(width: u * 3),
          request,
        ],
      ),
    );
  }

  @override
  Widget primaryAction(BuildContext context, ActionData d) =>
      FloatingActionButton(
        key: d.key,
        tooltip: d.label,
        onPressed: d.onPressed,
        elevation: 0,
        child: Icon(d.icon),
      );

  @override
  Widget litIcon(BuildContext context, Widget child) =>
      ColoredBox(color: context.tokens.color(Tk.accent), child: child);

  @override
  Widget fx(BuildContext context, FxSlot slot, {required bool animate}) =>
      const SizedBox.shrink();
}

class _FlatPie extends CustomPainter {
  _FlatPie(
    this.keepVotes,
    this.skipVotes,
    this.remaining, {
    required this.keep,
    required this.skip,
    required this.track,
    required this.timer,
  }) : super(repaint: remaining);

  final int keepVotes, skipVotes;
  final ValueListenable<double> remaining;
  final Color keep, skip, track, timer;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.shortestSide / 2;
    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = r * .3;
    final arc = Rect.fromCircle(center: c, radius: r * .85);
    canvas.drawCircle(c, r * .85, ring..color = track);
    final total = keepVotes + skipVotes;
    if (total > 0) {
      final k = 2 * math.pi * keepVotes / total;
      canvas.drawArc(arc, -math.pi / 2, k, false, ring..color = keep);
      canvas.drawArc(
        arc,
        -math.pi / 2 + k,
        2 * math.pi - k,
        false,
        ring..color = skip,
      );
    }
    canvas.drawArc(
      Rect.fromCircle(center: c, radius: r * .5),
      -math.pi / 2,
      2 * math.pi * remaining.value.clamp(0.0, 1.0),
      true,
      Paint()..color = timer,
    );
  }

  @override
  bool shouldRepaint(_FlatPie old) =>
      old.keepVotes != keepVotes ||
      old.skipVotes != skipVotes ||
      old.remaining != remaining ||
      old.keep != keep ||
      old.skip != skip;
}
