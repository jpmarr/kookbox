import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../protocol/protocol.dart';
import '../skin/skin_scope.dart';
import '../state/providers.dart';
import '../theme/core_tokens.dart';

const _spotifyWhite = Color(0xFFFFFFFF); // style-guard: Spotify brand colour
const _spotifyBlack = Color(0xFF000000); // style-guard: Spotify brand colour

const spotifySource = 'spotify';
const localSource = 'local';
const _subsonicPrefix = 'subsonic:';

const spotifyMinSize = 21.0;

String sourceLabel(String source) => switch (source) {
  spotifySource => 'Spotify',
  localSource => 'Local files',
  _ when source.startsWith(_subsonicPrefix) =>
    '${source.substring(_subsonicPrefix.length)} (Subsonic server)',
  _ => source,
};

Color spotifyMarkColour(Color on) {
  final l = on.computeLuminance();
  return 1.05 / (l + .05) > (l + .05) / .05 ? _spotifyWhite : _spotifyBlack;
}

/// Spotify's own icon, unaltered: white or black, whichever contrasts more with [on].
class SpotifyMark extends StatelessWidget {
  const SpotifyMark({super.key, this.size = spotifyMinSize, this.on});

  final double size;

  final Color? on;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size.square(size < spotifyMinSize ? spotifyMinSize : size),
      painter: _SpotifyPainter(
        spotifyMarkColour(on ?? context.tokens.color(Tk.background)),
      ),
    );
  }
}

class _SpotifyPainter extends CustomPainter {
  const _SpotifyPainter(this.colour);

  final Color colour;

  static final _unit = Path()
    ..moveTo(0.51945, 0.01074)
    ..cubicTo(0.24922, 0.00000, 0.02146, 0.21035, 0.01076, 0.48058)
    ..cubicTo(0.00002, 0.75081, 0.21041, 0.97852, 0.48060, 0.98926)
    ..cubicTo(0.75083, 1.00000, 0.97854, 0.78965, 0.98928, 0.51942)
    ..cubicTo(0.99998, 0.24919, 0.78963, 0.02144, 0.51945, 0.01074)
    ..close()
    ..moveTo(0.72612, 0.72807)
    ..cubicTo(0.72004, 0.73881, 0.70818, 0.74418, 0.69663, 0.74257)
    ..cubicTo(0.69309, 0.74208, 0.68956, 0.74091, 0.68625, 0.73904)
    ..cubicTo(0.62153, 0.70220, 0.55100, 0.67821, 0.47662, 0.66774)
    ..cubicTo(0.40223, 0.65727, 0.32781, 0.66089, 0.25544, 0.67848)
    ..cubicTo(0.23973, 0.68229, 0.22393, 0.67266, 0.22013, 0.65695)
    ..cubicTo(0.21632, 0.64125, 0.22594, 0.62545, 0.24165, 0.62164)
    ..cubicTo(0.32123, 0.60231, 0.40304, 0.59833, 0.48476, 0.60983)
    ..cubicTo(0.56648, 0.62133, 0.64400, 0.64769, 0.71520, 0.68819)
    ..cubicTo(0.72921, 0.69620, 0.73413, 0.71402, 0.72617, 0.72807)
    ..close()
    ..moveTo(0.79048, 0.59953)
    ..cubicTo(0.78050, 0.61797, 0.75741, 0.62487, 0.73897, 0.61489)
    ..cubicTo(0.66324, 0.57393, 0.58125, 0.54704, 0.49528, 0.53495)
    ..cubicTo(0.40930, 0.52287, 0.32311, 0.52614, 0.23901, 0.54462)
    ..cubicTo(0.23445, 0.54561, 0.22993, 0.54578, 0.22554, 0.54516)
    ..cubicTo(0.21028, 0.54301, 0.19721, 0.53164, 0.19372, 0.51566)
    ..cubicTo(0.18920, 0.49517, 0.20218, 0.47489, 0.22268, 0.47037)
    ..cubicTo(0.31563, 0.44992, 0.41092, 0.44629, 0.50589, 0.45963)
    ..cubicTo(0.60081, 0.47297, 0.69144, 0.50269, 0.77513, 0.54798)
    ..cubicTo(0.79361, 0.55796, 0.80046, 0.58101, 0.79048, 0.59949)
    ..close()
    ..moveTo(0.86182, 0.45462)
    ..cubicTo(0.85242, 0.47270, 0.83286, 0.48205, 0.81380, 0.47937)
    ..cubicTo(0.80865, 0.47865, 0.80359, 0.47704, 0.79872, 0.47453)
    ..cubicTo(0.71055, 0.42866, 0.61558, 0.39836, 0.51645, 0.38444)
    ..cubicTo(0.41732, 0.37052, 0.31765, 0.37348, 0.22026, 0.39326)
    ..cubicTo(0.19493, 0.39841, 0.17027, 0.38203, 0.16512, 0.35674)
    ..cubicTo(0.15998, 0.33141, 0.17636, 0.30675, 0.20164, 0.30160)
    ..cubicTo(0.30950, 0.27972, 0.41978, 0.27645, 0.52947, 0.29185)
    ..cubicTo(0.63916, 0.30724, 0.74425, 0.34081, 0.84190, 0.39160)
    ..cubicTo(0.86482, 0.40351, 0.87372, 0.43175, 0.86182, 0.45466)
    ..close();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawPath(
      _unit.transform(
        Matrix4.diagonal3Values(size.width, size.height, 1).storage,
      ),
      Paint()..color = colour,
    );
  }

  @override
  bool shouldRepaint(_SpotifyPainter old) => old.colour != colour;
}

class SourceBadge extends ConsumerWidget {
  const SourceBadge(
    this.track, {
    super.key,
    this.colour,
    this.interactive = true,
    this.size = spotifyMinSize,
  });

  final Track track;

  /// For our own sources, defaulting to the muted token; Spotify's mark keeps its own colours.
  final Color? colour;
  final bool interactive;
  final double size;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final source = track.ref.source;
    final label = 'From ${sourceLabel(source)}';
    if (source != spotifySource) {
      return Tooltip(
        message: label,
        child: Semantics(
          label: label,
          child: ExcludeSemantics(
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: size / 4),
              child: Icon(
                key: const Key('source-badge'),
                switch (source) {
                  localSource => Icons.folder,
                  _ when source.startsWith(_subsonicPrefix) => Icons.storage,
                  _ => Icons.music_note,
                },
                size: size,
                color: colour ?? context.tokens.color(Tk.muted),
              ),
            ),
          ),
        ),
      );
    }
    final mark = Padding(
      padding: EdgeInsets.symmetric(horizontal: size / 2),
      child: SpotifyMark(size: size),
    );
    final link = track.link;
    if (!interactive || link.isEmpty) {
      return Tooltip(
        message: label,
        child: Semantics(
          label: label,
          child: ExcludeSemantics(
            child: KeyedSubtree(key: const Key('source-badge'), child: mark),
          ),
        ),
      );
    }
    void open() => ref.read(browserProvider).openExternal(link);
    return Tooltip(
      message: '$label · Open Spotify',
      child: Semantics(
        button: true,
        link: true,
        label: '$label. Open Spotify',
        onTap: open,
        child: ExcludeSemantics(
          child: InkWell(
            key: const Key('source-badge'),
            customBorder: const StadiumBorder(),
            onTap: open,
            child: mark,
          ),
        ),
      ),
    );
  }
}

class SourceOpenLink extends ConsumerWidget {
  const SourceOpenLink._(this.link);

  static SourceOpenLink? of(Track t) =>
      t.ref.source == spotifySource && t.link.isNotEmpty
      ? SourceOpenLink._(t.link)
      : null;

  final String link;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    return TextButton(
      key: const Key('source-link'),
      onPressed: () => ref.read(browserProvider).openExternal(link),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SpotifyMark(
            on: theme.dialogTheme.backgroundColor ?? theme.colorScheme.surface,
          ),
          const SizedBox(width: spotifyMinSize / 2),
          const Text('Open Spotify'),
        ],
      ),
    );
  }
}
