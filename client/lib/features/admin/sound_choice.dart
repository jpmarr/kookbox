import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../fx/sound_cues.dart';
import '../../state/providers.dart';
import '../../theme/core_tokens.dart';

final cuePreviewProvider = Provider.autoDispose((ref) {
  final player = SoundCuePlayer(
    ref.watch(browserProvider),
    id: 'kookbox-cue-preview',
  );
  ref.onDispose(player.dispose);
  return player;
});

class SoundChoice extends ConsumerWidget {
  const SoundChoice({
    super.key,
    required this.tokenKey,
    required this.value,
    required this.choices,
    required this.volume,
    required this.onChanged,
    this.fill = false,
  });

  final String tokenKey, value;
  final List<String> choices;
  final double volume;
  final bool fill;
  final ValueChanged<Object?>? onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final player = ref.watch(cuePreviewProvider);
    return SizedBox(
      width: fill ? double.infinity : 210,
      child: Row(
        children: [
          Expanded(
            child: DropdownButton<String>(
              isExpanded: true,
              value: value,
              items: [
                for (final c in choices)
                  DropdownMenuItem(value: c, child: Text(_label(c))),
              ],
              onChanged: onChanged == null
                  ? null
                  : (v) {
                      if (v == null) return;
                      onChanged!(v);
                      player.preview(v, volume);
                    },
            ),
          ),
          IconButton(
            key: Key('preview-$tokenKey'),
            tooltip: 'Play',
            visualDensity: VisualDensity.compact,
            onPressed: value == soundOff
                ? null
                : () => player.preview(value, volume),
            icon: const Icon(Icons.play_arrow, size: 18),
          ),
        ],
      ),
    );
  }
}

String _label(String sound) => switch (sound) {
  soundOff => 'Off',
  'sleigh-bell' => 'Sleigh bell',
  _ => sound[0].toUpperCase() + sound.substring(1),
};
