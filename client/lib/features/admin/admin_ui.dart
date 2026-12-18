import 'package:material_ui/material_ui.dart';

import '../../skin/skin_scope.dart';
import '../../theme/core_tokens.dart';

const adminGood = Color(0xFF3DDC84); // style-guard: no core success token

class AdminPanel extends StatelessWidget {
  const AdminPanel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.fromLTRB(14, 14, 14, 10),
    this.highlight,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color? highlight;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final ink = t.color(Tk.onSurface);
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: ink.withValues(alpha: .06),
        borderRadius: BorderRadius.circular(t.number(Tk.radiusPanel)),
        border: Border.all(
          color: highlight ?? ink.withValues(alpha: .1),
          width: highlight == null ? 1 : 1.5,
        ),
      ),
      child: child,
    );
  }
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key, this.trailing});

  final String text;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final ink = context.tokens.color(Tk.onSurface);
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
      child: Row(
        children: [
          Expanded(
            child: Text(
              text.toUpperCase(),
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w800,
                letterSpacing: 1.6,
                color: ink.withValues(alpha: .55),
              ),
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

enum ChipTone { neutral, good, bad }

class StatusChip extends StatelessWidget {
  const StatusChip(this.label, {super.key, this.tone = ChipTone.neutral});

  final String label;
  final ChipTone tone;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final ink = t.color(Tk.onSurface);
    final c = switch (tone) {
      ChipTone.neutral => ink,
      ChipTone.good => adminGood,
      ChipTone.bad => t.color(Tk.danger),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: c.withValues(alpha: tone == ChipTone.neutral ? .08 : .14),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: c.withValues(alpha: .45)),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          color: tone == ChipTone.neutral
              ? ink.withValues(alpha: .85)
              : Color.lerp(c, ink, .35),
        ),
      ),
    );
  }
}

final _soundLabels = {
  Tk.sound(SoundSlot.request): 'Request added',
  Tk.sound(SoundSlot.pollStart): 'Poll starts',
  Tk.sound(SoundSlot.pollEnd): 'Poll ends',
  Tk.sound(SoundSlot.track): 'Track changes',
  Tk.sound(SoundSlot.event): 'Event starts',
  Tk.soundVolume: 'Cue volume',
};

String tokenLabel(String key) {
  if (key == Tk.artAccent) return 'Accent from album art';
  if (_soundLabels[key] case final label?) return label;
  final last = key.split('.').last;
  final words = last
      .replaceAllMapped(RegExp(r'([a-z])([A-Z0-9])'), (m) => '${m[1]} ${m[2]}')
      .toLowerCase();
  return words[0].toUpperCase() + words.substring(1);
}
