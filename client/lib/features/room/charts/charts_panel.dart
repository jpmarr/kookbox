import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../domain/library_location.dart';
import '../../../fx/fx_cue.dart';
import '../../../fx/fx_host.dart';
import '../../../motion/motion_scope.dart';
import '../../../net/room_connection.dart';
import '../../../protocol/protocol.dart';
import '../../../skin/skin.dart';
import '../../../skin/skin_scope.dart';
import '../../../state/api.dart';
import '../../../theme/core_tokens.dart';
import '../../../ui/avatar.dart';
import '../../../ui/source_badge.dart';
import '../queue_menu.dart';
import 'chart_list.dart';

const requestersChart = 'track-requesters';
const userRequestsChart = 'user-requests';
const narkyChart = 'narky';

const _criers = 3;
const _sobGap = Duration(milliseconds: 450);

ChartPlace requestersOf(TrackRef t) =>
    ChartPlace(requestersChart, of: t.id, source: t.source);

ChartPlace requestsOf(String userId) =>
    ChartPlace(userRequestsChart, of: userId);

GetChart chartQuery(ChartPlace p) => GetChart(
  chartId: p.id,
  parentId: p.source.isEmpty && p.of.isNotEmpty ? p.of : null,
  parentTrack: p.source.isEmpty ? null : TrackRef(source: p.source, id: p.of),
);

String chartError(Object e) => switch (e) {
  CommandError(:final error) when error.detail == 'unknown chart parent' =>
    'Nobody has requested this here yet.',
  CommandError(:final error) when error.detail.isNotEmpty => error.detail,
  CommandError() => "The chart couldn't be loaded.",
  _ => 'Lost the connection to the room.',
};

class ChartsPanel extends ConsumerStatefulWidget {
  const ChartsPanel({
    super.key,
    required this.roomId,
    required this.send,
    required this.location,
    required this.onNavigate,
    required this.onHistory,
    required this.onFind,
    this.live = true,
    this.active = true,
    this.canRequest = false,
    this.padding = EdgeInsets.zero,
  });

  final String roomId;
  final Future<Result> Function(Command) send;
  final LibraryLocation location;
  final void Function(LibraryLocation, {bool replace}) onNavigate;
  final void Function(int delta) onHistory;
  final ValueChanged<String> onFind;
  final bool live, active, canRequest;
  final EdgeInsets padding;

  @override
  ConsumerState<ChartsPanel> createState() => _ChartsPanelState();
}

class _ChartsPanelState extends ConsumerState<ChartsPanel> {
  List<ChartInfo>? _charts;
  (ChartPlace, GetChartResult)? _shown;
  ChartPlace? _loading;
  String? _error;
  var _listing = false;
  var _gen = 0;
  final _numerals = [for (var i = 0; i < _criers; i++) GlobalKey()];
  final _timers = <Timer>{};

  ChartPlace? get _place => widget.location.chart;

  @override
  void initState() {
    super.initState();
    if (widget.active && widget.live) _start();
  }

  @override
  void didUpdateWidget(ChartsPanel old) {
    super.didUpdateWidget(old);
    final moved = _place != old.location.chart;
    if (moved || !widget.active) _cancelSobs();
    if (moved) {
      _gen++;
      _loading = null;
      _error = null;
    }
    if (!widget.active || !widget.live) return;
    if (_charts == null) {
      unawaited(_start());
    } else if (moved || _shown?.$1 != _place) {
      _open();
    } else if (!old.active || !old.live) {
      _fetch(_place);
    }
  }

  @override
  void dispose() {
    _cancelSobs();
    super.dispose();
  }

  void _cancelSobs() {
    for (final t in _timers) {
      t.cancel();
    }
    _timers.clear();
  }

  Future<void> _start() async {
    if (_charts != null || _listing) return;
    _listing = true;
    _open();
    try {
      final res = await widget.send(Command(listCharts: ListCharts()));
      if (!mounted) return;
      setState(() => _charts = res.listCharts.charts);
      _open();
    } catch (e) {
      if (mounted && _place == null) setState(() => _error = chartError(e));
    } finally {
      _listing = false;
    }
  }

  void _open() {
    final place = _place;
    if (place == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final first = _topLevel.firstOrNull;
        if (!mounted || !widget.active || _place != null || first == null) {
          return;
        }
        widget.onNavigate(
          widget.location.copyWith(chart: ChartPlace(first.id)),
          replace: true,
        );
      });
      return;
    }
    if (_shown?.$1 != place && _loading != place) _fetch(place);
  }

  Future<void> _fetch(ChartPlace? place) async {
    if (place == null) return;
    final gen = ++_gen;
    setState(() {
      _loading = place;
      _error = null;
    });
    try {
      final res = await widget.send(Command(getChart: chartQuery(place)));
      if (!mounted || gen != _gen) return;
      setState(() {
        _shown = (place, res.getChart);
        _loading = null;
      });
    } catch (e) {
      if (!mounted || gen != _gen) return;
      setState(() {
        _loading = null;
        _error = chartError(e);
      });
    }
  }

  Iterable<ChartInfo> get _topLevel => (_charts ?? const <ChartInfo>[]).where(
    (c) => c.parent == ChartEntity.CHART_ENTITY_UNSPECIFIED,
  );

  void _go(ChartPlace place) =>
      widget.onNavigate(widget.location.copyWith(charts: true, chart: place));

  void _cry() {
    _cancelSobs();
    if (!widget.active || _shown?.$1.id != narkyChart) return;
    for (final (i, key) in _numerals.indexed) {
      late final Timer timer;
      timer = Timer(_sobGap * i, () {
        _timers.remove(timer);
        final ctx = key.currentContext;
        final still = mounted && widget.active && _shown?.$1 == _place;
        final bus = ctx == null || !still ? null : FxScope.busOf(context);
        final box = ctx?.findRenderObject();
        if (bus == null || box is! RenderBox || !box.attached) return;
        final rect = Rect.fromPoints(
          box.localToGlobal(Offset.zero),
          box.localToGlobal(box.size.bottomRight(Offset.zero)),
        );
        bus.emit(Tears(rect, scale: FxPoint.of(ctx)?.scale ?? 1));
      });
      _timers.add(timer);
    }
  }

  Future<void> _trackMenu(ChartEntry e, BuildContext row) async {
    final box = row.findRenderObject() as RenderBox?;
    final overlay = Overlay.of(context).context.findRenderObject() as RenderBox;
    final at = box == null
        ? Offset.zero
        : box.localToGlobal(box.size.center(Offset.zero));
    final pick = await showMenu<String>(
      context: context,
      position: RelativeRect.fromRect(
        at & Size.zero,
        Offset.zero & overlay.size,
      ),
      items: [
        const PopupMenuItem(
          key: Key('chart-menu-find'),
          value: 'find',
          child: ListTile(
            leading: Icon(Icons.manage_search),
            title: Text('Find in Library'),
          ),
        ),
        if (widget.canRequest && e.hasTrack())
          const PopupMenuItem(
            key: Key('chart-menu-request'),
            value: 'request',
            child: ListTile(
              leading: Icon(Icons.playlist_add),
              title: Text('Request'),
            ),
          ),
      ],
    );
    if (!mounted) return;
    switch (pick) {
      case 'find':
        final artist = e.detail.split(' — ').first;
        widget.onFind([artist, e.name].where((s) => s.isNotEmpty).join(' '));
      case 'request':
        await _request(e);
    }
  }

  Future<void> _request(ChartEntry e) async {
    final messenger = ScaffoldMessenger.of(context);
    ToastData toast;
    try {
      await widget.send(Command(request: Request(track: e.track)));
      toast = ToastData('Requested ${e.name}');
    } on CommandError catch (err) {
      final detail = err.error.detail.isEmpty ? '$err' : err.error.detail;
      toast = ToastData(
        'Could not request ${e.name}: $detail',
        kind: ToastKind.error,
      );
    } catch (_) {
      toast = ToastData(
        'Lost the connection; check the queue before requesting ${e.name} again',
        kind: ToastKind.error,
      );
    }
    toastVia(messenger, toast);
  }

  final _names = <String, String>{};

  AvatarBadge _userBadge(
    String id,
    String name,
    String avatar,
    Map<String, RoomMember> who,
    double size,
  ) => AvatarBadge(
    userId: id,
    avatar: who.containsKey(id) ? who[id]!.avatar : avatar,
    name: name,
    size: size,
  );

  Widget? _titleBadge(
    ChartPlace place,
    GetChartResult res,
    Map<String, RoomMember> who,
  ) {
    if (res.chart.parent != ChartEntity.CHART_ENTITY_USER || place.of.isEmpty) {
      return null;
    }
    final name = who[place.of]?.name ?? _names[place.of] ?? '';
    return _userBadge(place.of, name, res.parentAvatar, who, 26);
  }

  Widget _leading(ChartInfo chart, ChartEntry e, Map<String, RoomMember> who) {
    if (chart.entity == ChartEntity.CHART_ENTITY_USER) {
      _names[e.id] = e.name;
      return _userBadge(e.id, e.name, e.avatar, who, 36);
    }
    if (e.hasTrackInfo()) {
      return context.skin.trackArt(context, e.trackInfo, 36);
    }
    final t = context.tokens;
    return context.skin.avatarFrame(
      context,
      AvatarData(
        icon: Icons.music_note,
        colour: t.color(Tk.avatar('blue')),
        initial: '',
        size: 36,
      ),
    );
  }

  Widget _row(
    BuildContext context,
    ChartInfo chart,
    ChartEntry e,
    int i,
    Map<String, RoomMember> who,
    bool fx,
  ) {
    final narky = chart.id == narkyChart;
    final drill = chart.drillTo.firstOrNull;
    final open = drill == null ? null : () => _go(ChartPlace(drill, of: e.id));
    final subtitle = [e.caption, e.detail].where((s) => s.isNotEmpty);
    ChartRowData data(VoidCallback? more) => ChartRowData(
      rank: e.rank,
      title: e.name,
      subtitle: subtitle.join(' · '),
      leading: _leading(chart, e, who),
      sourceBadge: e.hasTrackInfo() ? SourceBadge(e.trackInfo) : null,
      onTap: open,
      onMore: more,
      numeralKey: narky && i < _criers ? _numerals[i] : null,
      weeping: narky && !fx,
    );
    return Builder(
      key: Key('chart-row-$i'),
      builder: (row) {
        if (chart.entity != ChartEntity.CHART_ENTITY_TRACK) {
          return row.skin.chartRow(row, data(null));
        }
        void more() => _trackMenu(e, row);
        return NoBrowserMenu(
          child: CallbackShortcuts(
            bindings: {
              const SingleActivator(LogicalKeyboardKey.contextMenu): more,
              const SingleActivator(LogicalKeyboardKey.f10, shift: true): more,
            },
            child: row.skin.chartRow(row, data(more)),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final shown = _shown;
    final who = ref.watch(roomMembersProvider(widget.roomId)).value ?? const {};
    final fx = FxScope.busOf(context) != null;
    final body = switch ((shown, _error)) {
      (_, final String error) => _Message(
        error,
        onRetry: () => _charts == null ? _start() : _fetch(_place),
      ),
      (null, _) => const Center(child: CircularProgressIndicator()),
      ((_, final res), _) when res.entries.isEmpty => const _Message(
        'Nothing to chart yet. Request something!',
      ),
      ((final place, final res), _) => AnimatedOpacity(
        opacity: _loading != null && _loading != place ? .5 : 1,
        duration: MotionScope.of(context).profile.fade,
        child: ChartList(
          key: const Key('chart-list'),
          chartKey: place,
          itemCount: res.entries.length,
          itemExtent: MediaQuery.textScalerOf(context)
              .scale(context.skin.chartRowExtent),
          padding: widget.padding,
          onEntered: _cry,
          itemBuilder: (context, i) =>
              _row(context, res.chart, res.entries[i], i, who, fx),
        ),
      ),
    };
    return Column(
      children: [
        _Header(
          title: shown?.$2.title ?? '',
          badge: shown == null ? null : _titleBadge(shown.$1, shown.$2, who),
          charts: _topLevel.toList(),
          current: shown?.$1.id,
          onPick: (id) => _go(ChartPlace(id)),
          onHistory: widget.onHistory,
          onRefresh: () => _fetch(_place),
        ),
        Expanded(child: body),
      ],
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({
    required this.title,
    this.badge,
    required this.charts,
    required this.current,
    required this.onPick,
    required this.onHistory,
    required this.onRefresh,
  });

  final String title;
  final Widget? badge;
  final List<ChartInfo> charts;
  final String? current;
  final ValueChanged<String> onPick;
  final void Function(int) onHistory;
  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 6, 8, 4),
      child: Row(
        children: [
          IconButton(
            key: const Key('charts-back'),
            tooltip: 'Back',
            icon: const Icon(Icons.arrow_back),
            onPressed: () => onHistory(-1),
          ),
          IconButton(
            key: const Key('charts-forward'),
            tooltip: 'Forward',
            icon: const Icon(Icons.arrow_forward),
            onPressed: () => onHistory(1),
          ),
          Expanded(
            child: PopupMenuButton<String>(
              key: const Key('chart-picker'),
              tooltip: 'Pick a chart',
              onSelected: onPick,
              itemBuilder: (_) => [
                for (final c in charts)
                  CheckedPopupMenuItem(
                    key: Key('chart-pick-${c.id}'),
                    value: c.id,
                    checked: c.id == current,
                    child: Text(c.name),
                  ),
              ],
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 8,
                ),
                child: Row(
                  children: [
                    if (badge case final b?) ...[b, const SizedBox(width: 8)],
                    Expanded(
                      child: Text(
                        title.isEmpty ? 'Charts' : title,
                        key: const Key('chart-title'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: text.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    const Icon(Icons.arrow_drop_down),
                  ],
                ),
              ),
            ),
          ),
          IconButton(
            key: const Key('charts-refresh'),
            tooltip: 'Refresh',
            icon: const Icon(Icons.refresh),
            onPressed: onRefresh,
          ),
        ],
      ),
    );
  }
}

class _Message extends StatelessWidget {
  const _Message(this.text, {this.onRetry});

  final String text;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(text, textAlign: TextAlign.center),
          if (onRetry case final retry?) ...[
            const SizedBox(height: 12),
            OutlinedButton(
              key: const Key('charts-retry'),
              onPressed: retry,
              child: const Text('Retry'),
            ),
          ],
        ],
      ),
    ),
  );
}
