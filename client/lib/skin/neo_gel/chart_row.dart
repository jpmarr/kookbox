import 'package:material_ui/material_ui.dart';

import '../../theme/core_tokens.dart';
import '../skin.dart';
import '../skin_scope.dart';
import 'materials.dart';

const _plate = 70.0;
const _numeral = 62.0;

class NeoGelChartRow extends StatelessWidget {
  const NeoGelChartRow(this.d, {super.key});

  final ChartRowData d;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    const radius = 14.0;
    final r = BorderRadius.circular(radius);
    final caption = figtree(11.5, 650, t.color(Tk.onSurface));
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: r,
          onTap: d.onTap,
          onLongPress: d.onMore,
          onSecondaryTap: d.onMore,
          child: Container(
            constraints: const BoxConstraints(minHeight: 50),
            decoration: BoxDecoration(
              borderRadius: r,
              color: glassWhite(t, .06),
              border: Border.all(color: glassWhite(t, .08)),
            ),
            child: Stack(
              fit: StackFit.passthrough,
              children: [
                Positioned(
                  left: 0,
                  top: 0,
                  bottom: 0,
                  width: _plate,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: const BorderRadius.horizontal(
                        left: Radius.circular(radius - 1),
                      ),
                      gradient: LinearGradient(
                        colors: [glassWhite(t, 0), glassWhite(t, .16)],
                      ),
                      border: Border(
                        right: BorderSide(color: glassWhite(t, .14)),
                      ),
                    ),
                  ),
                ),
                Row(
                  children: [
                    SizedBox(
                      width: _numeral,
                      child: Align(
                        alignment: Alignment.centerRight,
                        child: NeoGelNumeral(
                          d.rank,
                          key: d.numeralKey,
                          weeping: d.weeping,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    ?d.leading,
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            d.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: figtree(14, 700, t.color(Tk.onSurface)),
                          ),
                          if (d.subtitle.isNotEmpty)
                            ShaderMask(
                              blendMode: BlendMode.srcIn,
                              shaderCallback: (b) => LinearGradient(
                                colors: [
                                  t.color(Tk.accent),
                                  t.color(NgTk.accentAlt),
                                ],
                              ).createShader(Offset.zero & b.size),
                              child: Text(
                                d.subtitle,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: caption,
                              ),
                            ),
                        ],
                      ),
                    ),
                    ?d.sourceBadge,
                    if (d.onTap != null)
                      Padding(
                        padding: const EdgeInsets.only(right: 10),
                        child: Icon(
                          Icons.chevron_right,
                          size: 20,
                          color: glassWhite(t, .35),
                        ),
                      )
                    else
                      const SizedBox(width: 12),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class NeoGelNumeral extends StatelessWidget {
  const NeoGelNumeral(this.rank, {super.key, this.weeping = false});

  final int rank;
  final bool weeping;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final ink = t.color(Tk.onSurface);
    final slate = Color.lerp(ink, t.color(Tk.background), .45)!;
    final style = figtree(34, 900, ink, height: 1);
    final text = '$rank';
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Transform(
            transform: Matrix4.skewX(-.2),
            alignment: Alignment.bottomCenter,
            child: Stack(
              children: [
                Text(text, style: style),
                Text(
                  text,
                  style: style.copyWith(
                    color: null,
                    foreground: Paint()
                      ..style = PaintingStyle.stroke
                      ..strokeWidth = 1.5
                      ..color = slate,
                  ),
                ),
              ],
            ),
          ),
          if (weeping)
            Positioned(
              left: -6,
              bottom: -2,
              child: CustomPaint(
                key: const Key('chart-tear'),
                size: const Size(7, 10),
                painter: TearPainter(ink.withValues(alpha: .85)),
              ),
            ),
        ],
      ),
    );
  }
}

class TearPainter extends CustomPainter {
  const TearPainter(this.colour);

  final Color colour;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final r = w / 2;
    final path = Path()
      ..moveTo(r, 0)
      ..cubicTo(r, 0, w, h * .5, w, h - r)
      ..arcToPoint(Offset(0, h - r), radius: Radius.circular(r))
      ..cubicTo(0, h * .5, r, 0, r, 0)
      ..close();
    canvas.drawPath(path, Paint()..color = colour);
  }

  @override
  bool shouldRepaint(TearPainter old) => old.colour != colour;
}
