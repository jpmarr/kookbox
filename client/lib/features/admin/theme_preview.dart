import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../domain/notices.dart';
import '../../domain/room_strip.dart';
import '../../skin/registry.dart';
import '../../skin/skin.dart';
import '../../skin/skin_scope.dart';
import '../../theme/art_palette.dart';
import '../../theme/core_tokens.dart';
import '../../theme/resolver.dart';
import '../room/queue_view.dart';
import 'preview_fixtures.dart';

enum PreviewMode { phone, poll, display }

const phoneSize = Size(390, 800);
const _displaySize = Size(1280, 720);

/// The skin's real slots rendered with [theme], isolated from the app's own theme.
class ThemePreview extends StatelessWidget {
  const ThemePreview({
    super.key,
    required this.skin,
    required this.theme,
    this.mode = PreviewMode.phone,
  });

  final Skin skin;
  final ResolvedTheme theme;
  final PreviewMode mode;

  @override
  Widget build(BuildContext context) {
    final size = mode == PreviewMode.display ? _displaySize : phoneSize;
    final radius = mode == PreviewMode.display ? 18.0 : 44.0;
    return AspectRatio(
      aspectRatio: size.aspectRatio,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(radius / 2),
          boxShadow: const [
            BoxShadow(
              color: Color(0x99000000), // style-guard: device-frame drop shadow
              blurRadius: 30,
              offset: Offset(0, 16),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(radius / 2),
          child: FittedBox(
            child: SizedBox.fromSize(
              size: size,
              child: ProviderScope(
                overrides: [
                  activeSkinProvider.overrideWithValue(skin),
                  resolvedThemeProvider.overrideWithValue(theme),
                  ambientPaletteProvider.overrideWith(
                    (ref) =>
                        ref.watch(resolvedThemeProvider).tokens[Tk.artAccent] ==
                            true
                        ? watchPalette(ref, samplePlaying.track.artUrl)
                        : const [],
                  ),
                ],
                child: SkinScope(
                  child: Material(
                    type: MaterialType.transparency,
                    child: switch (mode) {
                      PreviewMode.phone => const _Phone(),
                      PreviewMode.poll => const _Poll(),
                      PreviewMode.display => const _Display(),
                    },
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

final _still = ValueNotifier<double>(.6);
final _progress = ValueNotifier<double>(.42);

class _Phone extends StatelessWidget {
  const _Phone();

  @override
  Widget build(BuildContext context) {
    final s = context.skin;
    final u = context.tokens.number(Tk.spaceUnit);
    return Padding(
      padding: EdgeInsets.fromLTRB(u * 1.5, u * 5, u * 1.5, u * 2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          NowPlaying(entry: samplePlaying),
          SizedBox(height: u),
          s.quotaStrip(
            context,
            const QuotaData(
              line: StripLine(StripIcon.timer, [
                TextRun('2', strong: true),
                TextRun(' of 3 requests left · another in '),
                TextRun('12:34', strong: true),
              ]),
            ),
          ),
          SizedBox(height: u),
          QueueList(queue: sampleQueue),
          SizedBox(height: u),
          s.toast(context, _voteToast),
          const Spacer(),
          s.tabBar(
            context,
            TabBarData(
              tabs: const [
                (Icons.queue_music, 'Playlist'),
                (Icons.library_music, 'Music'),
                (Icons.people_outline, 'Users'),
              ],
              selected: 0,
              onSelect: (_) {},
            ),
          ),
        ],
      ),
    );
  }
}

final _voteToast = ToastData.rich(
  const [
    TextRun('Sam', strong: true),
    TextRun(' wants to skip '),
    TextRun('Soft Gradient', strong: true),
  ],
  kind: ToastKind.vote,
  actor: const ActorData(name: 'Sam', avatar: 'headphones:teal'),
  detail: 'Keep it or skip it?',
  actions: [
    ToastAction('Keep', () {}, tone: ToastActionTone.keep),
    ToastAction('Skip', () {}, tone: ToastActionTone.skip),
  ],
);

class _Poll extends StatelessWidget {
  const _Poll();

  @override
  Widget build(BuildContext context) {
    final s = context.skin;
    final u = context.tokens.number(Tk.spaceUnit);
    return Padding(
      padding: EdgeInsets.fromLTRB(u * 2, u * 6, u * 2, u * 2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: s.pollPie(
              context,
              PollData(
                keep: const ['a', 'b'],
                skip: const ['c', 'd', 'e'],
                remaining: _still,
                animate: false,
              ),
              size: 180,
            ),
          ),
          SizedBox(height: u * 3),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              for (final (phase, keep, skip) in [
                (PollPhase.kept, const ['a', 'b', 'c'], const ['d']),
                (PollPhase.votedOff, const ['a'], const ['b', 'c']),
              ])
                s.pollPie(
                  context,
                  PollData(
                    keep: keep,
                    skip: skip,
                    remaining: _still,
                    phase: phase,
                    animate: false,
                  ),
                  size: 96,
                ),
            ],
          ),
          SizedBox(height: u * 3),
          s.queueTile(
            context,
            QueueTileData(entry: sampleQueue.first, position: 1),
          ),
          SizedBox(height: u),
          s.toast(context, _voteToast),
          SizedBox(height: u),
          s.balloon(
            context,
            const BalloonData(text: 'for the night shift', author: 'Ana'),
          ),
        ],
      ),
    );
  }
}

class _Display extends StatelessWidget {
  const _Display();

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(32),
    child: context.skin.displayHero(
      context,
      HeroData(
        entry: samplePlaying,
        elapsedMs: 90000,
        durationMs: 214000,
        progress: _progress,
      ),
    ),
  );
}

const previewModeLabels = {
  PreviewMode.phone: 'Phone',
  PreviewMode.poll: 'Poll',
  PreviewMode.display: 'Display',
};
