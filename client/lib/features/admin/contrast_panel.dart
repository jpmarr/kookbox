import 'package:material_ui/material_ui.dart';

import '../../skin/skin_scope.dart';
import '../../theme/contrast.dart';
import '../../theme/core_tokens.dart';
import 'admin_ui.dart';

class ContrastPanel extends StatelessWidget {
  const ContrastPanel({
    super.key,
    required this.results,
    this.blocking,
    this.shown = 4,
  });

  final List<ContrastResult> results;

  /// Labels of the failures that block saving; null when every failure does.
  final Set<String>? blocking;
  final int shown;

  bool _blocks(ContrastResult r) =>
      !r.passes && (blocking?.contains(r.pair.label) ?? true);

  @override
  Widget build(BuildContext context) {
    final ink = context.tokens.color(Tk.onSurface);
    final failing = results.where((r) => !r.passes).length;
    final blocks = results.where(_blocks).length;
    final ordered = [...results]
      ..sort((a, b) {
        if (a.passes != b.passes) return a.passes ? 1 : -1;
        return (a.ratio / a.pair.min).compareTo(b.ratio / b.pair.min);
      });
    final visible = ordered.take(failing > shown ? failing : shown).toList();
    final rest = ordered.length - visible.length;
    return AdminPanel(
      key: const Key('contrast-panel'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionTitle(
            'Contrast (WCAG)',
            trailing: StatusChip(
              failing == 0
                  ? 'All readable'
                  : blocks == 0
                  ? '$failing already failing'
                  : '$blocks blocking',
              tone: failing == 0
                  ? ChipTone.good
                  : blocks == 0
                  ? ChipTone.neutral
                  : ChipTone.bad,
            ),
          ),
          for (final r in visible) _ResultRow(r, blocks: _blocks(r)),
          if (rest > 0)
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 6, 4, 2),
              child: Text(
                '+ $rest more passing',
                style: TextStyle(
                  fontSize: 12,
                  color: ink.withValues(alpha: .6),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _ResultRow extends StatelessWidget {
  const _ResultRow(this.r, {required this.blocks});

  final ContrastResult r;
  final bool blocks;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final ink = t.color(Tk.onSurface);
    final (fg, bg) = r.pair.painted(r.tokens);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5, horizontal: 4),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 28,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: ink.withValues(alpha: .15)),
            ),
            child: Text(
              'Aa',
              style: TextStyle(color: fg, fontWeight: FontWeight.w800),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              r.pair.label,
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
            ),
          ),
          Text(
            '${formatRatio(r.ratio)} : 1 ${r.passes ? '✓' : '✕'}',
            key: Key('ratio-${r.pair.label}'),
            style: TextStyle(
              fontFamily: 'monospace',
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: r.passes
                  ? adminGood
                  : blocks
                  ? Color.lerp(t.color(Tk.danger), ink, .3)
                  : ink.withValues(alpha: .7),
            ),
          ),
        ],
      ),
    );
  }
}
