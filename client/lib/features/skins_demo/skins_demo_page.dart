import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../motion/choreographed_queue.dart';
import '../../motion/frame_clock.dart';
import '../../motion/motion_scope.dart';
import '../../protocol/protocol.dart';
import '../../skin/registry.dart';
import '../../skin/skin.dart';
import '../../skin/skin_scope.dart';
import '../../theme/core_tokens.dart';
import '../../theme/resolver.dart';
import '../../theme/tokens.dart';
import '../../ui/avatar.dart';
import '../room/queue_view.dart';
import '../../motion/fx_level.dart';
import '../../ui/ambient_art.dart';

const roomPresets = <String, String?>{
  'Default': null,
  'Sunset':
      '{"color.accent": "#FF7A45", "color.backgroundAlt": "#6A2147", '
      '"color.balloon": "#FFB38A", "radius.tile": 24}',
  'Invalid':
      '{"color.accent": "orange", "radius.tile": 99, "sparkle": true, '
      '"gel.gloss": 2}',
};

const christmas = EventInput(
  id: 'christmas',
  priority: 10,
  patch: {
    'color.accent': '#E53935',
    'color.backgroundAlt': '#0F4D2A',
    'color.balloon': '#F5F5F5',
  },
  fx: {FxSlot.snow},
);

QueueEntry _sample(
  String id,
  String title,
  String artist, {
  String? by,
  String dedication = '',
  String art = '',
}) => QueueEntry(
  id: id,
  track: Track(
    ref: TrackRef(source: 'local', id: id),
    title: title,
    artist: artist,
    album: 'Demo',
    durationMs: 214000,
    artUrl: art,
  ),
  requestedByUserId: by == null ? null : 'demo:$by',
  requestedByName: by,
  dedication: dedication,
);

const _covers = {
  'Sunset': 'asset:assets/demo/cover-sunset.png',
  'Ocean': 'asset:assets/demo/cover-ocean.png',
  'Citrus': 'asset:assets/demo/cover-citrus.png',
  'No art': '',
};

QueueEntry _playingWith(String art) => _sample(
  'np',
  'Gel Highlights',
  'The Specular Band',
  by: 'Ana',
  dedication: 'for the night shift',
  art: art,
);

final _queue = [
  _sample(
    'q1',
    'Soft Gradient',
    'Noise Floor',
    by: 'Ben',
    art: _covers['Ocean']!,
  ),
  _sample('q2', 'Scanline Lullaby', 'CRT Dreams'),
  _sample(
    'q3',
    'Album Art Accent',
    'Dominant Colour',
    by: 'Cat',
    art: _covers['Citrus']!,
  ),
];

class SkinsDemoPage extends ConsumerStatefulWidget {
  const SkinsDemoPage({super.key});

  @override
  ConsumerState<SkinsDemoPage> createState() => _SkinsDemoPageState();
}

class _SkinsDemoPageState extends ConsumerState<SkinsDemoPage> {
  String _preset = 'Default';
  String _cover = 'Sunset';
  bool _christmas = false, _slow = false;
  int _tab = 0;
  FrameClock? _clock;
  final _progress = ValueNotifier<double>(.42);
  final _pollLeft = ValueNotifier<double>(.65);
  final _keep = ['u:a', 'u:b'];
  final _skip = ['u:c'];
  var _bursts = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _clock = MotionScope.of(context).clock;
  }

  @override
  void dispose() {
    _clock?.timeScale = 1;
    _progress.dispose();
    _pollLeft.dispose();
    super.dispose();
  }

  void _apply() => ref
      .read(localThemeInputProvider.notifier)
      .set(
        ThemeInput(
          roomJson: roomPresets[_preset],
          events: [if (_christmas) christmas],
        ),
      );

  Widget _controls(Map<String, Skin> skins, Skin skin, A11yPrefs a11y) {
    final u = context.tokens.number(Tk.spaceUnit);
    return Wrap(
      spacing: u * 2,
      runSpacing: u,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        SegmentedButton<String>(
          key: const Key('skin-picker'),
          segments: [
            for (final k in skins.values)
              ButtonSegment(value: k.id, label: Text(k.name)),
          ],
          selected: {skin.id},
          onSelectionChanged: (v) =>
              ref.read(skinOverrideProvider.notifier).set(v.single),
        ),
        DropdownButton<String>(
          key: const Key('room-preset'),
          value: _preset,
          items: [
            for (final p in roomPresets.keys)
              DropdownMenuItem(value: p, child: Text('Room: $p')),
          ],
          onChanged: (v) {
            setState(() => _preset = v!);
            _apply();
          },
        ),
        _Toggle(
          label: 'Christmas',
          value: _christmas,
          onChanged: (v) {
            setState(() => _christmas = v);
            _apply();
          },
        ),
        _Toggle(
          label: 'High contrast',
          value: a11y.highContrast,
          onChanged: (v) => ref
              .read(a11yPrefsProvider.notifier)
              .set(A11yPrefs(highContrast: v)),
        ),
        DropdownButton<String>(
          key: const Key('album'),
          value: _cover,
          items: [
            for (final c in _covers.keys)
              DropdownMenuItem(value: c, child: Text('Album: $c')),
          ],
          onChanged: (v) => setState(() => _cover = v!),
        ),
        SegmentedButton<FxLevel?>(
          key: const Key('fx-level'),
          segments: [
            const ButtonSegment(value: null, label: Text('fx auto')),
            for (final l in FxLevel.values)
              ButtonSegment(value: l, label: Text(l.name)),
          ],
          selected: {ref.watch(fxOverrideProvider)},
          onSelectionChanged: (v) =>
              ref.read(fxOverrideProvider.notifier).set(v.single),
        ),
        _Toggle(
          label: 'Slow-mo',
          value: _slow,
          onChanged: (v) {
            setState(() => _slow = v);
            _clock?.timeScale = v ? .2 : 1;
          },
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final skins = ref.watch(skinRegistryProvider);
    final skin = ref.watch(activeSkinProvider);
    final a11y = ref.watch(a11yPrefsProvider);
    final local = ref.watch(localThemeProvider);
    final resolved = ref.watch(resolvedThemeProvider);
    final s = context.skin;
    final u = context.tokens.number(Tk.spaceUnit);

    final controls = _controls(skins, skin, a11y);
    final playing = _playingWith(_covers[_cover]!);

    return AmbientArtSync(
      url: playing.track.artUrl,
      child: Scaffold(
        appBar: AppBar(title: const Text('Skins')),
        body: ListView(
          padding: EdgeInsets.only(bottom: u * 4),
          children: [
            Padding(padding: EdgeInsets.all(u * 2), child: controls),
            if (local.errors.isNotEmpty)
              s.statusOverlay(
                context,
                StatusData('Theme rejected: ${local.errors.join('; ')}'),
              ),
            _Section(
              'Status overlay',
              s.statusOverlay(
                context,
                const StatusData('Reconnecting…', actionLabel: 'Retry'),
              ),
            ),
            _Section('Playing tile', NowPlaying(entry: playing)),
            _Section('Queue tiles', QueueList(queue: _queue)),
            _Section(
              'History tile',
              Opacity(
                opacity: .5,
                child: s.queueTile(
                  context,
                  QueueTileData(entry: _queue.last, role: TileRole.history),
                ),
              ),
            ),
            _Section(
              'Display hero',
              s.displayHero(
                context,
                HeroData(
                  entry: playing,
                  elapsedMs: 90000,
                  durationMs: 214000,
                  progress: _progress,
                ),
              ),
            ),
            _Section(
              'Poll',
              _Padded(
                Wrap(
                  spacing: 16,
                  runSpacing: 12,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    for (final (phase, keep, skip) in [
                      (PollPhase.running, _keep, _skip),
                      (PollPhase.kept, const ['a', 'b', 'c'], const ['d']),
                      (PollPhase.votedOff, const ['a'], const ['b', 'c']),
                    ])
                      s.pollPie(
                        context,
                        PollData(
                          keep: keep,
                          skip: skip,
                          remaining: _pollLeft,
                          phase: phase,
                        ),
                      ),
                    SizedBox(
                      width: 160,
                      child: Slider(
                        value: _pollLeft.value,
                        onChanged: (v) => setState(() => _pollLeft.value = v),
                      ),
                    ),
                    TextButton(
                      key: const Key('demo-vote-keep'),
                      onPressed: () =>
                          setState(() => _keep.add('k${_keep.length}')),
                      child: const Text('+ keep'),
                    ),
                    TextButton(
                      key: const Key('demo-vote-skip'),
                      onPressed: () =>
                          setState(() => _skip.add('s${_skip.length}')),
                      child: const Text('+ skip'),
                    ),
                    TextButton(
                      key: const Key('demo-burst'),
                      onPressed: () => setState(() => _bursts++),
                      child: const Text('Burst'),
                    ),
                    if (_bursts > 0)
                      SizedBox.square(
                        dimension: 140,
                        child: KeyedSubtree(
                          key: ValueKey('burst-$_bursts'),
                          child: s.pollBurst(
                            context,
                            s.voteColour(context.tokens, keep: false),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            _Section(
              'Tab bar',
              _Padded(
                s.tabBar(
                  context,
                  TabBarData(
                    tabs: const [
                      (Icons.queue_music, 'Queue'),
                      (Icons.search, 'Search'),
                      (Icons.bar_chart, 'Charts'),
                    ],
                    selected: _tab,
                    onSelect: (i) => setState(() => _tab = i),
                  ),
                ),
              ),
            ),
            _Section(
              'Request button',
              _Padded(
                Align(
                  alignment: Alignment.centerLeft,
                  child: s.primaryAction(
                    context,
                    ActionData(
                      icon: Icons.add,
                      label: 'Request a track',
                      onPressed: () {},
                    ),
                  ),
                ),
              ),
            ),
            _Section(
              'Balloon',
              _Padded(
                s.balloon(
                  context,
                  const BalloonData(
                    text: 'This one is for everyone still dancing',
                    author: 'Ana',
                  ),
                ),
              ),
            ),
            _Section(
              'Avatars',
              _Padded(
                Wrap(
                  spacing: u * 2,
                  children: const [
                    AvatarBadge(avatar: 'headphones:teal', name: 'Ana'),
                    AvatarBadge(avatar: 'bolt:amber', name: 'Ben', size: 56),
                    AvatarBadge(avatar: null, name: 'cat'),
                  ],
                ),
              ),
            ),
            _Section(
              'Chart rows',
              Column(
                children: [
                  s.chartRow(
                    context,
                    const ChartRowData(
                      rank: 1,
                      title: 'Gel Highlights',
                      subtitle: 'The Specular Band',
                      delta: 2,
                    ),
                  ),
                  s.chartRow(
                    context,
                    const ChartRowData(
                      rank: 2,
                      title: 'Soft Gradient',
                      subtitle: 'Noise Floor',
                      delta: -1,
                    ),
                  ),
                ],
              ),
            ),
            _Section(
              'Quota strip',
              _Padded(
                s.quotaStrip(context, const QuotaData(used: 2, limit: 5)),
              ),
            ),
            _Section(
              'Toast',
              _Padded(
                Wrap(
                  spacing: u * 2,
                  runSpacing: u,
                  children: [
                    s.toast(
                      context,
                      const ToastData('Requested Soft Gradient'),
                    ),
                    TextButton(
                      key: const Key('show-toast'),
                      onPressed: () => showToast(
                        context,
                        const ToastData('Requested Soft Gradient'),
                      ),
                      child: const Text('Show toast'),
                    ),
                  ],
                ),
              ),
            ),
            _Section('Resolved tokens', _TokenList(resolved)),
          ],
        ),
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section(this.title, this.child);

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final u = context.tokens.number(Tk.spaceUnit);
    return Padding(
      padding: EdgeInsets.symmetric(vertical: u),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: EdgeInsets.symmetric(horizontal: u * 2, vertical: u),
            child: Text(title, style: Theme.of(context).textTheme.labelLarge),
          ),
          child,
        ],
      ),
    );
  }
}

class _Padded extends StatelessWidget {
  const _Padded(this.child);

  final Widget child;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.symmetric(
      horizontal: context.tokens.number(Tk.spaceUnit) * 2,
    ),
    child: Align(alignment: Alignment.centerLeft, child: child),
  );
}

class _Toggle extends StatelessWidget {
  const _Toggle({
    required this.label,
    required this.value,
    required this.onChanged,
  });

  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(label),
      Switch(key: Key('toggle-$label'), value: value, onChanged: onChanged),
    ],
  );
}

class _TokenList extends StatelessWidget {
  const _TokenList(this.theme);

  final ResolvedTheme theme;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final u = t.number(Tk.spaceUnit);
    final style = Theme.of(context).textTheme.bodySmall;
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: u * 2),
      child: Wrap(
        spacing: u * 2,
        runSpacing: u / 2,
        children: [
          Text(
            'skin ${theme.skinId} · event ${theme.activeEventId ?? '-'} · '
            'fx ${theme.fx.map((f) => f.name).join(',')}',
            style: style,
          ),
          for (final key in t.keys)
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (t[key] case final Color c)
                  Container(
                    width: u * 2,
                    height: u * 2,
                    margin: EdgeInsets.only(right: u / 2),
                    decoration: BoxDecoration(
                      color: c,
                      border: Border.all(color: t.color(Tk.outline)),
                    ),
                  ),
                Flexible(
                  child: Text(
                    '$key ${switch (t[key]) {
                      final Color c => formatHexColor(c),
                      final double d => d.toStringAsFixed(1),
                      final v => '$v',
                    }}',
                    style: style,
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }
}
